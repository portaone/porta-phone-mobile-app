import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

import 'app_id_provider.dart';
import 'db/db.dart';
import 'logging/logging.dart';

/// Runs [factory] and returns its result, or `null` if it throws.
/// Logs a warning with the full stack trace so failures are visible in the isolate log.
Future<T?> _tryInit<T>(Future<T> Function() factory, String name) async {
  try {
    return await factory();
  } catch (e, st) {
    Logger.root.warning('$name init failed, continuing without it', e, st);
    return null;
  }
}

/// Shared lazily-initialised dependencies for background isolates.
///
/// Used by both the Firebase background message handler and the CallKeep
/// push-notification isolate. Each isolate maintains its own instance via a
/// top-level nullable variable - isolates do not share memory.
///
/// Non-critical fields are nullable - init failures are caught individually so
/// the main flow continues with partial data rather than aborting entirely.
class IsolateContext {
  IsolateContext({
    required this.secureStorage,
    this.remoteConfigService,
    this.appInfo,
    this.deviceInfo,
    this.packageInfo,
    this.appLabelsProvider,
    this.nativeLogForwarder,
    this.appPath,
    this.logFile,
    this.appLogger,
  });

  /// Required - credentials for signaling auth. Throws on failure.
  final SecureStorage secureStorage;

  /// Nullable - best-effort. Null when remote config is unavailable.
  final RemoteConfigService? remoteConfigService;
  final AppInfo? appInfo;
  final DeviceInfo? deviceInfo;
  final PackageInfo? packageInfo;
  final AppMetadataProvider? appLabelsProvider;

  /// Nullable - best-effort. Null when [appPath] is unavailable.
  final NativeLogForwarder? nativeLogForwarder;

  /// Nullable - best-effort. Null when filesystem path is unavailable.
  final AppPath? appPath;

  /// Nullable - best-effort. This isolate's own log file, which the Logs screen and
  /// its export merge into the main log; null when no path is available or every
  /// file of the role is taken.
  final BackgroundLogFile? logFile;

  /// Nullable - best-effort. Null when the logger could not be set up; the records then
  /// reach the console and [logFile] only.
  final AppLogger? appLogger;

  /// Gives up [logFile] and sends what remote logging still holds, once the isolate has
  /// written its last record.
  ///
  /// Remote records leave in batches, and the first record of a batch waits up to ten
  /// seconds for the rest. A push isolate is usually gone sooner, and a batch still
  /// waiting then never leaves the device. The file goes first, so that the next isolate
  /// of the role gets it however long the send takes.
  Future<void> releaseLogs() async {
    await logFile?.dispose();
    await appLogger?.dispose();
  }

  /// [role] names the isolate's log file ([LogFiles.backgroundPath]) and marks its lines.
  static Future<IsolateContext> init({required String role}) async {
    // The file first: it needs only the documents path, and a step below may throw.
    // A context that fails to start then leaves its error in the log the user exports.
    final appPath = await _tryInit(AppPath.init, 'AppPath');
    final logFile = appPath != null
        ? await _tryInit(() => BackgroundLogFile.attach(appPath.logFiles, role), 'BackgroundLogFile')
        : null;
    return _releasingOnFailure(role, () => _init(role, appPath, logFile), logFile: logFile);
  }

  /// Runs [step] of the context's start; when it throws, logs why and gives up what the
  /// start has taken so far, so the next isolate of the role gets the log file.
  static Future<T> _releasingOnFailure<T>(
    String role,
    Future<T> Function() step, {
    BackgroundLogFile? logFile,
    NativeLogForwarder? nativeLogForwarder,
  }) async {
    try {
      return await step();
    } catch (e, st) {
      Logger.root.severe('IsolateContext[$role]: init failed', e, st);
      await nativeLogForwarder?.dispose();
      await logFile?.dispose();
      rethrow;
    }
  }

  static Future<IsolateContext> _init(String role, AppPath? appPath, BackgroundLogFile? logFile) async {
    final secureStorage = await SecureStorageImpl.init();

    final remoteConfigService = await _tryInit(DefaultRemoteCacheConfigService.init, 'RemoteConfigService');
    final appInfo = await _tryInit(() => AppInfo.init(const SharedPreferencesAppIdProvider()), 'AppInfo');
    final deviceInfo = await _tryInit(DeviceInfoFactory.init, 'DeviceInfo');
    final packageInfo = await _tryInit(PackageInfoFactory.init, 'PackageInfo');
    // Remote logging follows what the core last said, as the app stored it.
    // An isolate never asks the core itself, so it does not hold records for
    // an answer that will not come: without a stored config nothing is sent.
    // The same preferences hold the user info the records name.
    final appPreferences = await _tryInit(AppPreferencesImpl.init, 'AppPreferences');
    final appLabelsProvider = packageInfo != null && deviceInfo != null && appInfo != null
        ? await _tryInit(
            () => DefaultAppMetadataProvider.init(
              packageInfo,
              deviceInfo,
              appInfo,
              secureStorage,
              userLocalDatasource: appPreferences != null ? UserLocalDatasourcePrefsImpl(appPreferences) : null,
            ),
            'AppMetadataProvider',
          )
        : null;

    AppLogger? appLogger;
    try {
      final loggingConfig = remoteConfigService != null
          ? LoggingMapper.mapFromOverridesOnly(FeatureOverridesFactory.create(remoteConfigService.snapshot))
          : const LoggingConfig(logLevel: Level.INFO, monitorCheckInterval: Duration(seconds: 15));
      appLogger = await AppLogger.init(
        loggingConfig,
        CoreRemoteLoggingService.fromEnvironment(
          store: appPreferences != null ? RemoteLoggingConfigPrefsStore(appPreferences) : null,
          bufferUntilConfigured: false,
        ),
        () => appLabelsProvider?.logLabels ?? {},
        () => appLabelsProvider?.logIdentity,
      );
    } catch (e, st) {
      Logger.root.warning('IsolateContext: AppLogger init failed, continuing without remote logging', e, st);
    }

    final nativeLogForwarder = appPath != null
        ? (NativeLogForwarder(nativeLogFilePath: appPath.nativeLogFilePath, logger: Logger('callkeep'))..start())
        : null;

    return IsolateContext(
      secureStorage: secureStorage,
      remoteConfigService: remoteConfigService,
      appInfo: appInfo,
      deviceInfo: deviceInfo,
      packageInfo: packageInfo,
      appLabelsProvider: appLabelsProvider,
      nativeLogForwarder: nativeLogForwarder,
      appPath: appPath,
      logFile: logFile,
      appLogger: appLogger,
    );
  }
}

