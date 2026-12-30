import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:logging/logging.dart';
import 'package:workmanager/workmanager.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:api/api.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';
import 'package:signaling_service/signaling_service.dart';

import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/screen_shape_query.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';
import 'package:webtrit_phone/features/system_notifications/services/services.dart';

import 'package:webtrit_phone/features/call/call.dart'
    show
        DefaultScreenCapturer,
        ScreenBroadcast,
        ScreenCapturer,
        onPushNotificationSyncCallback,
        onSignalingBackgroundCallEvent;

import 'app/app_dependencies.dart';
import 'app/firebase_integration.dart';
import 'app/initial_notification_resolver.dart';
import 'app/push_platform_initializer.dart';
import 'app/startup_trace.dart';
import 'app/startup_wave.dart';
import 'firebase_options.dart';
import 'services/services.dart';

// Initialised once per Firebase background isolate lifetime, on Android only (see
// _handleBackgroundMessage). Shared as the run, not as the result: two pushes a third of a
// second apart both enter the handler before the first init resolves, and the second must
// wait on it rather than start an init of its own.
// Dart isolates do not share memory -- each background isolate gets its own instance.
final _isolateContext = AsyncOnce(() => IsolateContext.init(role: 'fcm'));

/// A source of the [AppThemes] the app starts on. See [bootstrap].
typedef AppThemesLoader = Future<AppThemes> Function();

Future<AppDependencies> bootstrap({
  FirebaseIntegration firebase = const FirebaseIntegrationEnabled(),
  // Where the theme, feature config and embedded pages come from. Standalone
  // reads the bundled documents; a host that embeds the app (the theme
  // configurator's realtime preview) has no bundle of its own to read them
  // from and holds the documents it wants drawn anyway, so it passes them in.
  // Unlike [configurePresentation], this also decides the FeatureAccess
  // bootstrap itself uses for permissions, metadata, logging and call
  // integration.
  AppThemesLoader loadAppThemes = AppThemes.init,
  AppPresentationConfigBuilder? configurePresentation,
  StartupTrace? startupTrace,
}) async {
  // Everything long-lived is handed to the builder where it is created: `share`
  // for what the screens read, `keep` for what only has to keep running. See
  // AppDependenciesBuilder and `docs/architecture/dependency_ownership.md`.
  final deps = AppDependenciesBuilder();
  final trace = startupTrace ?? StartupTrace.disabled();

  try {
    return await _bootstrap(
      deps: deps,
      firebase: firebase,
      loadAppThemes: loadAppThemes,
      configurePresentation: configurePresentation,
      trace: trace,
    );
  } catch (error, stackTrace) {
    await deps.abort();
    Error.throwWithStackTrace(error, stackTrace);
  }
}

