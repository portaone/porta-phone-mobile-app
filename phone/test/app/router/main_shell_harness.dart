/// Everything needed to pump the real [MainShell] - the full authenticated
/// shell with its repository, service and bloc layers - inside a widget test.
///
/// The harness supplies from above what the composition root provides in
/// production: platform collaborators as fakes (call integration, signaling,
/// push messaging), an in-memory database, and a controllable [FeatureAccess]
/// stream so a test can replay the runtime configuration updates that reach
/// the shell in the field. Network access is inert: flutter_test's HTTP
/// override answers every request with 400, which the repositories treat as
/// an ordinary failed fetch.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:drift/native.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:ssl_certificates/ssl_certificates.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';
import 'package:signaling_service/signaling_service.dart'
    show SignalingHandshakeReceived, SignalingModule, SignalingModuleEvent;

import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/call/call.dart' show ScreenCapturer;
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/resolvers/resolvers.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../../mocks/fake_app_lifecycle.dart';
import '../../helpers/feature_access_factories.dart';
import '../../mocks/fake_connectivity_service.dart';
import '../../mocks/mock_app_preferences.dart';
import '../../mocks/mock_secure_storage.dart';

// --- blocs the shell reads from above -------------------------------------

class MockAppBloc extends MockBloc<AppEvent, AppState> implements AppBloc {}

class MockNotificationsBloc extends MockBloc<NotificationsEvent, NotificationsState> implements NotificationsBloc {}

// --- platform collaborators -------------------------------------------------

/// Hand-rolled fakes instead of mocktail mocks: the option/handle types these
/// take have no cheap fallback values, and a [Fake] names any member the shell
/// starts using that the harness has not covered yet.
class FakeCallkeep extends Fake implements Callkeep {
  int setUps = 0;

  /// When set, [tearDown] does not finish until it completes - the native
  /// teardown still at work.
  Completer<void>? tearDownGate;

  @override
  Future<void> setUp(CallkeepOptions options) async {
    setUps++;
  }

  @override
  Future<void> tearDown() async {
    await tearDownGate?.future;
  }

  @override
  void setDelegate(CallkeepDelegate? delegate) {}

  @override
  Future<bool> isSetUp() async => true;

  @override
  void setPushRegistryDelegate(PushRegistryDelegate? delegate) {}

  @override
  Future<List<CallkeepConnection>> getConnections() async => const [];

  @override
  Future<CallkeepConnection?> getConnection(String callId) async => null;
}

/// A phone that cannot share its screen: the shell's call bloc only needs one to be given.
class FakeScreenCapturer extends Fake implements ScreenCapturer {
  @override
  bool get isSupported => false;

  @override
  Stream<void> get endedOutside => const Stream.empty();
}

class FakeFirebaseMessaging extends Fake implements FirebaseMessaging {
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Future<String?> getToken({String? serviceWorkerScriptPath, String? vapidKey}) async => null;

  @override
  Future<String?> getAPNSToken() async => null;

  @override
  Future<void> deleteToken() async {}
}

/// A signaling connection that never leaves the process: no events, always
/// "connected enough" for the shell to build.
class FakeSignalingModule extends Fake implements SignalingModule {
  @override
  StateHandshake? sessionHandshake;

  /// The server answers: registered, every line free.
  void handshake() {
    final handshake = StateHandshake(
      keepaliveInterval: const Duration(seconds: 30),
      timestamp: 0,
      registration: const Registration(status: RegistrationStatus.registered),
      lines: const [null],
      dialogInfos: const [],
      presenceInfos: const [],
      guestLine: null,
    );
    sessionHandshake = handshake;
    emit(SignalingHandshakeReceived(handshake: handshake));
  }

  final _events = StreamController<SignalingModuleEvent>.broadcast();

  /// For each listener of the session's events, in the order they
  /// subscribed: whether it still listens.
  final List<bool> listening = [];

  @override
  Stream<SignalingModuleEvent> get events => Stream.multi((controller) {
    final index = listening.length;
    listening.add(true);
    final subscription = _events.stream.listen(
      controller.addSync,
      onError: controller.addErrorSync,
      onDone: controller.closeSync,
    );
    controller.onCancel = () {
      listening[index] = false;
      return subscription.cancel();
    };
  });

  @override
  bool get isConnected => false;

  /// How many times a connection was asked for.
  int connects = 0;

  @override
  void connect() => connects++;

  @override
  Future<void> disconnect() async {}

  /// What the service would report to the session's blocs.
  void emit(SignalingModuleEvent event) => _events.add(event);

  /// When set, [dispose] does not finish until it completes - a teardown
  /// that takes its time, as the real service's does.
  Completer<void>? disposeGate;

  bool disposed = false;

  @override
  Future<void> dispose() async {
    await disposeGate?.future;
    await _events.close();
    disposed = true;
  }
}