/// Extended isolate context for the CallKeep push-notification isolate.
///
/// Extends [IsolateContext] with push-specific data-layer dependencies:
/// file-system paths, TLS certificates, the SQLite database, and the
/// repositories consumed by [PushNotificationIsolateManager].
///
/// Does NOT hold [PushNotificationIsolateManager] itself to keep this class
/// free of feature-layer imports.
///
/// Critical fields ([incomingCallTypeRepository], [appCertificates]) are
/// required - failures there abort the push flow. All other push-specific
/// fields are nullable with best-effort init.
class PushIsolateContext extends IsolateContext {
  PushIsolateContext({
    required super.secureStorage,
    required this.incomingCallTypeRepository,
    required this.appCertificates,
    required this.localPushRepository,
    required this.locale,
    super.nativeLogForwarder,
    super.appPath,
    super.logFile,
    super.appLogger,
    super.remoteConfigService,
    super.appInfo,
    super.deviceInfo,
    super.packageInfo,
    super.appLabelsProvider,
    this.appDatabase,
    this.callLogsRepository,
  });

  /// Required - mode check (persistent vs pushBound). Throws on failure.
  final IncomingCallTypeRepository incomingCallTypeRepository;

  /// Required - TLS certificates for WebSocket. Throws on failure.
  final AppCertificates appCertificates;

  /// Nullable - best-effort. Null when [appPath] or DB open fails.
  final AppDatabase? appDatabase;

  /// Always initialised - uses FlutterLocalNotificationsPlugin, no DB dependency.
  final LocalPushRepository localPushRepository;

  /// Nullable - best-effort. Null when [appDatabase] is unavailable.
  final CallLogsRepository? callLogsRepository;

  /// User's selected locale, used to resolve localised strings in the isolate.
  final Locale locale;

  static Future<PushIsolateContext> init() async {
    // Phase 1 - critical: abort if these fail.
    final base = await IsolateContext.init(role: 'push');
    final (appPreferences, appCertificates) = await IsolateContext._releasingOnFailure(
      'push',
      () async => (await AppPreferencesImpl.init(), await AppCertificates.init()),
      logFile: base.logFile,
      nativeLogForwarder: base.nativeLogForwarder,
    );

    // Phase 2 - best-effort: failures are isolated, flow continues with nulls.
    AppDatabase? appDatabase;
    if (base.appPath != null) {
      Logger.root.info('IsolateDatabase.open call from PushIsolateContext.init');
      final appPath = base.appPath!;
      appDatabase = await _tryInit(() async {
        final db = IsolateDatabase.open(
          directoryPath: appPath.applicationDocumentsPath,
          tempDirectoryPath: appPath.temporaryPath,
        );
        // The connection opens on the first query; make it here, so a database
        // that cannot be opened - or a server that never answers - leaves the
        // context without one, as documented, instead of holding the call up.
        try {
          await db.customSelect('SELECT 1').get().timeout(const Duration(seconds: 10));
        } catch (_) {
          await db.close();
          rethrow;
        }
        return db;
      }, 'AppDatabase');
    } else {
      Logger.root.warning('PushIsolateContext: AppPath unavailable - skipping DB init');
    }

    final localPushRepository = LocalPushRepositoryFLNImpl();
    final callLogsRepository = appDatabase != null ? CallLogsRepository(appDatabase: appDatabase) : null;
    final locale = LocaleRepositoryPrefsImpl(appPreferences).getLocale();

    return PushIsolateContext(
      secureStorage: base.secureStorage,
      remoteConfigService: base.remoteConfigService,
      appInfo: base.appInfo,
      deviceInfo: base.deviceInfo,
      packageInfo: base.packageInfo,
      appLabelsProvider: base.appLabelsProvider,
      nativeLogForwarder: base.nativeLogForwarder,
      incomingCallTypeRepository: IncomingCallTypeRepositoryPrefsImpl(appPreferences),
      appCertificates: appCertificates,
      appPath: base.appPath,
      logFile: base.logFile,
      appLogger: base.appLogger,
      appDatabase: appDatabase,
      localPushRepository: localPushRepository,
      callLogsRepository: callLogsRepository,
      locale: locale,
    );
  }

  Future<void> dispose() async {
    await nativeLogForwarder?.dispose();
    await appDatabase?.close();
    // The logs are not given up here: the callback logs after this and releases them
    // after its last record.
  }
}
