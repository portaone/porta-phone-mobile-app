import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_checks.dart';
import 'package:webtrit_phone/features/messaging/models/outbox_attempts.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

import 'attachment_preparer.dart';

final _logger = Logger('AttachmentsOutboxWorker');

/// What a file of a message with a size asks of the message: the bytes it
/// takes at the least ([floor]) and its [weight] in what the message has
/// over the floors of its files. A file that goes as it is, and one made
/// already, asks its own size and nothing over it (weight 0).
typedef FileClaim = ({int floor, int weight});

/// How a file of an unsent message is prepared, by the kind of conversation
/// its message belongs to.
class AttachmentsOutboxTargets {
  const AttachmentsOutboxTargets({required this.chat, this.sms, this.groupMms});

  /// How the files of a chat are compressed.
  final AttachmentTarget chat;

  /// What the core lets an SMS carry; null where an SMS carries no files.
  /// The size of a message is read from it for the number the message is
  /// sent from ([AttachmentsInfo.forSender]).
  final AttachmentsInfo? sms;

  /// The same of a group message.
  final AttachmentsInfo? groupMms;

  /// How much of what a message has over the floors of its files a file of
  /// a kind is given, against the others: a video shows what it is short of
  /// soonest, a sound is past use once its speech is lost, and a picture is
  /// still a picture at a tenth of its size.
  static const _weights = {AttachmentKind.video: 4, AttachmentKind.audio: 2, AttachmentKind.image: 1};

  /// The bytes the files of a message of [kind] sent from [sender] may take
  /// together; null where a message has no size of its own.
  int? messageSizeOf(ConversationKind kind, {String? sender}) {
    return switch (kind) {
      ConversationKind.chat => null,
      ConversationKind.sms => sms?.forSender(sender).maxMessageSize,
      ConversationKind.groupMms => groupMms?.forSender(sender).maxMessageSize,
    };
  }

  /// What a file of [kind] not made yet, whose source is [size] bytes, asks
  /// of a message with a size.
  static FileClaim claimOf(AttachmentKind kind, {required int size, int? durationMs, String? contentType}) {
    final shrinks = AttachmentChecks.isMadeSmaller(kind, durationMs: durationMs, contentType: contentType);
    return (
      floor: AttachmentChecks.floorOf(kind, size: size, durationMs: durationMs, contentType: contentType),
      weight: shrinks ? _weights[kind] ?? 0 : 0,
    );
  }

  /// The most bytes the file that asks [own] may be made, in a message of
  /// [messageSize] whose other files take [settled] bytes for sure - made
  /// already, or going as they are - while [waiting] are still to be made.
  ///
  /// Every file is left its floor; what the message has over the floors is
  /// shared by weight among the files still to be made, this one included.
  /// Files are made one at a time, so what one leaves of its part is there
  /// for those made after it. A message that cannot hold even the floors
  /// gives each file its part of what there is, and the file then fails for
  /// its size.
  static int ceilingOf(
    int messageSize, {
    required int settled,
    required FileClaim own,
    Iterable<FileClaim> waiting = const [],
  }) {
    final left = messageSize - settled;
    final floors = waiting.fold(own.floor, (sum, claim) => sum + claim.floor);
    final spare = left - floors;
    if (spare < 0) return floors == 0 ? 0 : (left < 0 ? 0 : left) * own.floor ~/ floors;
    if (own.weight == 0) return own.floor;
    final weights = waiting.fold(own.weight, (sum, claim) => sum + claim.weight);
    return own.floor + spare * own.weight ~/ weights;
  }

  /// How a file of a message of [kind] is prepared: as [chat] says, and
  /// where the message has a size, within [ceiling] bytes.
  AttachmentTarget of(ConversationKind kind, {int? ceiling}) {
    if (messageSizeOf(kind) == null) return chat;
    return AttachmentTarget(image: chat.image, video: chat.video, ceiling: ceiling);
  }
}

