import 'dart:async';
import 'dart:io';

import 'package:api/api.dart' as api;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

import 'attachments_repository.dart';

final _logger = Logger('AttachmentsOutboxRepository');

/// The core refused the file for what it is: sending it again is refused the
/// same way. [code] says why.
class AttachmentUploadRefused implements Exception {
  const AttachmentUploadRefused(this.code);

  final String code;

  @override
  String toString() => 'AttachmentUploadRefused($code)';
}

/// The connection went from under the upload. Nothing was refused: the file
/// waits for the next connection, as a message does.
class AttachmentUploadLost implements Exception {
  const AttachmentUploadLost();

  @override
  String toString() => 'AttachmentUploadLost()';
}

/// The core takes no more uploads for now. Nothing is wrong with the file: it
/// is sent again after [retryAfter], the wait the core asked for, when it
/// named one.
class AttachmentUploadBusy implements Exception {
  const AttachmentUploadBusy(this.retryAfter);

  final Duration? retryAfter;

  @override
  String toString() => 'AttachmentUploadBusy($retryAfter)';
}

/// The upload was called off by who started it.
class AttachmentUploadCancelled implements Exception {
  const AttachmentUploadCancelled();

  @override
  String toString() => 'AttachmentUploadCancelled()';
}

/// The attachments of messages not sent yet: their rows, their files on the
/// device and their upload to the core.
///
/// The table is the queue of the worker that sends them. Every write is of
/// one row by its id and answers whether the row was still there - a row goes
/// with its message, and a write that finds none tells the worker to drop
/// what it was doing.
///
/// A file has a folder of its own in the outbox folder
/// (`AppPath.outboxAttachmentsPath`, `outbox/` under the application support
/// directory), named by the id it got when it was picked: the app's own copy
/// of what was picked, and later the file made for upload and its thumbnail.
/// Paths kept in the rows are relative to the outbox folder, as `<id>/<name>`:
/// the absolute path of an app's folder changes between launches on iOS.
class AttachmentsOutboxRepository with AttachmentsDriftMapper {
  AttachmentsOutboxRepository({
    required AppDatabase appDatabase,
    required api.WebtritApiClient apiClient,
    required String token,
    required String filesPath,
    required AttachmentsRepository attachmentsRepository,
  }) : _appDatabase = appDatabase,
       _apiClient = apiClient,
       _token = token,
       _filesPath = filesPath,
       _attachmentsRepository = attachmentsRepository;

  final AppDatabase _appDatabase;
  final api.WebtritApiClient _apiClient;
  final String _token;

  /// The folder of all files of unsent messages.
  final String _filesPath;

  /// Where a file goes once its message is sent.
  final AttachmentsRepository _attachmentsRepository;

  /// The ids whose folders were made in this run of the app: a file picked or
  /// recorded for a message still being written has a folder and no row yet,
  /// and [sweepFiles] must tell it from a folder nobody owns. An id is reserved
  /// before its folder is made and stays until [removeFiles] removes the
  /// folder, so its message being sent meanwhile changes nothing.
  final _reservedIds = <String>{};

  // The rows

  AttachmentsDao get _dao => _appDatabase.attachmentsDao;

  /// Every file of every unsent message, oldest first.
  Future<List<OutboxFile>> getFiles() async {
    final rows = await _dao.getOutbox();
    return [
      for (final row in rows)
        if (_owner(row) case (final kind, final entryKey))
          OutboxFile(file: outboxAttachmentFromDrift(row), kind: kind, entryKey: entryKey),
    ];
  }

  (ConversationKind, String)? _owner(OutboxAttachmentData row) {
    if (row.chatOutboxIdKey case final key?) return (ConversationKind.chat, key);
    if (row.smsOutboxIdKey case final key?) return (ConversationKind.sms, key);
    if (row.groupMmsOutboxIdKey case final key?) return (ConversationKind.groupMms, key);
    return null;
  }

  /// The user's number the message of [queued] is sent from, which its limits
  /// may depend on: an SMS and a group message keep it on their outbox
  /// entry. Null for a chat message, and for an entry that is gone.
  Future<String?> senderOf(OutboxFile queued) async {
    switch (queued.kind) {
      case ConversationKind.chat:
        return null;
      case ConversationKind.sms:
        return (await _appDatabase.smsDao.getOutboxMessage(queued.entryKey))?.fromPhoneNumber;
      case ConversationKind.groupMms:
        return (await _appDatabase.groupMmsDao.getOutboxMessage(queued.entryKey))?.fromPhoneNumber;
    }
  }

  /// Whether the file [id] is still there: its message may have been thrown
  /// away while a stage runs on it.
  Future<bool> exists(String id) async => await _dao.getOutboxRow(id) != null;