Future<AppDependencies> _bootstrap({
  required AppDependenciesBuilder deps,
  required FirebaseIntegration firebase,
  required AppThemesLoader loadAppThemes,
  required AppPresentationConfigBuilder? configurePresentation,
  required StartupTrace trace,
}) async {
  // External SDKs (side effects only, don't need registration). The [firebase]
  // strategy decides whether these run: standalone wires Firebase, while an
  // embedder that owns the default Firebase app (e.g. the theme configurator's
  // realtime preview) passes a disabled strategy so the app runs Firebase-free.
  await trace.measure('platform', () => firebase.initPlatform(trace));

  // Initialize Components

  // Independent roots start together. Nothing is registered until every
  // operation settles, so a partial wave can roll its successful resources
  // back without making completion order define application ownership order.
  final roots = await _initializeRoots(firebase: firebase, loadAppThemes: loadAppThemes, trace: trace);
  final packageInfo = deps.share(roots.packageInfo);
  final appInfo = deps.share(roots.appInfo);
  final deviceInfo = deps.share(roots.deviceInfo);
  final secureStorage = deps.share(roots.secureStorage);
  // final token = secureStorage.readToken();
  // print('bootstrap: secureStorage token: ${token != null ? '***' : 'null'}');
  final appPreferences = deps.share(roots.appPreferences);
  deps.share<UserLocalDatasource>(UserLocalDatasourcePrefsImpl(appPreferences));
  // Asked once: a watch face does not change shape while the app runs, and
  // the answer decides how watch screens are laid out from the first frame.
  deps.share(await queryScreenShape());

  // Network clients
  final appCertificates = deps.share(roots.appCertificates);

  // Built here rather than taken from AppMetadataProvider, which needs
  // featureAccess and is therefore created later; the format is shared.

  // TODO(Vlad): Split AppMetadataProvider into AppMetadataProvider (userAgent,
  // appInfo, deviceInfo, exportFilenamePrefix - needs only package/app/device
  // info) and LogLabelsProvider (logLabels - the only member needing
  // secureStorage and featureAccess). Then the metadata provider can be built
  // here, before the API client factory, and this static call goes away.
  final userAgent = DefaultAppMetadataProvider.buildUserAgent(packageInfo, appInfo, deviceInfo);
  final apiClientFactory = deps.share(
    WebtritApiClientFactory(
      trustedCertificates: appCertificates.trustedCertificates,
      userAgent: userAgent,
      getTenantId: () => secureStorage.readTenantId() ?? '',
      getCoreUrl: () =>
          Uri.parse(secureStorage.readCoreUrl() ?? EnvironmentConfig.CORE_URL ?? EnvironmentConfig.DEMO_CORE_URL),
    ),
  );

  // Background workers (assuming SessionCleanupWorker is still a side-effect init)
  final sessionCleanupWorker = SessionCleanupWorker.init(apiClientFactory);

  // Core infrastructure
  final appThemes = deps.keep(roots.appThemes);

  // Repositories
  final contactsAgreementStatusRepository = deps.share<ContactsAgreementStatusRepository>(
    ContactsAgreementStatusRepositoryPrefsImpl(appPreferences),
  );
  final systemInfoLocalDatasource = SystemInfoLocalRepositoryPrefsImpl(appPreferences);
  // Built before the system info sources, which feed it: every answer of a
  // core - on the login screen too - carries the remote logging settings.
  // AppLogger takes it over below and releases it.
  final remoteLoggingService = CoreRemoteLoggingService.fromEnvironment(
    store: RemoteLoggingConfigPrefsStore(appPreferences),
  );
  final systemInfoRemoteDatasource = SystemInfoRemoteDatasource(
    apiClientFactory,
    onFetched: (info, tenantUrl) => remoteLoggingService.applyFromCore(info.core.mobileRemoteLogging, tenantUrl),
  );
  final systemInfoRepository = deps.share<SystemInfoRepository>(
    SystemInfoRepositoryImpl(localDatasource: systemInfoLocalDatasource, remoteDatasource: systemInfoRemoteDatasource),
  );

  deps.share<AuthRepository>(
    AuthRepositoryImpl(
      apiClientFactory: apiClientFactory,
      systemInfoRemoteDatasource: systemInfoRemoteDatasource,
      appIdentifier: appInfo.identifier,
      appBundleId: EnvironmentConfig.resolveBundleId(packageInfo.packageName),
    ),
  );

  final sessionRepository = deps.share<SessionRepository>(
    SessionRepositoryImpl(
      secureStorage: secureStorage,
      sessionCleanupWorker: sessionCleanupWorker,
      apiClientFactory: apiClientFactory,
    ),
  );

  // Remote configuration. The Firebase-backed service needs the Firebase app, so
  // the strategy resolves it (with a local-cache fallback); a disabled strategy
  // just uses the local cache (DefaultRemoteCacheConfigService also implements
  // RemoteConfigService).
  final remoteCacheConfigService = roots.remoteCacheConfigService;
  final cachedRemoteConfigService = deps.share<RemoteConfigService>(
    await trace.measure('remote-config', () => firebase.remoteConfig(remoteCacheConfigService)),
  );
  _refreshRemoteConfigAfterFirstFrame(cachedRemoteConfigService);

  final featureAccessStreamFactory = deps.keep(
    FeatureAccessStreamFactory(
      appThemes: appThemes,
      systemInfoRepository: systemInfoRepository,
      remoteConfigService: cachedRemoteConfigService,
      appPreferences: appPreferences,
      sessionRepository: sessionRepository,
    ),
  );
  // Initialize the immutable feature configuration snapshot.
  // This instance serves as the `initialData` for the `StreamProvider`, ensuring the UI
  // has valid feature flags immediately during the first frame.
  final featureAccess = await trace.measure('feature-access', featureAccessStreamFactory.getInitialSnapshot);
  // A host that draws its own configuration has nothing the backend could
  // put behind (see [configurePresentation] below).
  deps.share(
    configurePresentation == null
        ? StartupFeatureAccessCheck(
            systemInfoReads: systemInfoRepository.infoStream,
            current: featureAccessStreamFactory.getInitialSnapshot,
          )
        : StartupFeatureAccessCheck.never(),
  );

  // Utilities - Capturing instances that were previously just `await Class.init()`
  final pushEnvironment = deps.share(await trace.measure('push-environment', PushEnvironment.init));
  final appPath = deps.share(await trace.measure('app-path', AppPath.init));

  deps.share(
    await trace.measure(
      'app-permissions',
      () => _createAppPermissions(featureAccess, contactsAgreementStatusRepository),
    ),
  );
  deps.share(await trace.measure('app-time', AppTime.init));
  final metadataProvider = deps.share<AppMetadataProvider>(
    await trace.measure(
      'app-metadata',
      () => DefaultAppMetadataProvider.init(
        packageInfo,
        deviceInfo,
        appInfo,
        secureStorage,
        featureAccess: featureAccess,
      ),
    ),
  );

  // Logger
  deps.share(
    await trace.measure(
      'app-logger',
      () => AppLogger.init(
        featureAccess.loggingConfig,
        remoteLoggingService,
        () => metadataProvider.logLabels,
        () => metadataProvider.logIdentity,
      ),
    ),
  );
  // File-based log storage uses dart:io and is unavailable on web; fall back to
  // the in-memory log repository there. TODO(web): persistent web logging.
  deps.share(
    LogRecordsRepository.create(useFileStorage: !kIsWeb, logFilePath: appPath.logFilePath)..attachToLogger(Logger.root),
  );

  if (kIsWeb && EnvironmentConfig.WEB_BUNDLE_ID == null) {
    Logger('bootstrap').warning(
      'Web build has no WEBTRIT_APP_WEB_BUNDLE_ID dart-define; falling back to '
      'packageInfo.packageName ("${packageInfo.packageName}") as bundle_id, which the '
      'server will likely reject with unconfigured_bundle_id (login/autoprovision fail).',
    );
  }
  final nativeLogForwarder = deps.share(
    NativeLogForwarder.inUiIsolate(nativeLogFilePath: appPath.nativeLogFilePath, logger: Logger('callkeep')),
  );
  // FileSystemEntity.watch is not supported on iOS: the Dart SDK only implements
  // it for Android/Linux (inotify), Windows, and macOS (FSEvents). Calling it on
  // iOS throws FileSystemException("File system watching is not supported on this
  // platform"). The Callkeep native log file also only exists on Android.
  if (kIsWeb) {
    // TODO(web): the native callkeep log file does not exist on web; nothing to forward.
    Logger('bootstrap').info('NativeLogForwarder not started on web');
  } else if (Platform.isAndroid) {
    nativeLogForwarder.start();
  }

  // The one source of the app lifecycle for the main isolate, shared so the tree
  // reads it. It lives as long as the process: the view forProcess returns is
  // not Disposable, so the registry never releases it and its binding observer
  // stays. Background isolates read its mirror through AppLifecycleSnapshot.
  final appLifecycle = deps.share<AppLifecycle>(await trace.measure('app-lifecycle', PlatformAppLifecycle.forProcess));

  // ConnectivityService - owns the `Connectivity()` plugin subscription used by
  // the call subsystem (other features still keep their own direct subscriptions).
  // Built here (not in RootApp) so the deduplication cache can be seeded via an
  // awaited `checkConnectivity()` read before any consumer subscribes. This
  // prevents the listener's first replayed event from being misinterpreted as a
  // real interface change downstream.
  final connectivityService = deps.share<ConnectivityService>(
    await trace.measure(
      'connectivity',
      () => ConnectivityServiceImpl.create(
        connectivityChecker: _createConnectivityChecker(apiClientFactory),
        appLifecycle: appLifecycle,
      ),
    ),
  );
  // Remote Config refresh is deliberately deferred until after the first frame.
  // Keep recovery process-wide so an offline launch retries on reconnection even
  // while the user is still on the login route (before MainShellServices exists).
  deps.keep(
    ConnectivityLifecycleService(
      connectivity: connectivityService,
      registrations: [ConnectivityRecoveryRegistration.refreshable(cachedRemoteConfigService)],
    ),
  );

  // The call-integration handle of the authenticated shell, shared here so widgets
  // receive it from the composition root instead of constructing it inline
  // (widget tests substitute it by providing their own above the shell). It is
  // a process-wide singleton behind its factory constructor.
  final callkeep = deps.share(Callkeep());
  // The push tokens belong to the install, so their owner lives as long as the
  // process does; each signed-in session only borrows them (see MainShellServices).
  deps.share<PushTokensService>(
    PushTokensServiceImpl(callkeep: callkeep, pushEnvironment: pushEnvironment, firebaseMessaging: firebase.messaging),
  );
  // The screen capture of a call: one for the process, as callkeep reports the end of a capture
  // to one delegate; every call bloc of the shell shares it. On iOS it shares only in a build that
  // carries the screen share extension, which the native side is asked about here.
  deps.share<ScreenCapturer>(DefaultScreenCapturer(broadcast: await ScreenBroadcast.ofThisBuild()));
  deps.share(firebase.analytics);

  // Final side-effect initializations that rely on the components above
  await trace.measure('callkeep', _initCallkeep);
  await trace.measure('work-manager', _initWorkManager);

  final defaultPresentationConfig = (
    featureAccess: (initial: featureAccess, updates: featureAccessStreamFactory.create),
    themeSettings: (initial: appThemes.values.first.settings, updates: () => const Stream<ThemeSettings>.empty()),
  );
  // A host may replace only the sources rendered by the tree. Bootstrap has
  // already used its own FeatureAccess snapshot for permissions, metadata,
  // logging and call integration, so preview sources cannot reconfigure those
  // services.
  final presentationConfig = resolvePresentationConfig(defaultPresentationConfig, configurePresentation);

  return deps.build(
    featureAccess: presentationConfig.featureAccess,
    themeSettings: presentationConfig.themeSettings,
    systemInfo: systemInfoRepository,
  );
}

