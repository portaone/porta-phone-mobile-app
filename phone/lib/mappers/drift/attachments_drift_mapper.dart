import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

/// Between the rows of the two tables of files and the app's models of an
/// attachment of a stored message and of a file not sent yet.
mixin AttachmentsDriftMapper {
  MessageAttachment messageAttachmentFromDrift(MessageAttachmentData data) {
    return MessageAttachment(
      id: data.id,
      position: data.position,
      kindName: data.kind,
      statusName: data.status,
      fileName: data.fileName,
      contentType: data.contentType,
      size: data.size,
      width: data.width,
      height: data.height,
      durationMs: data.durationMs,
      preview: data.preview,
      waveform: data.waveform,
      thumbnailContentType: data.thumbnailContentType,
      thumbnailWidth: data.thumbnailWidth,
      thumbnailHeight: data.thumbnailHeight,
    );
  }

  /// [attachment] as the row of the message [messageId] of [kind].
  MessageAttachmentData messageAttachmentToDrift(ConversationKind kind, int messageId, MessageAttachment attachment) {
    return MessageAttachmentData(
      id: attachment.id,
      chatMessageId: kind == ConversationKind.chat ? messageId : null,
      smsMessageId: kind == ConversationKind.sms ? messageId : null,
      groupMmsMessageId: kind == ConversationKind.groupMms ? messageId : null,
      position: attachment.position,
      kind: attachment.kindName,
      status: attachment.statusName,
      fileName: attachment.fileName,
      contentType: attachment.contentType,
      size: attachment.size,
      width: attachment.width,
      height: attachment.height,
      durationMs: attachment.durationMs,
      preview: attachment.preview,
      waveform: attachment.waveform,
      thumbnailContentType: attachment.thumbnailContentType,
      thumbnailWidth: attachment.thumbnailWidth,
      thumbnailHeight: attachment.thumbnailHeight,
    );
  }

  OutboxAttachment outboxAttachmentFromDrift(OutboxAttachmentData data) {
    return OutboxAttachment(
      id: data.id,
      position: data.position,
      kind: AttachmentKind.of(data.kind),
      fileName: data.fileName,
      sourcePath: data.sourcePath,
      preparedPath: data.preparedPath,
      thumbnailPath: data.thumbnailPath,
      contentType: data.contentType,
      size: data.size,
      width: data.width,
      height: data.height,
      durationMs: data.durationMs,
      preview: data.preview,
      waveform: data.waveform,
      thumbnailWidth: data.thumbnailWidth,
      thumbnailHeight: data.thumbnailHeight,
      attachmentId: data.attachmentId,
      failure: data.failure,
      stage: OutboxAttachmentStage.of(data.stage),
      progress: data.progress,
      attempts: data.attempts,
      interruptions: data.interruptions,
      createdAt: data.createdAt,
    );
  }

  /// [file] as the row of the outbox entry [idKey] of [kind].
  OutboxAttachmentData outboxAttachmentToDrift(ConversationKind kind, String idKey, OutboxAttachment file) {
    return OutboxAttachmentData(
      id: file.id,
      chatOutboxIdKey: kind == ConversationKind.chat ? idKey : null,
      smsOutboxIdKey: kind == ConversationKind.sms ? idKey : null,
      groupMmsOutboxIdKey: kind == ConversationKind.groupMms ? idKey : null,
      position: file.position,
      kind: file.kind.name,
      fileName: file.fileName,
      sourcePath: file.sourcePath,
      preparedPath: file.preparedPath,
      thumbnailPath: file.thumbnailPath,
      contentType: file.contentType,
      size: file.size,
      width: file.width,
      height: file.height,
      durationMs: file.durationMs,
      preview: file.preview,
      waveform: file.waveform,
      thumbnailWidth: file.thumbnailWidth,
      thumbnailHeight: file.thumbnailHeight,
      attachmentId: file.attachmentId,
      failure: file.failure,
      stage: file.stage?.name,
      progress: file.progress,
      attempts: file.attempts,
      interruptions: file.interruptions,
      createdAt: file.createdAt,
    );
  }

  /// What the prepare stage made of a file, as the columns of its row that
  /// the stage writes.
  OutboxAttachmentDataCompanion preparedOutboxFileToDrift(PreparedOutboxFile prepared) {
    return OutboxAttachmentDataCompanion(
      preparedPath: Value(prepared.preparedPath),
      thumbnailPath: Value(prepared.thumbnailPath),
      contentType: Value(prepared.contentType),
      size: Value(prepared.size),
      width: Value(prepared.width),
      height: Value(prepared.height),
      // What the pick already knew - a recording's length - stays where
      // preparing learned nothing new.
      durationMs: Value.absentIfNull(prepared.durationMs),
      preview: Value.absentIfNull(prepared.preview),
      fileName: Value.absentIfNull(prepared.fileName),
      thumbnailWidth: Value(prepared.thumbnailWidth),
      thumbnailHeight: Value(prepared.thumbnailHeight),
    );
  }

  /// [rows], the attachments of messages of [kind] as one query read them,
  /// by the id of their message, each message's in the order they came.
  Map<int, List<MessageAttachmentData>> messageAttachmentsByMessage(
    ConversationKind kind,
    Iterable<MessageAttachmentData> rows,
  ) {
    final byMessage = <int, List<MessageAttachmentData>>{};
    for (final row in rows) {
      final messageId = switch (kind) {
        ConversationKind.chat => row.chatMessageId,
        ConversationKind.sms => row.smsMessageId,
        ConversationKind.groupMms => row.groupMmsMessageId,
      };
      if (messageId != null) byMessage.putIfAbsent(messageId, () => []).add(row);
    }
    return byMessage;
  }

  /// [rows], the files of outbox entries of [kind] as one query read them,
  /// by the idempotency key of their entry, each entry's in the order they came.
  Map<String, List<OutboxAttachment>> outboxAttachmentsByEntry(
    ConversationKind kind,
    Iterable<OutboxAttachmentData> rows,
  ) {
    final byEntry = <String, List<OutboxAttachment>>{};
    for (final row in rows) {
      final idKey = switch (kind) {
        ConversationKind.chat => row.chatOutboxIdKey,
        ConversationKind.sms => row.smsOutboxIdKey,
        ConversationKind.groupMms => row.groupMmsOutboxIdKey,
      };
      if (idKey != null) byEntry.putIfAbsent(idKey, () => []).add(outboxAttachmentFromDrift(row));
    }
    return byEntry;
  }
}
