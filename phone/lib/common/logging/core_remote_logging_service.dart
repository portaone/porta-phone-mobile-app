import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'package:clock/clock.dart';
import 'package:logging/logging.dart';
import 'package:logging_appenders/logging_appenders.dart';

import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/models/models.dart';

import 'anonymizing_formatter.dart';
import 'filtered_logz_io_appender.dart';
import 'remote_formatter.dart';
import 'remote_logging_config.dart';
import 'remote_logging_config_store.dart';
import 'remote_logging_service.dart';

final _logger = Logger('CoreRemoteLoggingService');

/// Builds the appender that posts records to [endpoint].
typedef RemoteLogAppenderFactory = FilteredLogzIoAppender Function({
  required Uri endpoint,
  required Level minLevel,
  required LogRecordFormatter formatter,
  required Map<String, String> labels,
  required Map<String, String> Function() identityFields,
});

/// Where the service stands on sending records.
enum RemoteLoggingState {
  /// No word from a core yet: records are held in memory, nothing is sent.
  unknown,

  /// Records are sent to the endpoint of the current config.
  enabled,

  /// Nothing is held or sent.
  disabled,
}

/// Sends the app's logs to the log receiver of WebTrit Core.
///
/// The core decides, through `mobile_remote_logging` of its system info,
/// whether logs are sent, from which level, whether they are anonymized and
/// until when. Until the app knows that, the records are kept in a bounded
/// buffer, so that a session the core turns logging on for still has its
/// start; they are sent once the config says so and dropped once it says no.
///
/// The config is applied with [applyConfig] (or [applyFromCore]) and stored,
/// so the next start, a background isolate and a logged-out app all begin
/// from the last answer of the core.
class CoreRemoteLoggingService implements RemoteLoggingService {
  /// Labels the remote records go without: whether anybody is signed in is whether their identity names
  /// anyone, read with every record, while a label is read once per appender and goes stale at a sign-out.
  static const identityLabelKeys = ['authorization'];

  CoreRemoteLoggingService({
    this.store,
    this.bufferCapacity = defaultBufferCapacity,
    this.bufferUntilConfigured = true,
    RemoteLogAppenderFactory? appenderFactory,
    int appenderBatchSize = FilteredLogzIoAppender.defaultBatchSize,
  }) : _appenderFactory = appenderFactory ?? _defaultAppenderFactory(appenderBatchSize) {
    final stored = _readStored();
    if (stored != null) {
      _apply(stored);
    } else if (!bufferUntilConfigured) {
      _apply(RemoteLoggingConfig.disabled);
    }
  }

  /// Built from the dart-defines: the size of the batches sent.
  factory CoreRemoteLoggingService.fromEnvironment({
    RemoteLoggingConfigStore? store,
    bool bufferUntilConfigured = true,
  }) {
    return CoreRemoteLoggingService(
      store: store,
      bufferUntilConfigured: bufferUntilConfigured,
      appenderBatchSize: EnvironmentConfig.REMOTE_LOGZIO_LOGGING_BUFFER_SIZE,
    );
  }

  /// The labels that stay the same for a build, an installation or a sign-in. Sent with every record
  /// they made most of its size; they go in a record of their own instead ([detailsMessagePrefix]),
  /// the first one each appender sends, so every stretch of records sent under one config and one
  /// set of labels still names them.
  static const detailsLabelKeys = ['packageName', 'storeVersion', 'buildNumber', 'tenantId', 'embeddedUrls'];

  /// How the record of [detailsLabelKeys] starts.
  static const detailsMessagePrefix = 'App details: ';

  /// How many records are held while the config is unknown; the oldest go first.
  static const defaultBufferCapacity = 2000;

  /// The level used when the core does not name one. A core that carries
  /// remote logging always names a level, so this is only a guard against a
  /// block without one.
  static const defaultLevel = Level.INFO;

  /// Where the config is kept between runs; null keeps it in memory only.
  final RemoteLoggingConfigStore? store;

  final int bufferCapacity;

  /// Whether records are held until a config arrives. Off where nothing will
  /// ever bring one - a background isolate never asks the core - so that the
  /// isolate does not fill memory for nothing.
  final bool bufferUntilConfigured;

  final RemoteLogAppenderFactory _appenderFactory;

  final _buffer = ListQueue<LogRecord>();
  RemoteLoggingState _state = RemoteLoggingState.unknown;
  RemoteLoggingConfig? _config;