void _refreshRemoteConfigAfterFirstFrame(RemoteConfigService remoteConfigService) {
  WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(Future<void>(remoteConfigService.refresh)));
}

typedef _BootstrapRoots = ({
  PackageInfo packageInfo,
  AppInfo appInfo,
  DeviceInfo deviceInfo,
  SecureStorage secureStorage,
  AppPreferences appPreferences,
  AppCertificates appCertificates,
  AppThemes appThemes,
  DefaultRemoteCacheConfigService remoteCacheConfigService,
});

Future<_BootstrapRoots> _initializeRoots({
  required FirebaseIntegration firebase,
  required AppThemesLoader loadAppThemes,
  required StartupTrace trace,
}) async {
  final packageInfo = StartupOperation(trace.measure('package-info', PackageInfoFactory.init));
  final appInfo = StartupOperation(trace.measure('app-info', () => AppInfo.init(firebase.appIdProvider)));
  final deviceInfo = StartupOperation(trace.measure('device-info', DeviceInfoFactory.init));
  final secureStorage = StartupOperation(trace.measure('secure-storage', SecureStorageImpl.init));
  final appPreferences = StartupOperation(trace.measure('app-preferences', AppPreferencesImpl.init));
  final appCertificates = StartupOperation(trace.measure('app-certificates', AppCertificates.init));
  final appThemes = StartupOperation(trace.measure('app-themes', loadAppThemes));
  final remoteCacheConfigService = StartupOperation(
    trace.measure('remote-config-cache', DefaultRemoteCacheConfigService.init),
  );

  await settleStartupWave([
    packageInfo,
    appInfo,
    deviceInfo,
    secureStorage,
    appPreferences,
    appCertificates,
    appThemes,
    remoteCacheConfigService,
  ]);

  return (
    packageInfo: packageInfo.value,
    appInfo: appInfo.value,
    deviceInfo: deviceInfo.value,
    secureStorage: secureStorage.value,
    appPreferences: appPreferences.value,
    appCertificates: appCertificates.value,
    appThemes: appThemes.value,
    remoteCacheConfigService: remoteCacheConfigService.value,
  );
}

