import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';
import 'package:logging_appenders/logging_appenders.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/models/models.dart';

final _logger = Logger('AppLogger');

class AppLogger implements Disposable {
  static Future<AppLogger> init(
    LoggingConfig config,
    RemoteLoggingService? remoteLoggingService,
    Map<String, String> Function() getLabels, [
    RemoteLogIdentity? Function()? getIdentity,
  ]) async {
    hierarchicalLoggingEnabled = true;
    // The socket library prints every frame at FINEST and the answer to a push at FINER: both carry
    // the text of a message.
    Logger('phoenix_socket.message').level = Level.OFF;
    Logger('phoenix_socket.push').level = Level.FINE;

    // Only what the previous setup of this isolate attached is replaced: a listener
    // someone else put on the root logger before (a background isolate's log file)
    // keeps its records.
    await _current?._release();

    // Anonymization is intentionally applied only to remote logs.
    // Console output is not anonymized to preserve full detail for local debugging.
    final console = _ConsoleAppender(level: config.logLevel)..attachToLogger(Logger.root);

    final instance = AppLogger._(remoteLoggingService, getLabels, console);
    remoteLoggingService?.onMinLevelChanged = instance._applyLevels;
    remoteLoggingService?.readIdentity = getIdentity;
    instance.updateRemoteLabels();
    instance.applyConfig(config);

    return _current = instance;
  }

  /// The logger [init] set up last in this isolate.
  static AppLogger? _current;

  AppLogger._(this._remoteLoggingService, this._getLabels, this._console);

  final RemoteLoggingService? _remoteLoggingService;
  final Map<String, String> Function() _getLabels;
  final _ConsoleAppender _console;
  LoggingConfig? _config;

  void applyConfig(LoggingConfig config) {
    // Called on every rebuild of the app's dependencies, mostly with the same config.
    final changed = _config?.logLevel != config.logLevel;
    _config = config;
    _applyLevels();
    if (changed) _logger.info('AppLogger log level applied: ${config.logLevel}');
  }

  /// Sets the root logger to the lower of the configured level and the level
  /// remote logging sends from: a record the root logger drops reaches no
  /// appender, so a core that asks for FINE would otherwise get nothing below
  /// the local level. The console keeps the configured level.
  void _applyLevels() {
    final config = _config;
    if (config == null) return;
    final remoteLevel = _remoteLoggingService?.minLevel ?? Level.OFF;
    final rootLevel = remoteLevel < config.logLevel ? remoteLevel : config.logLevel;
    _console.level = config.logLevel;
    EquatableConfig.stringify = rootLevel <= Level.FINE;
    if (Logger.root.level != rootLevel) {
      Logger.root.level = rootLevel;
      _logger.fine('Root log level: $rootLevel (local ${config.logLevel}, remote $remoteLevel)');
    }
  }

  /// Updates the labels sent with every remote record.
  ///
  /// Call this after authentication when coreUrl and tenantId become available.
  void updateRemoteLabels() {
    _remoteLoggingService?.initialize(_getLabels());
  }

  /// Releases the remote logging appender.
  ///
  /// The console appender attached in [init] is left in place on purpose: the
  /// root logger is shared with whatever process the app runs in, and clearing
  /// it here would silence a host that keeps running.
  @override
  Future<void> dispose() async {
    _remoteLoggingService?.onMinLevelChanged = null;
    await _remoteLoggingService?.dispose();
  }

  /// Detaches everything this logger attached, the console included, for the next [init].
  Future<void> _release() async {
    await _console.dispose();
    await dispose();
  }
}

/// Prints the records at or above [level], whatever lower level the root
/// logger lets through for remote logging.
class _ConsoleAppender extends PrintAppender {
  _ConsoleAppender({required this.level}) : super(formatter: const ColorFormatter());

  Level level;

  @override
  void handle(LogRecord record) {
    if (record.level >= level) super.handle(record);
  }
}