/// Prepares and uploads the files of messages not sent yet, one worker for
/// the whole app whatever the conversation.
///
/// It goes by the table of outbox files the way the workers of messages go by
/// theirs, and the table is all it knows: what waits, what is being prepared,
/// what is being uploaded, what failed. Two loops, each taking one file at a
/// time - the oldest that needs its step - so the phone converts one file and
/// uploads one file at once, the upload of one beside the preparing of the
/// next. The workers of messages read the outcome from the rows and send a
/// message once all its files are on the core.
class AttachmentsOutboxWorker {
  AttachmentsOutboxWorker(
    this._files,
    this._targets, {
    AttachmentPreparer preparer = const AttachmentPreparer(),
    OutboxAttempts attempts = const OutboxAttempts(),
    Duration pause = const Duration(seconds: 1),
  }) : _preparer = preparer,
       _attempts = attempts,
       _pause = pause;

  final AttachmentsOutboxRepository _files;
  final AttachmentsOutboxTargets _targets;
  final AttachmentPreparer _preparer;
  final OutboxAttempts _attempts;

  /// The wait before a loop looks at the table again when it found nothing
  /// to do, or after a step that did not end well.
  final Duration _pause;

  /// How much further a step must have come, or how long ago the last
  /// write was, for its progress to be written again: the screen animates
  /// between the writes, and a row written on every chunk would keep the
  /// database busy for nothing.
  static const progressStep = 0.05;
  static const progressInterval = Duration(milliseconds: 500);

  /// The most an upload is shown as done before the core has answered it.
  static const uploadProgressCeiling = 0.95;

  /// How often a running step looks whether its file is still wanted.
  static const wantedCheckInterval = Duration(seconds: 1);

  static const sourceMissingFailure = 'source_missing';
  static const notPreparedFailure = 'not_prepared';

  /// A sound the device read when it was picked and could not convert.
  static const notConvertedFailure = 'not_converted';
  static const attemptsSpentFailure = 'attempts_spent';

  bool _disposed = false;

  void init() {
    _logger.fine('Initialising...');

    // A step that was running when the app died left its mark on its row:
    // nothing runs now, and the step begins again from the row.
    final ready = _start();
    _loop(ready, nextToPrepare, _prepare, 'prepare');
    _loop(ready, nextToUpload, _upload, 'upload');
  }

  void dispose() {
    _logger.fine('Disposing...');
    _disposed = true;
  }

  Future<void> _start() async {
    try {
      await _files.clearStages();
      final files = await _files.getFiles();
      await _files.sweepFilesOnce({for (final file in files) file.file.id});
    } catch (e, s) {
      _report(e, s, 'start');
    }
  }