/// Hands every shell a signaling connection of its own and keeps them in the
/// order they were asked for.
class FakeSignalingServiceFactory extends SignalingServiceFactory {
  FakeSignalingServiceFactory();

  final created = <FakeSignalingModule>[];

  @override
  SignalingModule create({required config, required mode}) {
    final module = FakeSignalingModule();
    created.add(module);
    return module;
  }
}

// --- repositories and services --------------------------------------------

class MockSystemInfoRepository extends Mock implements SystemInfoRepository {}

class MockAppPermissions extends Mock implements AppPermissions {}

class MockAppLogger extends Mock implements AppLogger {}

class MockAppPath extends Mock implements AppPath {}

class MockAppCertificates extends Mock implements AppCertificates {}

class MockAppMetadataProvider extends Mock implements AppMetadataProvider {}

class MockPushEnvironment extends Mock implements PushEnvironment {}

class MockDiagnosticService extends Mock implements DiagnosticService {}

class MockSessionRepository extends Mock implements SessionRepository {}

class MockContactsAgreementStatusRepository extends Mock implements ContactsAgreementStatusRepository {}

class MockLogRecordsRepository extends Mock implements LogRecordsRepository {}

class MockRemoteConfigSnapshot extends Mock implements RemoteConfigSnapshot {}

/// Registers the mocktail fallback values the harness stubs rely on.
/// Call once from the test file's `setUpAll`.
void registerHarnessFallbacks() {
  registerFallbackValue(FetchPolicy.cacheFirst);
  registerFallbackValue(const AppLogoutRequested());
  registerFallbackValue(Permission.camera);
  registerFallbackValue(DiagnosticType.androidCallkeepOnly);
}

class MainShellHarness {
  MainShellHarness({required List<String> initialSupported}) {
    initialSystemInfo = systemInfoWithSupported(initialSupported);
    storedSystemInfo = initialSystemInfo;
    initialFeatureAccess = featureAccessFor(initialSystemInfo);

    when(() => notificationsBloc.state).thenReturn(const NotificationsState());
    when(() => sessionRepository.getCurrent())
        .thenReturn(const Session(coreUrl: 'http://127.0.0.1:1', token: 'test-token', userId: 'test-user'));
    when(() => appBloc.state).thenReturn(
      AppState(
        status: AppLifecycleStatus.authenticated,
        session: const Session(coreUrl: 'http://127.0.0.1:1', token: 'test-token'),
        themeMode: ThemeMode.system,
        locale: const Locale('en'),
        userAgreementStatus: AgreementStatus.accepted,
        contactsAgreementStatus: AgreementStatus.accepted,
      ),
    );

    when(() => systemInfoRepository.getLocalSystemInfo()).thenAnswer((_) => storedSystemInfo);
    when(() => systemInfoRepository.getSystemInfo(fetchPolicy: any(named: 'fetchPolicy')))
        .thenAnswer((_) async => storedSystemInfo);
    when(() => systemInfoRepository.infoStream).thenAnswer((_) => systemInfoController.stream);

    when(() => appPermissions.contactsAccess()).thenAnswer((_) async => ContactsAccess.none);
    when(() => appPermissions.isPermissionGranted(any())).thenAnswer((_) async => false);

    when(() => appLogger.updateRemoteLabels()).thenReturn(null);
    when(() => appPath.nativeLogFilePath).thenReturn('/tmp/webtrit-test-native.log');
    when(() => appPath.mediaCacheBasePath).thenReturn('/tmp/webtrit-test-media');
    when(() => appPath.temporaryPath).thenReturn('/tmp/webtrit-test-temp');
    when(() => appPath.callRecordingsCacheBasePath).thenReturn('/tmp/webtrit-test-recordings');
    // The folders of attachments are only named here: nothing writes to them.
    when(() => appPath.outboxAttachmentsPath).thenReturn('/tmp/webtrit-test-outbox');
    when(() => appPath.attachmentsCachePath).thenReturn('/tmp/webtrit-test-attachments');
    when(() => appCertificates.trustedCertificates).thenReturn(TrustedCertificates.empty);
    when(() => appMetadataProvider.userAgent).thenReturn('webtrit-test');
    when(() => contactsAgreementStatusRepository.getContactsAgreementStatus()).thenReturn(AgreementStatus.accepted);
    when(() => diagnosticService.request(any(), extras: any(named: 'extras'))).thenAnswer((_) async {});
  }

  late final WebtritSystemInfo initialSystemInfo;

  /// What app preferences hold: the initial value until the backend answers.
  late WebtritSystemInfo storedSystemInfo;
  late final FeatureAccess initialFeatureAccess;