/// Standalone integration: real Firebase platform init, the Firebase id provider,
/// Firebase Remote Config (with a local-cache fallback) and Firebase Analytics.
/// This is the default [bootstrap] strategy. Lives here so it can reuse the
/// private Firebase init functions below.
class FirebaseIntegrationEnabled implements FirebaseIntegration {
  const FirebaseIntegrationEnabled();

  @override
  Future<void> initPlatform(StartupTrace startupTrace) async {
    await initializePushPlatform(
      startupTrace: startupTrace,
      initializeFirebase: _initFirebaseApp,
      initializeFirebaseMessaging: _initFirebaseMessaging,
      initializeLocalNotifications: _initLocalPushs,
    );
    await _configureCrashReporting();
  }

  @override
  AppIdProvider get appIdProvider => DeviceAppIdProvider(fallback: FirebaseAppIdProvider.new);

  @override
  Future<RemoteConfigService> remoteConfig(DefaultRemoteCacheConfigService cache) async {
    try {
      return await CachedRemoteConfigService.init(cache);
    } catch (e, s) {
      Logger('bootstrap').warning('Firebase Remote Config init failed; using local cache fallback', e, s);
      return cache;
    }
  }

  @override
  AppAnalyticsRepository get analytics => FirebaseAppAnalyticsRepository();