  void _loop(
    Future<void> ready,
    OutboxFile? Function(List<OutboxFile> files) next,
    Future<bool> Function(OutboxFile file) step,
    String name,
  ) {
    Future.doWhile(() async {
      await ready;
      if (_disposed) return false;

      var goOn = false;
      // A pass that throws must not end the loop: the files would stop for
      // the rest of the session with nothing to say so.
      try {
        final file = next(await _files.getFiles());
        if (file != null) goOn = await step(file);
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

  /// The oldest prepared file not on the core yet, by the same rule.
  static OutboxFile? nextToUpload(List<OutboxFile> files) {
    return _nextOf(files, (file) => file.isPrepared && !file.isUploaded);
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
  Future<bool> _prepare(OutboxFile entry) async {
    final file = entry.file;
    if (!await _files.setStage(file.id, OutboxAttachmentStage.preparing, null)) return true;

    final watch = _StepWatch(_files, file.id, OutboxAttachmentStage.preparing);
    try {
      final source = _files.file(file.sourcePath!);
      if (!await source.exists()) {
        await _files.setFailure(file.id, sourceMissingFailure);
        return true;
      }

      final made = await _preparer.prepare(
        file.kind,
        source,
        source.parent,
        target: _targets.of(entry.kind, ceiling: await _ceilingOf(entry, source)),
        contentType: file.contentType,
        onProgress: watch.onProgress,
        cancel: watch.cancelled,
      );
      final thumbnail = made.thumbnail;
      final prepared = PreparedOutboxFile(
        preparedPath: _relative(file.id, made.file),
        contentType: made.contentType,
        size: await made.file.length(),
        width: made.width,
        height: made.height,
        durationMs: made.durationMs,
        preview: made.preview,
        thumbnailPath: thumbnail != null ? _relative(file.id, thumbnail) : null,
        thumbnailWidth: made.thumbnailWidth,
        thumbnailHeight: made.thumbnailHeight,
      );
      // The message went while the step ran: its files go with it.
      if (!await _files.setPrepared(file.id, prepared)) await _files.removeFiles(file.id);
      return true;
    } on AttachmentPreparingCancelled {
      await _files.removeFiles(file.id);
      return true;
    } on AttachmentNotPrepared catch (e) {
      _logger.warning('A file could not be prepared: $e');
      await _files.setFailure(file.id, switch (e) {
        AttachmentNotPrepared(isTooLarge: true) => OutboxAttachment.tooLargeFailure,
        AttachmentNotPrepared(isNotConverted: true) => notConvertedFailure,
        _ => notPreparedFailure,
      });
      return true;
    } catch (e, s) {
      _logger.warning('Preparing a file failed, attempt: ${file.attempts}', e, s);
      await _afterPassingFailure(file, e, s, 'prepare');
      return false;
    } finally {
      watch.end();
    }
  }

  /// The most bytes the file of [entry], whose copy is [source], may be
  /// made: its part of the size its message may have, counted from the other
  /// files of the message as they stand now. Null where a message has no
  /// size of its own.
  Future<int?> _ceilingOf(OutboxFile entry, File source) async {
    final messageSize = _targets.messageSizeOf(entry.kind, sender: await _files.senderOf(entry));
    if (messageSize == null) return null;

    var settled = 0;
    final waiting = <FileClaim>[];
    for (final other in await _files.getFiles()) {
      if (other.file.id == entry.file.id || !other.sameMessage(entry)) continue;
      final claim = await _claimOf(other.file, null);
      if (claim.weight == 0) {
        settled += claim.floor;
      } else {
        waiting.add(claim);
      }
    }
    return AttachmentsOutboxTargets.ceilingOf(
      messageSize,
      settled: settled,
      own: await _claimOf(entry.file, source),
      waiting: waiting,
    );
  }

  /// What [file] asks of its message: the size it has once made, or what
  /// its copy ([source], looked up when not given) says it can be made.
  Future<FileClaim> _claimOf(OutboxAttachment file, File? source) async {
    final madeSize = file.size;
    if ((file.isPrepared || file.isUploaded) && madeSize != null) return (floor: madeSize, weight: 0);

    final sourcePath = file.sourcePath;
    final copy = source ?? (sourcePath != null ? _files.file(sourcePath) : null);
    final size = copy != null && await copy.exists() ? await copy.length() : 0;
    return AttachmentsOutboxTargets.claimOf(
      file.kind,
      size: size,
      durationMs: file.durationMs,
      contentType: file.contentType,
    );
  }

  /// Sends the prepared file to the core. Answers whether the loop may go
  /// straight on to the next file.
  Future<bool> _upload(OutboxFile entry) async {
    final file = entry.file;
    if (!await _files.setStage(file.id, OutboxAttachmentStage.uploading, 0)) return true;

    final prepared = _files.file(file.preparedPath!);
    // A step is done only while its file is there: without it the row goes
    // back a step.
    if (!await prepared.exists()) {
      await _files.setUnprepared(file.id);
      return true;
    }
    final thumbnailPath = file.thumbnailPath;
    final thumbnail = thumbnailPath != null ? _files.file(thumbnailPath) : null;

    // What is told is what was handed over to the connection, and its last
    // part may still wait there: the step is done when the core answers, not
    // when the count reaches the end.
    final watch = _StepWatch(_files, file.id, OutboxAttachmentStage.uploading, ceiling: uploadProgressCeiling);
    try {
      final attachmentId = await _files.upload(
        file,
        prepared: prepared,
        thumbnail: thumbnail != null && await thumbnail.exists() ? thumbnail : null,
        onProgress: watch.onProgress,
        cancel: watch.cancelled,
      );
      if (!await _files.setUploaded(file.id, attachmentId)) await _files.removeFiles(file.id);
      return true;
    } on AttachmentUploadCancelled {
      await _files.removeFiles(file.id);
      return true;
    } on AttachmentUploadLost {
      // Nothing was refused: the file waits for the next connection.
      await _files.clearStage(file.id);
      return false;
    } on AttachmentUploadRefused catch (e) {
      _logger.warning('The core refused a file: ${e.code}');
      await _files.setFailure(file.id, e.code);
      return true;
    } catch (e, s) {
      _logger.warning('Uploading a file failed, attempt: ${file.attempts}', e, s);
      await _afterPassingFailure(file, e, s, 'upload');
      return false;
    } finally {
      watch.end();
    }
  }

  /// A step failed for a reason that may pass: it is counted, and past the
  /// limit of [OutboxAttempts] the file has failed for good.
  Future<void> _afterPassingFailure(OutboxAttachment file, Object error, StackTrace stack, String step) async {
    final attempts = file.attempts + 1;
    if (attempts < _attempts.limit) {
      await _files.setAttempts(file.id, attempts);
      return;
    }
    await _files.setFailure(file.id, attemptsSpentFailure);
    _report(error, stack, '$step.afterAttemptsExceeded');
  }

  String _relative(String id, File inFolder) => _files.relative(id, inFolder.uri.pathSegments.last);

  void _report(Object error, StackTrace stack, String context) {
    _logger.severe('[$context] An error occurred: $error', error, stack);
    CrashlyticsUtils.recordError(error, stack: stack, reason: 'AttachmentsOutboxWorker: $context');
  }
}

/// Watches one step that runs on one file: writes how far it is to the
/// file's row, seldom, and learns that the file is not wanted any more - its
/// message was thrown away - so the step can be called off.
class _StepWatch {
  _StepWatch(this._files, this._id, this._stage, {this.ceiling = 1}) {
    // Read, not written: a write would wake everyone who watches the outbox.
    // The writes of progress tell it too, but they end once the last byte is
    // handed over, and a step that tells no progress writes nothing at all.
    _wanted = Timer.periodic(AttachmentsOutboxWorker.wantedCheckInterval, (_) async {
      if (!await _files.exists(_id)) _cancel();
    });
  }

  final AttachmentsOutboxRepository _files;
  final String _id;
  final OutboxAttachmentStage _stage;

  /// The most the step is shown as done before it has ended.
  final double ceiling;

  final _cancelled = Completer<void>();
  late final Timer _wanted;
  var _written = 0.0;
  var _writtenAt = DateTime.now();

  /// Completes when the file is not wanted any more.
  Future<void> get cancelled => _cancelled.future;

  void onProgress(double done) {
    final progress = done > ceiling ? ceiling : done;
    final now = DateTime.now();
    if (progress - _written < AttachmentsOutboxWorker.progressStep &&
        now.difference(_writtenAt) < AttachmentsOutboxWorker.progressInterval) {
      return;
    }
    _written = progress;
    _writtenAt = now;
    unawaited(_write(progress));
  }

  // A write that finds no row says the same as the timer does.
  Future<void> _write(double progress) async {
    if (!await _files.setStage(_id, _stage, progress)) _cancel();
  }

  void _cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  void end() => _wanted.cancel();
}