  final appBloc = MockAppBloc();
  final notificationsBloc = MockNotificationsBloc();
  final callkeep = FakeCallkeep();
  final firebaseMessaging = FakeFirebaseMessaging();
  final signalingFactory = FakeSignalingServiceFactory();
  final connectivityService = FakeConnectivityService();
  final appLifecycle = FakeAppLifecycle();
  final systemInfoRepository = MockSystemInfoRepository();
  final systemInfoController = StreamController<WebtritSystemInfo>.broadcast();
  final featureAccessController = StreamController<FeatureAccess>.broadcast();
  final appPermissions = MockAppPermissions();
  final appLogger = MockAppLogger();
  final appPath = MockAppPath();
  final appCertificates = MockAppCertificates();
  final appMetadataProvider = MockAppMetadataProvider();
  final pushEnvironment = MockPushEnvironment();
  final diagnosticService = MockDiagnosticService();

  final sessionRepository = MockSessionRepository();
  final contactsAgreementStatusRepository = MockContactsAgreementStatusRepository();
  final logRecordsRepository = MockLogRecordsRepository();

  /// Real prefs-backed repositories over an in-memory store, the same shapes
  /// the composition root builds - defaults included, nothing to stub.
  final appPreferences = MockAppPreferences();
  late final userLocalDatasource = UserLocalDatasourcePrefsImpl(appPreferences);
  late final registerStatusRepository = RegisterStatusRepositoryPrefsImpl(appPreferences);
  late final presenceSettingsRepository = PresenceSettingsRepositoryPrefsImpl(appPreferences, 'webtrit-test');
  late final queuedTerminationRequestsRepository = QueuedTerminationRequestsRepositoryPrefsImpl(appPreferences);
  late final activeMainTabRepository = ActiveMainTabRepositoryPrefsImpl(appPreferences);
  late final activeRecentsVisibilityFilterRepository = ActiveRecentsVisibilityFilterRepositoryPrefsImpl(appPreferences);
  late final activeContactsListRepository = ActiveContactsListRepositoryPrefsImpl(appPreferences);
  late final audioProcessingSettingsRepository = AudioProcessingSettingsRepositoryPrefsImpl(appPreferences);
  late final encodingPresetRepository = EncodingPresetRepositoryPrefsImpl(appPreferences);
  late final iceSettingsRepository = IceSettingsRepositoryPrefsImpl(appPreferences);
  late final callAudioSettingsRepository = CallAudioSettingsRepositoryPrefsImpl(appPreferences);
  late final attachmentsSettingsRepository = AttachmentsSettingsRepositoryPrefsImpl(appPreferences);
  late final incomingCallTypeRepository = IncomingCallTypeRepositoryPrefsImpl(appPreferences);
  late final pushDeliveryRecordsRepository = PushDeliveryRecordsRepositoryPrefsImpl(appPreferences);
  late final peerConnectionSettingsRepository = PeerConnectionSettingsRepositoryPrefsImpl(appPreferences);
  late final videoCapturingSettingsRepository = VideoCapturingSettingsRepositoryPrefsImpl(appPreferences);
  late final encodingSettingsRepository = EncodingSettingsRepositoryPrefsImpl(appPreferences);
  final secureStorage = MockSecureStorage();
  final appDatabase = AppDatabase(NativeDatabase.memory());

  /// The install's push token owner, as bootstrap shares it above the shell.
  late final pushTokensService = PushTokensServiceImpl(
    callkeep: callkeep,
    pushEnvironment: pushEnvironment,
    firebaseMessaging: firebaseMessaging,
  );

  late final AppRouter appRouter = AppRouter(
    appBloc,
    appPermissions,
    systemInfoRepository,
    null,
    initialFeatureAccess.bottomMenuConfig,
    BottomMenuInitialTabResolver(config: initialFeatureAccess.bottomMenuConfig, repository: activeMainTabRepository),
    initialFeatureAccess.checker,
  );

  /// Replays a runtime configuration update: what the reactive FeatureAccess
  /// stream delivers when the backend's capabilities change mid-session.
  void pushFeatureAccess(FeatureAccess featureAccess) => featureAccessController.add(featureAccess);

  /// What the backend offers by now, when that is no longer what the app was
  /// started with; null while the two agree.
  FeatureAccess? backendFeatureAccess;

  late final startupFeatureAccessCheck = StartupFeatureAccessCheck(
    systemInfoReads: systemInfoController.stream,
    current: () async => backendFeatureAccess ?? initialFeatureAccess,
  );

  /// Replays the session's first read of the backend answering with
  /// [featureAccess]: stored, handed to the reactive stream, and announced.
  /// The backend answers [systemInfo]: it is stored, and the app-wide
  /// configuration becomes [featureAccess], built from it unless given.
  void backendAnswers(WebtritSystemInfo systemInfo, {FeatureAccess? featureAccess}) {
    final answered = featureAccess ?? featureAccessFor(systemInfo);
    storedSystemInfo = systemInfo;
    backendFeatureAccess = answered;
    pushFeatureAccess(answered);
    systemInfoController.add(systemInfo);
  }

