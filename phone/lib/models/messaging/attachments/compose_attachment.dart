import 'dart:io';

import 'attachment_kind.dart';
import 'outbox_attachment.dart';

/// A file picked for the message being written: the app's own copy of it
/// already, in the folder of the row it becomes when the message is sent.
class ComposeAttachment {
  const ComposeAttachment({
    required this.id,
    required this.kind,
    required this.fileName,
    required this.sourcePath,
    required this.file,
    required this.size,
    this.contentType,
    this.width,
    this.height,
    this.durationMs,
    this.waveform,
    this.hasOutboxRow = false,
    this.failed = false,
  });

  /// [file] of a failed message taken back into the bar to be changed, its
  /// copy being [source]: a row of the outbox already, marked when it is the
  /// one its message failed for.
  factory ComposeAttachment.takenBack(OutboxAttachment file, String sourcePath, File source) {
    return ComposeAttachment(
      id: file.id,
      kind: file.kind,
      fileName: file.fileName ?? '',
      sourcePath: sourcePath,
      file: source,
      // Read once, here, as it is when a file is picked: of the file as it is
      // sent when it has been made already, of the app's copy otherwise.
      size: file.size ?? (source.existsSync() ? source.lengthSync() : 0),
      contentType: file.contentType,
      width: file.width,
      height: file.height,
      durationMs: file.durationMs,
      waveform: file.waveform,
      hasOutboxRow: true,
      failed: file.isFailed,
    );
  }

  /// The id of the outbox row it becomes; also the name of its folder.
  final String id;
  final AttachmentKind kind;
  final String fileName;

  /// The app's copy, relative to the folder of outbox files.
  final String sourcePath;

  /// The same copy, to be shown.
  final File file;

  /// The bytes of [file], read when it was picked: what it takes of a message
  /// when it goes as it is.
  final int size;

  /// What the name says the file is; the core checks it against the bytes.
  final String? contentType;

  /// What the platform told of the file when it was picked: the display size
  /// of a picture or a video, and how long a video or a sound lasts.
  final int? width;
  final int? height;
  final int? durationMs;

  /// Of a voice message: 64 values, base64.
  final String? waveform;

  /// It is a row of the outbox already: the file of a message that failed
  /// and was taken back to be changed. Its folder is the row's, and stays
  /// until the changed message is sent without it.
  final bool hasOutboxRow;

  /// It is the file its message failed for.
  final bool failed;

  /// The row it becomes in the outbox, at [position] among the files of its
  /// message, queued at [createdAt]: picked, and nothing done to it yet.
  OutboxAttachment toOutbox(int position, DateTime createdAt) {
    return OutboxAttachment(
      id: id,
      position: position,
      kind: kind,
      fileName: fileName,
      sourcePath: sourcePath,
      contentType: contentType,
      width: width,
      height: height,
      durationMs: durationMs,
      waveform: waveform,
      createdAt: createdAt,
    );
  }
}

/// What a failed message taken back and changed is split into.
extension ChangedMessageFiles on List<List<ComposeAttachment>> {
  /// Those of [removed] - the rows the changed message no longer has - whose
  /// files are in none of these messages: taken off by the user, so their
  /// folders can go. A kept file that fell into a further message is still to
  /// be sent, from the same folder.
  List<OutboxAttachment> takenOff(List<OutboxAttachment> removed) {
    final sent = {
      for (final message in this)
        for (final file in message) file.id,
    };
    return [
      for (final file in removed)
        if (!sent.contains(file.id)) file,
    ];
  }

  /// Whether the files the first of these messages keeps of the failed one
  /// are to be made again: where a message has a size ([sized]) its files
  /// share it, and a file added since changes the part of each.
  bool firstIsMadeAgain({required bool sized}) => sized && first.any((file) => !file.hasOutboxRow);
}

/// The rows the files of one message become in the outbox.
extension ComposeAttachmentsToOutbox on List<ComposeAttachment> {
  /// The rows of these files, picked, in their order, queued at [createdAt].
  List<OutboxAttachment> toOutbox(DateTime createdAt) {
    return [for (final (position, file) in indexed) file.toOutbox(position, createdAt)];
  }

  /// The rows of a failed message the user changed, whose rows were
  /// [rows]: a file it had keeps its row, which goes on from its last
  /// finished stage, at its new position; a file picked since is a new row
  /// queued at [createdAt].
  List<OutboxAttachment> toOutboxKeeping(List<OutboxAttachment> rows, DateTime createdAt) {
    final rowsById = {for (final file in rows) file.id: file};
    return [
      for (final (position, file) in indexed)
        rowsById[file.id]?.copyWithPosition(position) ?? file.toOutbox(position, createdAt),
    ];
  }
}