  @override
  FirebaseMessaging? get messaging => FirebaseMessaging.instance;
}

/// Creates the platform [ConnectivityChecker] used by [ConnectivityService]
/// for HTTP liveness probes. Picks the custom-URL implementation if a
/// dedicated check endpoint is provided via [EnvironmentConfig], otherwise
/// falls back to the default API-client-based check.
ConnectivityChecker _createConnectivityChecker(WebtritApiClientFactory apiClientFactory) {
  final customUrl = EnvironmentConfig.CONNECTIVITY_CHECK_URL;
  return switch (customUrl) {
    String url => CustomConnectivityChecker(
      connectivityCheckUrl: url,
      createHttpRequestExecutor: apiClientFactory.createHttpRequestExecutor(),
    ),
    null => DefaultConnectivityChecker(createApiClient: apiClientFactory.createWebtritApiClient),
  };
}

/// Initializes [AppPermissions] with an exclusion callback.
///
/// This function creates a callback that combines permissions to be excluded based on feature access
/// and the user's agreement status for contacts. This allows for dynamically determining which
/// permissions should be excluded, for example, if a feature is disabled or the user has not consented
/// to contact access.
Future<AppPermissions> _createAppPermissions(
  FeatureAccess featureAccess,
  ContactsAgreementStatusRepository repository,
) async {
  return AppPermissions.init(
    // Pass the callback directly. It captures the 'featureAccess' and 'repository'
    // variables and evaluates them only when the callback is triggered.
    () => [...featureAccess.excludedPermissions, ...repository.getContactsAgreementStatus().excludedPermissions],
  );
}

/// Registers all background callbacks required by the CallKeep and signaling subsystems.
///
/// Must be called once at app startup before any background isolates are spawned.
/// Each registration is awaited so that handles are persisted to SharedPreferences
/// before the service starts and reads them in the background isolate.
Future<void> _initCallkeep() async {
  final logger = Logger('bootstrap');

  // Registers the factory used by the signaling service to create a [SignalingModule]
  // instance. Must be a top-level function annotated @pragma('vm:entry-point').
  // iOS: stored in memory, called directly in start(). Android: also persisted to
  // SharedPreferences for deserialization in the background isolate.
  // Required on every platform - web/iOS run the signaling in the main isolate
  // (WebtritSignalingServiceDirect) and start() throws without a registered factory.
  try {
    await WebtritSignalingService.setModuleFactory(createSignalingModule);
  } catch (e, s) {
    logger.severe('signaling module factory registration failed -- signaling may not work', e, s);
  }

  // The remaining callkeep services (Android background push isolate,
  // persistent-mode call-event handler) are Android-only; web has
  // no background isolates and iOS does not use them. kIsWeb short-circuits before
  // the dart:io Platform check (which is unavailable on web).
  if (kIsWeb || !Platform.isAndroid) return;

  // Registers the top-level callback that the native Android side invokes when a push
  // notification arrives in the background. Bootstraps the push isolate and delegates
  // to [onPushNotificationSyncCallback]. Must be annotated @pragma('vm:entry-point').
  try {
    await AndroidCallkeepServices.backgroundPushNotificationBootstrapService.initializeCallback(
      onPushNotificationSyncCallback,
    );
  } catch (e, s) {
    logger.severe('initializeCallback failed -- push notifications may not work in background', e, s);
  }

  // Registers the top-level callback invoked by the signaling background isolate when a
  // call-relevant event (IncomingCallEvent, HangupEvent) arrives in persistent mode
  // (app closed or backgrounded). Must be annotated @pragma('vm:entry-point').
  try {
    await WebtritSignalingService.setCallEventHandler(onSignalingBackgroundCallEvent);
  } catch (e, s) {
    logger.severe('setCallEventHandler failed -- call events in persistent mode may not work', e, s);
  }
}

