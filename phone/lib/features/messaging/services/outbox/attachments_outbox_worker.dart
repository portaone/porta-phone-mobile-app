import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shares.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_preparer.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

final _logger = Logger('AttachmentsOutboxWorker');

/// Prepares and uploads the files of messages not sent yet, one worker for
/// the whole app whatever the conversation.
///
/// It goes by the table of outbox files the way the workers of messages go by
/// theirs, and the table is all it knows: what waits, what is being prepared,
/// what is being uploaded, what failed. Two loops, each taking one file at a
/// time - the oldest that needs its stage - so the phone converts one file and
/// uploads one file at once, the upload of one beside the preparing of the
/// next. The workers of messages read the outcome from the rows and send a
/// message once all its files are on the core.
///
/// An upload that did not end well leaves its file alone for a while, longer
/// after each failure, and the upload loop goes on with the files of other
/// messages meanwhile: one file the core or a proxy
/// before it keeps turning away must not hold every other file back, nor be
/// sent again every second over a network the user pays for.
class AttachmentsOutboxWorker {
  AttachmentsOutboxWorker(
    this._outboxRepository,
    this._limits,
    this._core,
    this._appLifecycle, {
    AttachmentPreparer preparer = const AttachmentPreparer(),
    Duration pause = const Duration(seconds: 1),
    Duration retryPause = const Duration(seconds: 2),
  }) : _preparer = preparer,
       _pause = pause,
       _retryPause = retryPause;

  final AttachmentsOutboxRepository _outboxRepository;
  final OutboxAttachmentLimits _limits;

  /// Uploads go through it: one that loses its connection while the core
  /// cannot be reached waits there for the core, and comes back from it as a
  /// failure only where the core answers.
  final WhenReachable _core;
  final AppLifecycle _appLifecycle;
  final AttachmentPreparer _preparer;

  /// The wait before a loop looks at the table again when it found nothing
  /// to do, or after a stage that did not end well.
  final Duration _pause;

  /// How long a file is left alone after the first counted failure of its
  /// upload; twice as long after each further one. With [attemptsLimit] tries
  /// that is 2 to 64 seconds, about two minutes from the first failure to
  /// the last try.
  final Duration _retryPause;

  /// The files left alone for now after an upload that did not end well, by
  /// their ids. In memory: a pause is seconds or minutes long, and an app
  /// that starts again may as well try at once.
  final _resting = ExpiringSet<String>();

  /// How many times in all a stage of a file is tried when it fails for a
  /// reason that may pass - a fault of the server, an upload that stood
  /// still, a connection that went while the core could be reached, a
  /// conversion that broke. A connection that went while the core could not
  /// be reached costs none, nor does a core that takes no uploads for now,
  /// and a refusal of the core ends the file at once: [_upload] tells them by
  /// the kind of the error before anything is counted.
  static const attemptsLimit = 7;

  static const _retryBackoff = ExponentialBackoff();

  /// How long a file is left alone when the core takes no uploads for now
  /// and did not say for how long.
  static const busyPause = Duration(seconds: 30);

  /// How many times the app may end in the conversion of one file before the
  /// file is given up. A converter that crashes the process reaches no
  /// handler here, so it is no attempt of [attemptsLimit]: left uncounted,
  /// the file would be converted again a second after every start, and the
  /// app would end at every start with no way to reach the message. It is few
  /// on purpose - each one is an app that closed in the user's hands - and
  /// more than one, since the app may also be closed or killed by something
  /// else while a long video is converted.
  static const interruptionsLimit = 3;

  /// How much further a stage must have come, or how long ago the last
  /// write was, for its progress to be written again: the screen animates
  /// between the writes, and a row written on every chunk would keep the
  /// database busy for nothing.
  static const progressWriteDelta = 0.05;
  static const progressInterval = Duration(milliseconds: 500);

  /// The most an upload is shown as done before the core has answered it.
  static const uploadProgressShownAtMost = 0.95;

  /// How often a running stage looks whether its file is still wanted.
  static const wantedCheckInterval = Duration(seconds: 1);

  bool _disposed = false;

  /// The prepare loop waits for the app to come back in front
  /// ([_backInFront]); completed by that, or by [dispose].
  Completer<void>? _waitForFront;