  /// The labels as [initialize] got them.
  Map<String, String> _givenLabels = const {};

  /// The labels sent with every record: [_givenLabels] without [detailsLabelKeys] and [identityLabelKeys].
  Map<String, String> _labels = const {};
  RemoteLogIdentity? Function()? _readIdentity;

  /// The record of [detailsLabelKeys], empty when none was given.
  String _details = '';
  StreamSubscription<LogRecord>? _subscription;
  FilteredLogzIoAppender? _appender;
  Timer? _expiryTimer;
  bool _disposed = false;
  Level _notifiedMinLevel = Level.OFF;

  @override
  void Function()? onMinLevelChanged;

  RemoteLoggingState get state => _state;

  RemoteLoggingConfig? get config => _config;

  /// The records held while the config is unknown, oldest first.
  @visibleForTesting
  List<LogRecord> get bufferedRecords => List.unmodifiable(_buffer);

  @override
  Level get minLevel => _state == RemoteLoggingState.enabled ? _effectiveLevel(_config!) : Level.OFF;

  /// Starts taking records from the root logger, or updates the [labels] sent
  /// with every record when called again; those of [detailsLabelKeys] are sent
  /// once per appender, in a record of their own.
  @override
  void initialize(Map<String, String> labels) {
    if (_disposed) return;
    _subscription ??= Logger.root.onRecord.listen(_handle);
    // The shell asks for this on every build; the labels rarely change.
    if (mapEquals(labels, _givenLabels)) return;
    _givenLabels = labels;
    _labels = {
      for (final entry in labels.entries)
        if (!detailsLabelKeys.contains(entry.key) && !identityLabelKeys.contains(entry.key)) entry.key: entry.value,
    };
    final details = [
      for (final key in detailsLabelKeys)
        if (labels.containsKey(key)) '$key=${labels[key]}',
    ];
    _details = details.isEmpty ? '' : '$detailsMessagePrefix${details.join('; ')}';
    if (_state == RemoteLoggingState.enabled) {
      // Labels are fixed per appender; a new one carries the new labels.
      _replaceAppender(_config!);
    }
  }

  @override
  set readIdentity(RemoteLogIdentity? Function()? read) => _readIdentity = read;

  /// Applies the `mobile_remote_logging` block of a core that answered at
  /// [tenantUrl]; null, the block of a core that has none, turns logging off.
  void applyFromCore(MobileRemoteLoggingInfo? info, Uri tenantUrl) {
    applyConfig(RemoteLoggingConfig.fromCore(info, tenantUrl));
  }

  /// Applies [config] and stores it for the next start and for background isolates.
  void applyConfig(RemoteLoggingConfig config) {
    if (_disposed) return;
    // Every poll brings the same answer; neither the appender nor the store
    // has anything to do then.
    if (config == _config) return;
    _apply(config);
    final store = this.store;
    if (store != null) {
      unawaited(store.write(config).catchError((Object e, StackTrace s) => _logger.warning('Failed to store', e, s)));
    }
  }

  RemoteLoggingConfig? _readStored() {
    try {
      return store?.read();
    } catch (e, s) {
      _logger.warning('Failed to read the stored remote logging config', e, s);
      return null;
    }
  }

  void _apply(RemoteLoggingConfig config) {
    final previous = _config;
    final previousState = _state;
    _config = config;

    if (!config.isActiveAt(clock.now())) {
      _disable();
    } else if (previousState == RemoteLoggingState.enabled && previous != null && _sameSending(previous, config)) {
      // Only the end moved: the records keep going where they went.
      _scheduleExpiry(config.expiresAt);
    } else if (previousState != RemoteLoggingState.enabled || previous != config) {
      _enable(config);
    }

    if (previousState != _state || previous != config) {
      _logger.info('Remote logging ${_state.name}: $config');
    }
    _notifyMinLevel();
  }

  static bool _sameSending(RemoteLoggingConfig a, RemoteLoggingConfig b) =>
      a.enabled == b.enabled && a.anonymization == b.anonymization && a.level == b.level && a.endpoint == b.endpoint;

  void _notifyMinLevel() {
    final level = minLevel;
    if (level == _notifiedMinLevel) return;
    _notifiedMinLevel = level;
    onMinLevelChanged?.call();
  }