/// Initializes Firebase for background services. This initialization must be called in an isolate
/// when Firebase components are used. For more details, refer to the Firebase documentation:
/// https://firebase.google.com/docs/cloud-messaging/flutter/receive
Future<void> _initFirebaseApp() async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    Logger('Firebase').severe('Error in _initFirebase', e);
  }
}

/// Switches crash reporting on or off for this build, as soon as Firebase is up.
///
/// The version is read here rather than handed in: it is what decides, the
/// package info plugin answers from its own cache when bootstrap asks again a
/// moment later, and nothing else in the startup has to know that crash
/// reporting depends on it.
Future<void> _configureCrashReporting() async {
  try {
    final packageInfo = await PackageInfoFactory.init();
    final collects = CrashlyticsUtils.collectsReports(debugMode: kDebugMode, version: packageInfo.version);

    // Set both ways, every start: the setting PERSISTS for the install, so a
    // build that reports, installed over one that did not, would otherwise
    // stay silent.
    unawaited(FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(collects));

    // What the build recorded while it was off is kept on the device and
    // would be sent by the first build that reports.
    if (!collects) await FirebaseCrashlytics.instance.deleteUnsentReports();
  } catch (e, s) {
    // Firebase may have failed to start, which [_initFirebaseApp] only logs:
    // the app must come up without crash reporting rather than not at all.
    Logger('Crashlytics').warning('Crash reporting could not be configured', e, s);
  }
}

Future<void> _initFirebaseMessaging() async {
  final logger = Logger('FirebaseMessaging');

  if (kIsWeb) {
    // TODO(web): wire FCM web (service worker + onMessage) when push support on
    // web is in scope. Skipped for now - several APIs below are mobile-only.
    logger.info('Firebase messaging init skipped on web');
    return;
  }

  FirebaseMessaging.instance.setDeliveryMetricsExportToBigQuery(true);

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final appPush = AppRemotePush.fromFCM(message);
    logger.info('onMessage: ${_pushSummary(message, appPush)}');
    RemotePushBroker.handleForegroundPush(appPush);
  });
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    final appPush = AppRemotePush.fromFCM(message);
    logger.info('onMessageOpenedApp: ${_pushSummary(message, appPush)}');
    RemotePushBroker.handleOpenedPush(appPush);
  });
  unawaited(
    resolveInitialNotification<RemoteMessage>(
      load: FirebaseMessaging.instance.getInitialMessage,
      deliver: (initialMessage) {
        final appPush = AppRemotePush.fromFCM(initialMessage);
        logger.info('initialMessage: ${_pushSummary(initialMessage, appPush)}');
        RemotePushBroker.handleOpenedPush(appPush);
      },
      onSlow: (elapsed) => logger.warning('getInitialMessage still pending after ${elapsed.inSeconds}s'),
      onError: (error, stackTrace) => logger.warning('getInitialMessage failed', error, stackTrace),
    ),
  );

  // actual FirebaseMessaging permission request executed in [PermissionsCubit]
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  final logger = Logger('_firebaseMessagingBackgroundHandler');

  // Ensure Firebase services are initialized before configuring Crashlytics.
  await _initFirebaseApp();

  await runZonedGuarded(
    () => _handleBackgroundMessage(message, logger),
    (error, stack) => _recordBackgroundError(error, stack, logger),
  );
}

/// Records background isolate errors to both the local logger and Firebase Crashlytics.
Future<void> _recordBackgroundError(Object error, StackTrace stack, Logger logger) async {
  logger.severe('Unhandled background error', error, stack);

  await CrashlyticsUtils.recordUncaughtError(error, stack, reason: 'Firebase background handler logic failure');
}

/// What a push is, for the log: its kind, its id, the call it announces and the names of its data
/// fields. Never the values: the notification and the data carry the text of a message.
String _pushSummary(RemoteMessage message, AppRemotePush appPush) =>
    '${appPush.runtimeType} id=${message.messageId}, data ${message.data.keys.toList()}${appPush is PendingCallPush ? ' callId=${appPush.call.id}' : ''}';