  void init() {
    _logger.fine('Initialising...');

    // A stage that was running when the app died left its mark on its row:
    // nothing runs now, and the stage begins again from the row.
    final ready = _start();
    _loop(ready, nextToPrepare, _prepare, 'prepare');
    _loop(ready, (files) => nextToUpload(files, resting: _resting.contains), _upload, 'upload');
  }

  void dispose() {
    _logger.fine('Disposing...');
    _disposed = true;
    final waiting = _waitForFront;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  Future<void> _start() async {
    try {
      await _outboxRepository.clearStages();
    } catch (e, s) {
      _report(e, s, 'start');
    }
  }

  void _loop(
    Future<void> ready,
    OutboxFile? Function(List<OutboxFile> files) next,
    Future<bool> Function(OutboxFile queued) stage,
    String name,
  ) {
    Future.doWhile(() async {
      await ready;
      if (_disposed) return false;

      var goOn = false;
      // A pass that throws must not end the loop: the files would stop for
      // the rest of the session with nothing to say so.
      try {
        final file = next(await _outboxRepository.getFiles());
        if (file != null) goOn = await stage(file);
      } catch (e, s) {
        _report(e, s, name);
      }

      if (!goOn) await Future<void>.delayed(_pause);
      return true;
    });
  }

  /// The oldest file that waits to be prepared, of the messages no file of
  /// which has failed: a message that cannot go as the user made it is left
  /// as it stands until the user decides.
  static OutboxFile? nextToPrepare(List<OutboxFile> files) {
    return _nextOf(files, (file) => !file.isPrepared && !file.isUploaded && file.sourcePath != null);
  }

  /// The oldest prepared file not on the core yet, by the same rule, and not
  /// one [resting] says is left alone for now.
  static OutboxFile? nextToUpload(List<OutboxFile> files, {bool Function(String id)? resting}) {
    return _nextOf(files, (file) => file.isPrepared && !file.isUploaded && !(resting?.call(file.id) ?? false));
  }

  static OutboxFile? _nextOf(List<OutboxFile> files, bool Function(OutboxAttachment file) waits) {
    final failed = files.where((f) => f.file.isFailed).toList();
    for (final candidate in files) {
      if (candidate.file.isFailed || !waits(candidate.file)) continue;
      if (failed.any(candidate.sameMessage)) continue;
      return candidate;
    }
    return null;
  }

  /// Makes the file to upload and its thumbnail. Answers whether the loop
  /// may go straight on to the next file.
  Future<bool> _prepare(OutboxFile queued) async {
    final file = queued.file;
    if (file.interruptions >= interruptionsLimit) {
      _logger.warning('The app ended $interruptionsLimit times while ${_describe(queued)} was prepared, given up');
      await _outboxRepository.setFailure(file.id, OutboxAttachment.attemptsSpentFailure);
      return true;
    }
    if (!await _outboxRepository.setStage(file.id, OutboxAttachmentStage.preparing, null)) return true;

    final watch = _StageWatch(_outboxRepository, file.id, OutboxAttachmentStage.preparing);
    final away = _AwayWatch(_appLifecycle);
    try {
      final source = _outboxRepository.file(file.sourcePath!);
      if (!await source.exists()) {
        _logger.warning('${_describe(queued)} lost its copy, failed as ${OutboxAttachment.sourceMissingFailure}');
        await _outboxRepository.setFailure(file.id, OutboxAttachment.sourceMissingFailure);
        return true;
      }

      final made = await _preparer.prepare(
        file.kind,
        source,
        source.parent,
        target: _limits.targetOf(queued.kind, ceiling: await _ceilingOf(queued, source)),
        contentType: file.contentType,
        onProgress: watch.onProgress,
        cancel: watch.cancelled,
      );
      // What was made is measured, whatever the kind: a picture and a video
      // are not held to the largest file when picked, since they are made
      // smaller, and the core would take the whole upload before refusing it.
      final size = await made.file.length();
      final maxFileSize = _limits.maxFileSizeOf(queued.kind);
      if (maxFileSize != null && size > maxFileSize) {
        _logger.warning('${_describe(queued)} is over the largest file once made, failed as $kAttachmentTooLargeCode');
        await _outboxRepository.setFailure(file.id, kAttachmentTooLargeCode);
        return true;
      }
      final thumbnail = made.thumbnail;
      final prepared = PreparedOutboxFile(
        preparedPath: _relative(file.id, made.file),
        contentType: made.contentType,
        size: size,
        width: made.width,
        height: made.height,
        durationMs: made.durationMs,
        preview: made.preview,
        thumbnailPath: thumbnail != null ? _relative(file.id, thumbnail) : null,
        thumbnailWidth: made.thumbnailWidth,
        thumbnailHeight: made.thumbnailHeight,
        fileName: made.renamedFrom(file.fileName),
      );
      // The message went while the stage ran: its files go with it.
      if (!await _outboxRepository.setPrepared(file.id, prepared)) await _outboxRepository.removeFiles(file.id);
      return true;
    } on AttachmentPreparingCancelled {
      await _outboxRepository.removeFiles(file.id);
      return true;
    } on AttachmentNotPrepared catch (e) {
      if (away.wasAway) return _prepareAgainInFront(queued, e);
      _logger.warning('${_describe(queued)} not prepared: $e');
      await _outboxRepository.setFailure(file.id, e.rowFailure);
      return true;
    } catch (e, s) {
      if (away.wasAway) return _prepareAgainInFront(queued, e);
      _logger.warning('Preparing ${_describe(queued)} failed, attempt: ${file.attempts}', e, s);
      await _afterPassingFailure(queued, e, s, 'prepare');
      return false;
    } finally {
      watch.end();
      away.end();
    }
  }

  /// A conversion failed, and the app was put away at some moment of it. That
  /// says nothing of the file: a system that suspends the app, or takes the
  /// encoder from an app out of sight as iOS does, breaks a conversion that
  /// would have ended well. The file is not failed and nothing is counted; it
  /// is made again once the app is back in front, and the loop waits for that
  /// here, since what it would take next would be broken the same way.
  Future<bool> _prepareAgainInFront(OutboxFile queued, Object error) async {
    _logger.info('${_describe(queued)} was not prepared with the app put away (${error.runtimeType}): again in front');
    await _outboxRepository.clearStage(queued.file.id);
    await _backInFront();
    return true;
  }

  /// Completes when the app is in front, at once when it is; and when the
  /// worker is disposed, so that nothing is left waiting on the app.
  Future<void> _backInFront() async {
    final foreground = _appLifecycle.foreground;
    if (foreground.value || _disposed) return;

    final waiting = _waitForFront = Completer<void>();
    void onChange() {
      if (foreground.value && !waiting.isCompleted) waiting.complete();
    }

    foreground.addListener(onChange);
    try {
      await waiting.future;
    } finally {
      foreground.removeListener(onChange);
      _waitForFront = null;
    }
  }

  /// The most bytes the file of [queued], whose copy is [source], may be
  /// made: its part of the size its message may have, counted from the other
  /// files of the message as they stand now. Null where a message has no
  /// size of its own.
  Future<int?> _ceilingOf(OutboxFile queued, File source) async {
    final messageSize = _limits.messageSizeOf(queued.kind, sender: await _outboxRepository.senderOf(queued));
    if (messageSize == null) return null;

    var settled = 0;
    final waiting = <FileClaim>[];
    for (final other in await _outboxRepository.getFiles()) {
      if (other.file.id == queued.file.id || !other.sameMessage(queued)) continue;
      final claim = await _claimOf(other.file, null);
      if (claim.weight == 0) {
        settled += claim.floor;
      } else {
        waiting.add(claim);
      }
    }
    return SizedMessageShares.ceilingOf(
      messageSize,
      settled: settled,
      own: await _claimOf(queued.file, source),
      waiting: waiting,
    );
  }

  /// What [file] asks of its message: the size it has once made, or what
  /// its copy ([source], looked up when not given) says it can be made.
  Future<FileClaim> _claimOf(OutboxAttachment file, File? source) async {
    final madeSize = file.size;
    if ((file.isPrepared || file.isUploaded) && madeSize != null) return (floor: madeSize, weight: 0);

    final sourcePath = file.sourcePath;
    final copy = source ?? (sourcePath != null ? _outboxRepository.file(sourcePath) : null);
    final size = copy != null && await copy.exists() ? await copy.length() : 0;
    return SizedMessageShares.claimOf(
      file.kind,
      size: size,
      durationMs: file.durationMs,
      contentType: file.contentType,
    );
  }

  /// Sends the prepared file to the core. Answers whether the loop may go
  /// straight on to the next file.
  Future<bool> _upload(OutboxFile queued) async {
    final file = queued.file;
    if (!await _outboxRepository.setStage(file.id, OutboxAttachmentStage.uploading, 0)) return true;

    final prepared = _outboxRepository.file(file.preparedPath!);
    // A stage is done only while its file is there: without it the row goes
    // back to be prepared again.
    if (!await prepared.exists()) {
      await _outboxRepository.setUnprepared(file.id);
      return true;
    }
    final thumbnailPath = file.thumbnailPath;
    final thumbnail = thumbnailPath != null ? _outboxRepository.file(thumbnailPath) : null;

    // What is told is what was handed over to the connection, and its last
    // part may still wait there: the stage is done when the core answers, not
    // when the count reaches the end.
    final watch = _StageWatch(
      _outboxRepository,
      file.id,
      OutboxAttachmentStage.uploading,
      shownAtMost: uploadProgressShownAtMost,
    );
    try {
      final sentThumbnail = thumbnail != null && await thumbnail.exists() ? thumbnail : null;
      // While the core cannot be reached - no network, a network with no way
      // out, a core that restarts - a connection that went is no failure of
      // the file: the upload waits for the core and is made again, as a
      // message waits for its socket, and nothing is counted.
      final attachmentId = await _core.run(
        () => _outboxRepository.upload(
          file,
          prepared: prepared,
          thumbnail: sentThumbnail,
          onProgress: watch.onProgress,
          cancel: watch.cancelled,
        ),
        isConnectionFailure: (error) => error is AttachmentUploadLost,
        // Nothing runs on the file while it waits: its row says so.
        onWaiting: () => unawaited(_outboxRepository.clearStage(file.id)),
        cancel: watch.cancelled,
      );
      if (!await _outboxRepository.setUploaded(file.id, attachmentId)) await _outboxRepository.removeFiles(file.id);
      return true;
    } on AttachmentUploadCancelled {
      await _outboxRepository.removeFiles(file.id);
      return true;
    } on WhenReachableStopped {
      // The wait for the core was called off: the message went, and its
      // files go with it; or the worker is going, and the file stays as it is.
      if (watch.isCancelled) await _outboxRepository.removeFiles(file.id);
      return true;
    } on AttachmentUploadBusy catch (e) {
      // Nothing is wrong with the file: the core has no room for an upload
      // now. It is left alone for as long as the core asked, and not counted.
      final wait = e.retryAfter ?? busyPause;
      _logger.info('Core takes no uploads for now: ${_describe(queued)} waits ${wait.inSeconds} s');
      await _outboxRepository.clearStage(file.id);
      _resting.add(file.id, wait);
      return true;
    } on AttachmentUploadLost catch (e, s) {
      // The core answers, and the connection still goes under this file: when
      // that happens again and again it may be the answer to the file itself
      // - a proxy that closes on a body it will not take - so it is counted,
      // like any passing failure. No crash report at the end: a bad network
      // is no fault of the app.
      _logger.warning('The connection went under the upload of ${_describe(queued)}, attempt: ${file.attempts}');
      await _afterUploadFailure(queued, e, s, report: false);
      return true;
    } on AttachmentUploadRefused catch (e) {
      _logger.warning('Core refused ${_describe(queued)}: ${e.code}');
      await _outboxRepository.setFailure(file.id, e.code);
      return true;
    } catch (e, s) {
      _logger.warning('Uploading ${_describe(queued)} failed, attempt: ${file.attempts}', e, s);
      await _afterUploadFailure(queued, e, s);
      return true;
    } finally {
      watch.end();
    }
  }

  /// An upload failed for a reason that may pass: counted as
  /// [_afterPassingFailure] counts, and while the file has tries left it is
  /// left alone for a pause that grows with them.
  Future<void> _afterUploadFailure(OutboxFile queued, Object error, StackTrace stack, {bool report = true}) async {
    final file = queued.file;
    await _afterPassingFailure(queued, error, stack, 'upload', report: report);
    if (file.attempts + 1 < attemptsLimit) {
      _resting.add(file.id, _retryBackoff.next(file.attempts, _retryPause));
    }
  }

  /// A stage failed for a reason that may pass: it is counted, and the
  /// failure that reaches [attemptsLimit] fails the file for good.
  Future<void> _afterPassingFailure(
    OutboxFile queued,
    Object error,
    StackTrace stack,
    String stage, {
    bool report = true,
  }) async {
    final file = queued.file;
    if (file.attempts + 1 < attemptsLimit) {
      await _outboxRepository.setAttempts(file.id, file.attempts + 1);
      return;
    }
    await _outboxRepository.setFailure(file.id, OutboxAttachment.attemptsSpentFailure);
    // The context stays the same for every file, so the crash reports of one
    // fault are counted together; the warning before it names the file.
    if (report) _report(error, stack, '$stage.afterAttemptsExceeded');
  }

  /// What finds [queued] in a log: the row's id, the kind of the file, and
  /// the kind and key of its message. Never its name or a link: a log may
  /// leave the device.
  static String _describe(OutboxFile queued) {
    final file = queued.file;
    return 'file ${file.id} (${file.kind.name}) of ${queued.kind.name} message ${queued.entryKey}';
  }

  String _relative(String id, File inFolder) => _outboxRepository.relative(id, inFolder.uri.pathSegments.last);

  void _report(Object error, StackTrace stack, String context) {
    _logger.severe('[$context] An error occurred: $error', error, stack);
    CrashlyticsUtils.recordError(error, stack: stack, reason: 'AttachmentsOutboxWorker: $context');
  }
}

/// Tells whether the app was put away at any moment of a stage: at its start,
/// or since.
class _AwayWatch {
  _AwayWatch(this._appLifecycle) : wasAway = isAppLifecycleAway(_appLifecycle.state.value) {
    _appLifecycle.state.addListener(_onChange);
  }