  /// A stage begins on the file [id], or goes on: what the screen shows.
  Future<bool> setStage(String id, OutboxAttachmentStage stage, double? progress) {
    return _write(id, OutboxAttachmentDataCompanion(stage: Value(stage.name), progress: Value(progress)));
  }

  /// The prepare stage of the file [id] is done.
  Future<bool> setPrepared(String id, PreparedOutboxFile prepared) {
    return _write(
      id,
      // The stage is over, and what it failed on before no longer counts.
      preparedOutboxFileToDrift(prepared).copyWith(
        stage: const Value(null),
        progress: const Value(null),
        attempts: const Value(0),
        interruptions: const Value(0),
      ),
    );
  }

  /// The prepared file of [id] is not there any more: it is made again.
  Future<bool> setUnprepared(String id) {
    return _write(
      id,
      const OutboxAttachmentDataCompanion(
        preparedPath: Value(null),
        thumbnailPath: Value(null),
        stage: Value(null),
        progress: Value(null),
      ),
    );
  }

  /// The file [id] is on the core as [attachmentId].
  Future<bool> setUploaded(String id, String attachmentId) {
    return _write(
      id,
      OutboxAttachmentDataCompanion(
        attachmentId: Value(attachmentId),
        stage: const Value(null),
        progress: const Value(null),
        attempts: const Value(0),
      ),
    );
  }

  /// A stage of the file [id] failed for a passing reason, [attempts] times by now.
  Future<bool> setAttempts(String id, int attempts) {
    return _write(
      id,
      OutboxAttachmentDataCompanion(attempts: Value(attempts), stage: const Value(null), progress: const Value(null)),
    );
  }

  /// A stage of the file [id] ended without a result and without a fault of
  /// the file: the connection went.
  Future<bool> clearStage(String id) {
    return _write(id, const OutboxAttachmentDataCompanion(stage: Value(null), progress: Value(null)));
  }

  /// The file [id] failed for good, for [failure].
  Future<bool> setFailure(String id, String failure) {
    return _write(
      id,
      OutboxAttachmentDataCompanion(failure: Value(failure), stage: const Value(null), progress: const Value(null)),
    );
  }

  /// No stage runs on any file: said at start. A file left in its conversion
  /// is counted as one the app ended in (`OutboxAttachment.interruptions`):
  /// only a conversion runs code that can end the whole process, and an
  /// upload the app was closed in is nothing to count.
  Future<void> clearStages() {
    return _dao.clearOutboxStages(interruptedStage: OutboxAttachmentStage.preparing.name);
  }

  Future<bool> _write(String id, OutboxAttachmentDataCompanion changes) async {
    return await _dao.updateOutboxRow(id, changes) > 0;
  }

  // The files on the device

  /// The file a stored relative [path] names.
  File file(String path) => File(p.join(_filesPath, path));

  /// The name of a voice message's copy in its folder: it is recorded
  /// straight into it, where a picked file's copy is `source` with the
  /// extension it came with ([adoptPicked]).
  static const voiceSourceName = 'source.m4a';

  /// The relative path of [name] in the folder of the file [id].
  String relative(String id, String name) => p.join(id, name);

  /// Copies a picked file into the folder of [id] as the app's own, and
  /// answers its relative path. What a picker hands over is a temporary copy
  /// or a file of another app: neither is there to stay.
  Future<String> adoptPicked(String id, String name, Stream<List<int>> content) async {
    _reservedIds.add(id);
    final extension = p.extension(name).toLowerCase();
    final path = relative(id, 'source$extension');
    final target = file(path);
    await target.parent.create(recursive: true);
    final sink = target.openWrite();
    try {
      await sink.addStream(content);
    } finally {
      await sink.close();
    }
    return path;
  }

  /// The file a voice message is recorded into, in the folder of the file
  /// [id] it becomes, which is reserved for it as [adoptPicked] reserves one.
  File voiceTarget(String id) {
    _reservedIds.add(id);
    return file(relative(id, voiceSourceName));
  }