  void _enable(RemoteLoggingConfig config) {
    _state = RemoteLoggingState.enabled;
    _replaceAppender(config);
    _scheduleExpiry(config.expiresAt);

    // The appender batches what it is handed, so the held records go out in
    // full batches rather than one request each.
    final appender = _appender!;
    while (_buffer.isNotEmpty) {
      appender.handle(_buffer.removeFirst());
    }
  }

  void _disable() {
    _state = RemoteLoggingState.disabled;
    _buffer.clear();
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final appender = _appender;
    _appender = null;
    if (appender != null) unawaited(appender.discard());
  }

  void _replaceAppender(RemoteLoggingConfig config) {
    final old = _appender;
    final formatter = AnonymizingFormatter(
      anonymizationType: config.anonymization ? AnonymizationType.full : AnonymizationType.none,
      wrappedFormatter: const RemoteFormatter(),
    );
    _appender = _appenderFactory(
      endpoint: config.endpoint!,
      minLevel: _effectiveLevel(config),
      formatter: formatter,
      labels: _labels,
      identityFields: () => _identityFields(anonymized: config.anonymization),
    );
    // First, whatever level the receiver takes: the records after it do not carry these labels.
    if (_details.isNotEmpty) _appender!.handleUnfiltered(LogRecord(Level.INFO, _details, _logger.name));
    // The records the old appender holds were taken under the settings they
    // were meant for; let it send them.
    if (old != null) unawaited(old.dispose());
  }

  void _scheduleExpiry(DateTime? expiresAt) {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (expiresAt == null) return;
    // A long delay is cut into steps: on the web a timer longer than about
    // 24 days fires at once.
    final remaining = expiresAt.difference(clock.now());
    final delay = remaining > _maxExpiryStep ? _maxExpiryStep : remaining;
    _expiryTimer = Timer(delay, _checkExpiry);
  }

  static const _maxExpiryStep = Duration(days: 1);

  void _checkExpiry() {
    final config = _config;
    if (_state != RemoteLoggingState.enabled || config == null) return;
    if (config.isActiveAt(clock.now())) {
      _scheduleExpiry(config.expiresAt);
    } else {
      _disable();
      _logger.info('Remote logging expired at ${config.expiresAt}');
      _notifyMinLevel();
    }
  }

  Level _effectiveLevel(RemoteLoggingConfig config) => config.level ?? defaultLevel;

  void _handle(LogRecord record) {
    switch (_state) {
      case RemoteLoggingState.unknown:
        _buffer.addLast(record);
        while (_buffer.length > bufferCapacity) {
          _buffer.removeFirst();
        }
      case RemoteLoggingState.enabled:
        // The timer may be late, or the clock changed under it: every record
        // checks the end on its own.
        final config = _config!;
        if (!config.isActiveAt(clock.now())) {
          _checkExpiry();
          return;
        }
        _appender?.handle(record);
      case RemoteLoggingState.disabled:
        break;
    }
  }

  /// Stops taking records and sends what the appender still holds.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _buffer.clear();
    onMinLevelChanged = null;
    _expiryTimer?.cancel();
    _expiryTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    final appender = _appender;
    _appender = null;
    await appender?.dispose();
  }

  /// The `identity` field of the records, from who the app acts as: the ids always, the numbers only
  /// while [anonymized] is off - the anonymization of the config decides what of it goes out, as it decides
  /// the masking.
  Map<String, String> _identityFields({required bool anonymized}) {
    final identity = _readIdentity?.call();
    if (identity == null) return const {};
    final numbers = anonymized ? null : identity.numbers;
    return {
      if (identity.userId.isNotEmpty) 'userId': identity.userId,
      if (identity.tenantId.isNotEmpty) 'tenantId': identity.tenantId,
      if (numbers?.main case final main? when main.isNotEmpty) 'number': main,
      if (numbers?.ext case final ext? when ext.isNotEmpty) 'ext': ext,
      if (numbers?.additional case final additional? when additional.isNotEmpty)
        'additionalNumbers': additional.join(', '),
    };
  }

  static RemoteLogAppenderFactory _defaultAppenderFactory(int batchSize) {
    return ({required endpoint, required minLevel, required formatter, required labels, required identityFields}) {
      return FilteredLogzIoAppender(
        formatter: formatter,
        url: endpoint.toString(),
        batchSize: batchSize > 0 ? batchSize : FilteredLogzIoAppender.defaultBatchSize,
        labels: labels,
        identityFields: identityFields,
        minLevel: minLevel,
      );
    };
  }
}
