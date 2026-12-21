import 'package:equatable/equatable.dart';

import 'attachment_kind.dart';
import 'message_attachment.dart';

/// The stage the attachments outbox worker runs on a file right now.
enum OutboxAttachmentStage {
  preparing,
  uploading;

  static OutboxAttachmentStage? of(String? name) => name == null ? null : values.asNameMap()[name];
}

/// A file of a message not sent yet, with how far it has come: picked,
/// prepared (compressed, with its thumbnail), uploaded, or failed for good.
///
/// Its state is what its row says and nothing else: no prepared file, it
/// waits to be prepared; no [attachmentId], to be uploaded; a [failure], it
/// has failed. [stage] and [progress] are what is being done to it right now.
class OutboxAttachment extends Equatable {
  const OutboxAttachment({
    required this.id,
    required this.position,
    required this.kind,
    this.fileName,
    this.sourcePath,
    this.preparedPath,
    this.thumbnailPath,
    this.contentType,
    this.size,
    this.width,
    this.height,
    this.durationMs,
    this.preview,
    this.waveform,
    this.thumbnailWidth,
    this.thumbnailHeight,
    this.attachmentId,
    this.failure,
    this.stage,
    this.progress,
    this.attempts = 0,
    this.interruptions = 0,
    required this.createdAt,
  });

  /// The row of [attachment] of a stored message passed on in a message of
  /// its own, at [position] among its files. It is not uploaded again: [id]
  /// is a new row of this message, and the core's id of the file it passes
  /// on, its [attachmentId], is what it is sent by.
  factory OutboxAttachment.forwarded(
    MessageAttachment attachment, {
    required String id,
    required int position,
    required DateTime createdAt,
  }) {
    return OutboxAttachment(
      id: id,
      position: position,
      kind: attachment.kind,
      fileName: attachment.fileName,
      contentType: attachment.contentType,
      size: attachment.size,
      width: attachment.width,
      height: attachment.height,
      durationMs: attachment.durationMs,
      preview: attachment.preview,
      waveform: attachment.waveform,
      thumbnailWidth: attachment.thumbnailWidth,
      thumbnailHeight: attachment.thumbnailHeight,
      attachmentId: attachment.id,
      createdAt: createdAt,
    );
  }

  // The [failure] values the device itself gives a file; the others are the
  // core's codes of a refused upload.

  /// The [failure] of a file that could not be made small enough for the
  /// part of its message it may take: the message is over the size one
  /// message may have.
  static const tooLargeFailure = 'too_large';

  /// The [failure] of a sound the device read when it was picked and then
  /// could not convert for a message that carries sound only converted.
  static const notConvertedFailure = 'not_converted';

  /// The [failure] of a file whose copy on the device is gone.
  static const sourceMissingFailure = 'source_missing';

  /// The [failure] of a file the device could not read or write: preparing
  /// it again gives the same.
  static const notPreparedFailure = 'not_prepared';

  /// The [failure] of a file whose stages failed for passing reasons until
  /// its attempts were spent.
  static const attemptsSpentFailure = 'attempts_spent';

  /// The core's code of an upload refused because the uploads the user has
  /// not sent yet are too large together. Unlike its other codes it is told
  /// to the user apart: nothing is wrong with the file, and it passes later.
  static const pendingUploadsFailure = 'pending_uploads_too_large';

  /// Made when the file is picked; also the name of the file's folder.
  final String id;
  final int position;
  final AttachmentKind kind;
  final String? fileName;

  /// The app's own copy of what was picked. Like every path here it is
  /// relative to the outbox folder (`AppPath.outboxAttachmentsPath`, `outbox/`
  /// under the application support directory), as `<id>/<name>`: the absolute
  /// path of an app's folder changes between launches on iOS.
  final String? sourcePath;

  /// The file to upload, once made; the source itself for what is not converted.
  final String? preparedPath;
  final String? thumbnailPath;

  /// Of the prepared file.
  final String? contentType;
  final int? size;
  final int? width;
  final int? height;
  final int? durationMs;
  final String? preview;
  final String? waveform;
  final int? thumbnailWidth;
  final int? thumbnailHeight;

  /// The core's id once uploaded.
  final String? attachmentId;

  /// Why the file failed for good; null while it has not.
  final String? failure;

  final OutboxAttachmentStage? stage;

  /// The share of the running stage done, 0 to 1.
  final double? progress;

  /// Stages that failed for a passing reason.
  final int attempts;

  /// Conversions of the file that the app ended in - it crashed in a
  /// converter, or was closed or killed meanwhile. Counted apart from
  /// [attempts]: a failure is counted by the code that caught it, and nothing
  /// catches the end of the process, so it is told at the next start from the
  /// stage the row was left in.
  final int interruptions;
  final DateTime createdAt;

  bool get isFailed => failure != null;

  bool get isPrepared => preparedPath != null;

  bool get isUploaded => attachmentId != null;

  /// A stage runs on it right now.
  bool get inWork => stage != null;

  double? get aspectRatio {
    final width = this.width ?? thumbnailWidth;
    final height = this.height ?? thumbnailHeight;
    if (width == null || height == null || width <= 0 || height <= 0) return null;
    return width / height;
  }

  /// The same file at another place among the files of its message.
  OutboxAttachment copyWithPosition(int position) {
    return OutboxAttachment(
      id: id,
      position: position,
      kind: kind,
      fileName: fileName,
      sourcePath: sourcePath,
      preparedPath: preparedPath,
      thumbnailPath: thumbnailPath,
      contentType: contentType,
      size: size,
      width: width,
      height: height,
      durationMs: durationMs,
      preview: preview,
      waveform: waveform,
      thumbnailWidth: thumbnailWidth,
      thumbnailHeight: thumbnailHeight,
      attachmentId: attachmentId,
      failure: failure,
      stage: stage,
      progress: progress,
      attempts: attempts,
      interruptions: interruptions,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    position,
    kind,
    fileName,
    sourcePath,
    preparedPath,
    thumbnailPath,
    contentType,
    size,
    width,
    height,
    durationMs,
    preview,
    waveform,
    thumbnailWidth,
    thumbnailHeight,
    attachmentId,
    failure,
    stage,
    progress,
    attempts,
    interruptions,
    createdAt,
  ];

  @override
  bool get stringify => true;
}

/// What the files of an unsent message, taken together, say to the worker
/// that sends it. A message without files is ready at once.
extension OutboxAttachmentsState on List<OutboxAttachment> {
  /// A file failed for good: the message cannot go as the user made it.
  bool get anyFailed => any((file) => file.isFailed);

  /// A file failed for not fitting its message.
  bool get anyTooLarge => any((file) => file.failure == OutboxAttachment.tooLargeFailure);

  /// The core took no more uploads until the unsent ones are sent or removed.
  bool get anyOverPendingUploads => any((file) => file.failure == OutboxAttachment.pendingUploadsFailure);

  /// A stage still runs on one of the files.
  bool get anyInWork => any((file) => file.inWork);

  /// Every file is on the core: the message can be sent.
  bool get allUploaded => every((file) => file.isUploaded);
}