  /// Removes the folder of the file [id] with everything in it.
  Future<void> removeFiles(String id) async {
    _reservedIds.remove(id);
    final folder = Directory(p.join(_filesPath, id));
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } on FileSystemException catch (e) {
      _logger.warning('The folder of an outbox file was not removed', e);
    }
  }

  /// Removes the folders nobody owns: those no row of the outbox names and
  /// that were not reserved in this run for a message still being written
  /// ([_reservedIds]). Such a folder is what a run of the app that ended while a
  /// message with files was being written left behind. Safe at any time, so
  /// it is one of the passes of `AttachmentsCleanupWorker`. Answers how many
  /// went.
  Future<int> sweepFiles() async {
    final folder = Directory(_filesPath);
    if (!await folder.exists()) return 0;
    // The rows first, the folders after: a folder made meanwhile is reserved,
    // which is asked of the set as it stands when its turn comes.
    final rows = {for (final row in await _dao.getOutbox()) row.id};
    var removed = 0;
    await for (final entry in folder.list()) {
      final id = p.basename(entry.path);
      if (entry is! Directory || rows.contains(id) || _reservedIds.contains(id)) continue;
      await removeFiles(id);
      removed++;
    }
    return removed;
  }

  /// Removes every outbox file: the user signed out.
  Future<void> wipeFiles() async {
    final folder = Directory(_filesPath);
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  /// The sent [files] become the sender's own copies of the attachments: they
  /// go to the files of stored attachments under the ids the core gave them,
  /// so the sender downloads nothing of what it has just sent, and their
  /// folders are removed.
  Future<void> handOverSent(List<OutboxAttachment> files) async {
    for (final sent in files) {
      final attachmentId = sent.attachmentId;
      final prepared = sent.preparedPath;
      final thumbnail = sent.thumbnailPath;
      if (attachmentId != null) {
        await _attachmentsRepository.adopt(
          attachmentId,
          file: prepared != null ? file(prepared) : null,
          thumbnail: thumbnail != null ? file(thumbnail) : null,
        );
      }
      await removeFiles(sent.id);
    }
  }

  /// Removes the folders of [files]: their message was thrown away.
  Future<void> discardFiles(List<OutboxAttachment> files) async {
    for (final discarded in files) {
      await removeFiles(discarded.id);
    }
  }

  /// [files], the rows of a failed message, as the files of the bar it is
  /// taken back into to be changed; a row with no copy of its own (the file
  /// of a forwarded message) has nothing to show there and is left out.
  List<ComposeAttachment> composeFilesOf(List<OutboxAttachment> files) {
    return [
      for (final file in files)
        if (file.sourcePath case final sourcePath?)
          ComposeAttachment.takenBack(file, sourcePath, this.file(sourcePath)),
    ];
  }

  /// Removes the folders of those of [files] that are no message's: picked
  /// and not sent. A file of a failed message taken back is its row's until
  /// the changed message is sent without it.
  Future<void> discardPicked(Iterable<ComposeAttachment> files) async {
    for (final picked in files) {
      if (!picked.hasOutboxRow) await removeFiles(picked.id);
    }
  }

  // The core

  /// Sends a prepared file to the core and answers the core's id of it.
  /// Throws [AttachmentUploadRefused], [AttachmentUploadBusy],
  /// [AttachmentUploadLost] or [AttachmentUploadCancelled]; any other error is
  /// a passing one: a server fault, an upload that stood still and was ended.
  Future<String> upload(
    OutboxAttachment file, {
    required File prepared,
    File? thumbnail,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  }) async {
    final length = await prepared.length();
    final thumbnailWidth = file.thumbnailWidth;
    final thumbnailHeight = file.thumbnailHeight;
    try {
      final attachment = await _apiClient.uploadAttachment(
        _token,
        openFile: prepared.openRead,
        fileLength: length,
        fileName: file.fileName ?? prepared.uri.pathSegments.last,
        contentType: file.contentType,
        kind: file.kind.name,
        thumbnail: thumbnail != null && thumbnailWidth != null && thumbnailHeight != null
            ? api.AttachmentUploadThumbnail(
                bytes: await thumbnail.readAsBytes(),
                width: thumbnailWidth,
                height: thumbnailHeight,
              )
            : null,
        metadata: {
          'width': ?file.width,
          'height': ?file.height,
          'duration_ms': ?file.durationMs,
          'preview': ?file.preview,
          'waveform': ?file.waveform,
        },
        onProgress: onProgress == null ? null : (sent, total) => onProgress(total > 0 ? sent / total : 0),
        cancel: cancel,
      );
      return attachment.id;
    } on api.AttachmentUploadCancelledException {
      throw const AttachmentUploadCancelled();
    } on api.AttachmentTooLargeException {
      throw const AttachmentUploadRefused(kAttachmentTooLargeCode);
    } on api.AttachmentRejectedException catch (e) {
      throw AttachmentUploadRefused(e.errorCode ?? kInvalidMetadataCode);
    } on api.AttachmentsNotSupportedException {
      throw const AttachmentUploadRefused(kAttachmentsNotSupportedCode);
    } on api.AttachmentUploadsBusyException catch (e) {
      throw AttachmentUploadBusy(e.retryAfter);
    } catch (e) {
      if (isConnectionFailure(e)) throw const AttachmentUploadLost();
      rethrow;
    }
  }
}