  Widget build(AppTime appTime) {
    return MultiProvider(
      providers: [
        BlocProvider<AppBloc>.value(value: appBloc),
        BlocProvider<NotificationsBloc>.value(value: notificationsBloc),
        StreamProvider<FeatureAccess>(
          initialData: initialFeatureAccess,
          create: (_) => featureAccessController.stream,
          updateShouldNotify: (previous, next) => previous != next,
        ),
        Provider<Callkeep>.value(value: callkeep),
        Provider<ScreenCapturer>.value(value: FakeScreenCapturer()),
        Provider<SignalingServiceFactory>.value(value: signalingFactory),
        Provider<StartupFeatureAccessCheck>.value(value: startupFeatureAccessCheck),
        Provider<PushTokensService>.value(value: pushTokensService),
        Provider<DiagnosticService>.value(value: diagnosticService),
        Provider<AppAnalyticsRepository>.value(value: const NoopAppAnalyticsRepository()),
        Provider<AppTime>.value(value: appTime),
        Provider<AppCertificates>.value(value: appCertificates),
        Provider<AppLogger>.value(value: appLogger),
        Provider<AppPath>.value(value: appPath),
        Provider<PackageInfo>.value(value: _TestPackageInfo()),
        Provider<AppPreferences>.value(value: appPreferences),
        Provider<SecureStorage>.value(value: secureStorage),
        Provider<AppPermissions>.value(value: appPermissions),
        Provider<AppMetadataProvider>.value(value: appMetadataProvider),
        Provider<PushEnvironment>.value(value: pushEnvironment),
        Provider<AppDatabase>.value(value: appDatabase),
        Provider<ConnectivityService>.value(value: connectivityService),
        Provider<AppLifecycle>.value(value: appLifecycle),
        RepositoryProvider<SystemInfoRepository>.value(value: systemInfoRepository),
        RepositoryProvider<UserLocalDatasource>.value(value: userLocalDatasource),
        RepositoryProvider<SessionRepository>.value(value: sessionRepository),
        RepositoryProvider<ContactsAgreementStatusRepository>.value(value: contactsAgreementStatusRepository),
        RepositoryProvider<RegisterStatusRepository>.value(value: registerStatusRepository),
        RepositoryProvider<PresenceSettingsRepository>.value(value: presenceSettingsRepository),
        RepositoryProvider<QueuedTerminationRequestsRepository>.value(value: queuedTerminationRequestsRepository),
        RepositoryProvider<ActiveMainTabRepository>.value(value: activeMainTabRepository),
        RepositoryProvider<ActiveRecentsVisibilityFilterRepository>.value(
          value: activeRecentsVisibilityFilterRepository,
        ),
        RepositoryProvider<ActiveContactsListRepository>.value(value: activeContactsListRepository),
        RepositoryProvider<AudioProcessingSettingsRepository>.value(value: audioProcessingSettingsRepository),
        RepositoryProvider<EncodingPresetRepository>.value(value: encodingPresetRepository),
        RepositoryProvider<IceSettingsRepository>.value(value: iceSettingsRepository),
        RepositoryProvider<CallAudioSettingsRepository>.value(value: callAudioSettingsRepository),
        RepositoryProvider<AttachmentsSettingsRepository>.value(value: attachmentsSettingsRepository),
        RepositoryProvider<IncomingCallTypeRepository>.value(value: incomingCallTypeRepository),
        RepositoryProvider<PushDeliveryRecordsRepository>.value(value: pushDeliveryRecordsRepository),
        // The push delivery check is created with the shell and reads the call bloc, which counts through this.
        RepositoryProvider<AppAnalyticsRepository>.value(value: NoopAppAnalyticsRepository()),
        RepositoryProvider<PeerConnectionSettingsRepository>.value(value: peerConnectionSettingsRepository),
        RepositoryProvider<VideoCapturingSettingsRepository>.value(value: videoCapturingSettingsRepository),
        RepositoryProvider<EncodingSettingsRepository>.value(value: encodingSettingsRepository),
        RepositoryProvider<LogRecordsRepository>.value(value: logRecordsRepository),
      ],
      child: ThemeProvider(
        settings: const ThemeSettings(),
        lightDynamic: null,
        darkDynamic: null,
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: appRouter.config(),
        ),
      ),
    );
  }

  Future<void> dispose() async {
    await pushTokensService.dispose();
    await systemInfoController.close();
    await featureAccessController.close();
    await appDatabase.close();
  }
}

class _TestPackageInfo implements PackageInfo {
  @override
  String get appName => 'PortaPhone Test';

  @override
  String get packageName => 'com.webtrit.phone.test';

  @override
  String get version => '0.0.0';

  @override
  String get buildNumber => '0';
}
