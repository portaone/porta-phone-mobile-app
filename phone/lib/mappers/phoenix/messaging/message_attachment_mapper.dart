import 'package:webtrit_phone/models/messaging/attachments/conversation_attachment.dart';
import 'package:webtrit_phone/models/messaging/attachments/message_attachment.dart';

/// Reads the `attachments` of a message as the core sends them over the
/// socket. An entry that cannot be read is left out, not allowed to take the
/// whole message with it.
class MessageAttachmentPhxMapper {
  /// The attachments of the message [map], or null when the core said nothing
  /// of them. A core of the release before attachments sends no `attachments`
  /// at all - during a rolling deploy or after a rollback of the server - and
  /// that silence must not read as "the files are gone": storing the message
  /// would delete the files stored for it, and the sync, past the message,
  /// would never bring them back. A deleted message has none whatever the core
  /// says, so its files leave the device.
  static List<MessageAttachment>? ofMessage(Map<String, dynamic> map) {
    final attachments = map['attachments'];
    if (attachments is List) return _listFrom(attachments);
    return map['deleted_at'] != null ? const [] : null;
  }

  static List<MessageAttachment> _listFrom(List<Object?> attachments) {
    final read = <MessageAttachment>[];
    for (final attachment in attachments) {
      if (attachment is! Map<String, dynamic>) continue;
      final parsed = _fromMap(attachment, read.length);
      if (parsed != null) read.add(parsed);
    }
    return read..sort((a, b) => a.position.compareTo(b.position));
  }

  /// Reads the answer of the history of a conversation's attachments,
  /// `{data: [{message_id, created_at, attachment}]}`, newest first. An entry
  /// that cannot be read is left out, as in a message.
  static List<ConversationAttachment> historyFromMap(Object? response) {
    final data = response is Map<String, dynamic> ? response['data'] : null;
    if (data is! List) throw FormatException('No data in the attachment history', response);
    final read = <ConversationAttachment>[];
    for (final entry in data) {
      if (entry is! Map<String, dynamic>) continue;
      final messageId = entry['message_id'];
      final createdAt = entry['created_at'] is String ? DateTime.tryParse(entry['created_at'] as String) : null;
      final attachment = entry['attachment'] is Map<String, dynamic>
          ? _fromMap(entry['attachment'] as Map<String, dynamic>, 0)
          : null;
      if (messageId is! int || createdAt == null || attachment == null) continue;
      read.add(ConversationAttachment(messageId: messageId, createdAt: createdAt, attachment: attachment));
    }
    return read;
  }

  static MessageAttachment? _fromMap(Map<String, dynamic> map, int index) {
    final id = map['id'];
    final kind = map['kind'];
    final status = map['status'];
    if (id is! String || kind is! String || status is! String) return null;

    final metadata = map['metadata'] is Map<String, dynamic> ? map['metadata'] as Map<String, dynamic> : const {};
    final thumbnail = map['thumbnail'] is Map<String, dynamic> ? map['thumbnail'] as Map<String, dynamic> : null;
    return MessageAttachment(
      id: id,
      position: _int(map['position']) ?? index,
      kindName: kind,
      statusName: status,
      fileName: _string(map['file_name']),
      contentType: _string(map['content_type']),
      size: _int(map['size']),
      width: _int(metadata['width']),
      height: _int(metadata['height']),
      durationMs: _int(metadata['duration_ms']),
      preview: _string(metadata['preview']),
      waveform: _string(metadata['waveform']),
      // A thumbnail is there when the core describes one, whatever it says of it.
      thumbnailContentType: thumbnail == null ? null : _string(thumbnail['content_type']) ?? 'image/jpeg',
      thumbnailWidth: thumbnail == null ? null : _int(thumbnail['width']),
      thumbnailHeight: thumbnail == null ? null : _int(thumbnail['height']),
    );
  }

  static int? _int(Object? value) => value is int ? value : null;

  static String? _string(Object? value) => value is String ? value : null;
}