  final AppLifecycle _appLifecycle;
  bool wasAway;

  void _onChange() {
    if (isAppLifecycleAway(_appLifecycle.state.value)) wasAway = true;
  }

  void end() => _appLifecycle.state.removeListener(_onChange);
}

/// Watches one stage that runs on one file: writes how far it is to the
/// file's row, seldom, and learns that the file is not wanted any more - its
/// message was thrown away - so the stage can be called off.
class _StageWatch {
  _StageWatch(this._outboxRepository, this._id, this._stage, {this.shownAtMost = 1}) {
    // Read, not written: a write would wake everyone who watches the outbox.
    // The writes of progress tell it too, but they end once the last byte is
    // handed over, and a stage that tells no progress writes nothing at all.
    _wanted = Timer.periodic(AttachmentsOutboxWorker.wantedCheckInterval, (_) async {
      if (!await _outboxRepository.exists(_id)) _cancel();
    });
  }

  final AttachmentsOutboxRepository _outboxRepository;
  final String _id;
  final OutboxAttachmentStage _stage;

  /// The most the stage is shown as done before it has ended.
  final double shownAtMost;

  final _cancelled = Completer<void>();
  late final Timer _wanted;
  var _written = 0.0;
  var _writtenAt = DateTime.now();

  /// Completes when the file is not wanted any more.
  Future<void> get cancelled => _cancelled.future;

  /// Whether the file is not wanted any more.
  bool get isCancelled => _cancelled.isCompleted;

  void onProgress(double done) {
    final progress = done > shownAtMost ? shownAtMost : done;
    final now = DateTime.now();
    if (progress - _written < AttachmentsOutboxWorker.progressWriteDelta &&
        now.difference(_writtenAt) < AttachmentsOutboxWorker.progressInterval) {
      return;
    }
    _written = progress;
    _writtenAt = now;
    unawaited(_write(progress));
  }

  // A write that finds no row says the same as the timer does.
  Future<void> _write(double progress) async {
    if (!await _outboxRepository.setStage(_id, _stage, progress)) _cancel();
  }

  void _cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  void end() => _wanted.cancel();
}