/// Core logic for processing background messages.
Future<void> _handleBackgroundMessage(RemoteMessage message, Logger logger) async {
  // On Android the handler runs in an isolate of its own, set up here once per isolate
  // lifetime, its log file included; a context that fails has logged why to that file.
  // On iOS and macOS firebase_messaging runs it in the UI isolate, which bootstrap has
  // set up already: setting it up again would write the UI's records to a second file
  // and replace the UI's logging, and the native callkeep log the context forwards
  // exists only on Android (iOS cannot watch a file at all).
  final appPath = Platform.isAndroid ? (await _isolateContext()).appPath : await AppPath.init();

  // Before the parse: a push the app cannot read is still a push it got.
  logger.info('onBackgroundMessage received: id=${message.messageId}, ${_deliveryDelay(message)}');

  final appPush = AppRemotePush.fromFCM(message);
  logger.info('onBackgroundMessage: ${_pushSummary(message, appPush)}');

  if (!kIsWeb && appPush is PendingCallPush && Platform.isAndroid) {
    // Known issue: [SqliteException] with code 5 (database is locked) may occur
    // due to concurrent database access from multiple isolates.
    final displayName = await _resolveContactDisplayNameWithFallback(appPush, logger, appPath);

    final error = await AndroidCallkeepServices.backgroundPushNotificationBootstrapService
        .reportNewIncomingCall(
          appPush.call.id,
          CallkeepHandle.number(appPush.call.handle),
          displayName: displayName,
          hasVideo: appPush.call.hasVideo,
          // When the server sent the push: a late copy of an ended call's push is older than its end.
          offeredAt: message.sentTime,
          // The offer the push announces: when the app already held that offer over its socket
          // and reported its end, this push is its late copy, whatever the two clocks say.
          offerId: appPush.offerId,
        )
        .timeout(const Duration(seconds: 10), onTimeout: () => _onReportIncomingCallTimeout(logger));
    // A refused push is otherwise silent: the call simply never rings.
    if (error != null) logger.info('reportNewIncomingCall ${appPush.call.id}: $error');
  }

  if (appPush is MessagePush) {
    final activeMessagePush = ActiveMessagePush(
      notificationId: appPush.id,
      messageId: appPush.messageId,
      conversationId: appPush.conversationId,
      title: appPush.title ?? '',
      body: appPush.body ?? '',
      time: DateTime.now(),
    );

    if (appPath != null) {
      await DatabaseScope(appPath)
          .onError((e, _) => logger.warning('MessagePush DB write failed: $e'))
          .execute((db) async => ActiveMessagePushsRepositoryDriftImpl(appDatabase: db).set(activeMessagePush))
          .run();
    }
  }
}

/// How long the push took from the server to this handler, to tell a late delivery
/// (Doze, a restricted app) from a late send.
String _deliveryDelay(RemoteMessage message) {
  // A message without a sent time carries 0, which parses to 1970.
  final sentTime = message.sentTime;
  if (sentTime == null || sentTime.millisecondsSinceEpoch <= 0) return 'delay unknown';
  return 'delay ${DateTime.now().difference(sentTime).inMilliseconds} ms';
}

/// Attempts to resolve the contact name from the database, falling back to push data on error.
///
/// This process is susceptible to [SqliteException] with code 5 (database is locked)
/// when multiple isolates (e.g., background FCM and main app) access the database
/// concurrently. If any error occurs, the display name from the push payload is returned.
Future<String> _resolveContactDisplayNameWithFallback(PendingCallPush appPush, Logger logger, AppPath? appPath) async {
  if (appPath == null) return appPush.call.displayName;

  String? contactName;
  await DatabaseScope(appPath)
      .onError(
        (e, s) => logger.severe(
          'Failed to resolve contact name for handle: ${appPush.call.handle}. Fallback to push display name.',
          e,
          s,
        ),
      )
      .execute((db) async {
        final contact = await ContactsRepository(
          appDatabase: db,
          contactsRemoteDataSource: null,
          contactsLocalDataSource: null,
        ).getContactByPhoneNumber(appPush.call.handle);
        contactName = contact?.maybeName;
      })
      .run();
  return contactName ?? appPush.call.displayName;
}

CallkeepIncomingCallError? _onReportIncomingCallTimeout(Logger logger) {
  logger.warning('reportNewIncomingCall timed out — Telecom may be overloaded');
  return null;
}

