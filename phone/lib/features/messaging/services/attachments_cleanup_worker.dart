import 'dart:async';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/repositories/repositories.dart';

final _logger = Logger('AttachmentsCleanupWorker');

/// Removes what the attachments leave on the device and nobody needs any
/// more, at its start and then every [every] while the app runs: an app that
/// takes calls may run for days, and what is cleaned only at a start would
/// wait for the next one.
///
/// A pass is everything that goes by age or by being nobody's:
///
/// - the cache of stored attachments, by the period and the size the user
///   set, and the copies made of its files for other apps, by a period of
///   their own (`AttachmentsRepository.trim`);
/// - the folders of the outbox that no unsent message owns
///   (`AttachmentsOutboxRepository.sweepFiles`).
///
/// What goes on an event stays with that event: Clear and a sign-out wipe the
/// cache, and a deleted message takes its files with it.
class AttachmentsCleanupWorker {
  AttachmentsCleanupWorker(
    this._attachmentsRepository,
    this._attachmentsOutboxRepository,
    this._attachmentsSettingsRepository, {
    this.every = const Duration(hours: 1),
  });

  final AttachmentsRepository _attachmentsRepository;
  final AttachmentsOutboxRepository _attachmentsOutboxRepository;
  final AttachmentsSettingsRepository _attachmentsSettingsRepository;

  /// How often a pass runs after the first. A pass is one walk over two
  /// folders, so it costs little; the periods it keeps are in days and hours.
  final Duration every;

  Timer? _timer;
  bool _passing = false;
  bool _disposed = false;

  void init() {
    _logger.fine('Initialising...');
    unawaited(pass());
    _timer = Timer.periodic(every, (_) => unawaited(pass()));
  }

  void dispose() {
    _logger.fine('Disposing...');
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }

  /// One pass; a pass asked for while one runs is not started. Each part
  /// stands alone: a failure of one does not keep the other from running.
  Future<void> pass() async {
    if (_passing || _disposed) return;
    _passing = true;
    try {
      // Read at each pass: the user may have changed them since the last.
      final settings = _attachmentsSettingsRepository.getAttachmentsSettings();
      try {
        await _attachmentsRepository.trim(unusedFor: settings.keepFor, maxBytes: settings.cacheLimitBytes);
      } catch (e) {
        // The type alone: a failure of the file system names a path.
        _logger.warning('The cache of attachments was not trimmed: ${e.runtimeType}');
      }
      try {
        final removed = await _attachmentsOutboxRepository.sweepFiles();
        if (removed > 0) _logger.info('The outbox of attachments was swept of $removed folders nobody owns');
      } catch (e) {
        _logger.warning('The outbox of attachments was not swept: ${e.runtimeType}');
      }
    } finally {
      _passing = false;
    }
  }
}