Future _initLocalPushs() async {
  if (kIsWeb) {
    // TODO(web): flutter_local_notifications has no web platform; local push
    // channels are skipped on web.
    Logger('bootstrap').info('Local notifications init skipped on web');
    return;
  }
  await FlutterLocalNotificationsPlugin().initialize(
    settings: const InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
    onDidReceiveNotificationResponse: LocalPushsBroker.handleActionReceived,
    onDidReceiveBackgroundNotificationResponse: LocalPushsBroker.handleActionReceived,
  );

  await _initAndroidNotificationChannel();

  final logger = Logger('LocalNotifications');
  unawaited(
    resolveInitialNotification<NotificationAppLaunchDetails>(
      load: FlutterLocalNotificationsPlugin().getNotificationAppLaunchDetails,
      deliver: (launchDetails) async {
        final response = launchDetails.notificationResponse;
        if (response != null) {
          await LocalPushsBroker.handleActionReceived(response);
        }
      },
      onSlow: (elapsed) => logger.warning('getNotificationAppLaunchDetails still pending after ${elapsed.inSeconds}s'),
      onError: (error, stackTrace) => logger.warning('getNotificationAppLaunchDetails failed', error, stackTrace),
    ),
  );
}

/// Creates the high-importance local push channel referenced by FCM's
/// `default_notification_channel_id` and drops the legacy default-importance
/// channel so heads-up banners and screen wake work for local pushes.
Future<void> _initAndroidNotificationChannel() async {
  final androidPlugin = FlutterLocalNotificationsPlugin()
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  if (androidPlugin == null) return;

  // ignore: deprecated_member_use_from_same_package
  await androidPlugin.deleteNotificationChannel(channelId: kLegacyLocalPushChannelId);
  await androidPlugin.createNotificationChannel(
    const AndroidNotificationChannel(kLocalPushChannelId, kLocalPushChannelName, importance: Importance.high),
  );
}

Future<void> _initWorkManager() async {
  if (kIsWeb) {
    // TODO(web): workmanager has no web platform; background system-notification
    // polling is not available on web.
    Logger('bootstrap').info('WorkManager init skipped on web');
    return;
  }
  Workmanager().initialize(workManagerDispatcher);
}

@pragma('vm:entry-point')
void workManagerDispatcher() {
  final logger = Logger('WorkManagerDispatcher');

  Workmanager().executeTask((task, _) async {
    logger.info('Task execution started: $task');

    if (task != kSystemNotificationsTask && task != kSystemNotificationsTaskId) {
      return true;
    }

    // Skip execution if the app is in the foreground
    if (isAppLifecycleForeground(await AppLifecycleSnapshot.read())) {
      return true;
    }

    try {
      // Init api and remote repository
      final storage = await SecureStorageImpl.init();
      final coreUrl = storage.readCoreUrl();
      final tenantId = storage.readTenantId();
      final token = storage.readToken();
      if (coreUrl == null || tenantId == null || token == null) return true;

      // This isolate loads no system info of its own: the one the app stored
      // last says what the core can do.
      final appPreferences = await AppPreferencesImpl.init();
      final core = SystemInfoLocalRepositoryPrefsImpl(appPreferences).getSystemInfo()?.core;

      final api = WebtritApiClient(Uri.parse(coreUrl), tenantId);
      final remoteRepo = SystemNotificationsRemoteRepositoryApiImpl(
        api,
        token,
        includeDeleted: () => core?.notificationDeletedRetentionDays != null,
      );

      final appPath = await AppPath.init();
      final localPushRepo = LocalPushRepositoryFLNImpl();

      var taskSucceeded = false;
      await DatabaseScope(appPath)
          .onError((e, s) => logger.severe('System notifications task failed', e, s))
          .execute((db) async {
            final localRepo = SystemNotificationsLocalRepositoryDriftImpl(db);
            final worker = SystemNotificationBackgroundWorker(localRepo, remoteRepo, localPushRepo);
            taskSucceeded = await worker.execute();
          })
          .run();

      logger.info('Task result: $taskSucceeded');
      return taskSucceeded; // false - WorkManager retries
    } catch (e, st) {
      logger.severe('Unhandled WorkManager task error', e, st);
      // Return `false` so WorkManager can retry according to its backoff policy.
      // Returning `true` would mark the run as successful and may prevent retries.
      return false;
    }
  });
}
