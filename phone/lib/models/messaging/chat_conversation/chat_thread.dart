import 'chat_message.dart';
import 'chat_outbox_message_entry.dart';

/// A chat as the user reads it, newest first, for the phone and the watch
/// alike: [sending], the user's messages still on their way, are the newest
/// of all; then [rows], the messages the server has and the user's sends the
/// outbox gave up on, each at its time.
///
/// A failed message stays where it was sent, as a messenger keeps it: what
/// the other side wrote later comes after it. Sent again, it is on its way
/// once more and the newest.
final class ChatThread {
  const ChatThread._(this.sending, this.rows);

  /// The thread of the stored [messages] (newest first, as the conversation
  /// keeps them) and the [outbox] messages of the same chat, in any order. A
  /// stored message whose send is still in the outbox is left to the outbox
  /// entry.
  factory ChatThread.of({required List<ChatMessage> messages, required List<ChatOutboxMessageEntry> outbox}) {
    final failed = [
      for (final entry in outbox)
        if (entry.isFailed && entry.createdAt != null) entry,
    ]..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    final failedKeys = {for (final entry in failed) entry.idKey};
    final outboxKeys = {for (final entry in outbox) entry.idKey};
    final stored = [
      for (final message in messages)
        if (!outboxKeys.contains(message.idKey)) message,
    ];

    final rows = <ChatThreadRow>[];
    var s = 0;
    var f = 0;
    while (s < stored.length || f < failed.length) {
      // A failed send goes before a stored message of the same time: it was
      // the user's last word then.
      final takeFailed =
          f < failed.length && (s == stored.length || !failed[f].createdAt!.isBefore(stored[s].createdAt));
      rows.add(takeFailed ? ChatThreadRow._outbox(failed[f++]) : ChatThreadRow._message(stored[s++]));
    }

    // Newest first by the time sent: the outbox is read in no set order, and a
    // send retried keeps its place in the table while its time moves on. An
    // entry with no time, stored before it was kept, goes after those with one.
    final sending = [
      for (final entry in outbox)
        if (!failedKeys.contains(entry.idKey)) entry,
    ];
    final order = {for (final (i, entry) in sending.indexed) entry.idKey: i};
    sending.sort((a, b) {
      final at = a.createdAt, bt = b.createdAt;
      if (at != null && bt != null && at != bt) return bt.compareTo(at);
      if ((at == null) != (bt == null)) return at == null ? 1 : -1;
      return order[b.idKey]!.compareTo(order[a.idKey]!);
    });

    return ChatThread._(sending, rows);
  }

  /// Newest first. Each is pending, or failed with no time to place it by.
  final List<ChatOutboxMessageEntry> sending;

  /// Newest first.
  final List<ChatThreadRow> rows;
}

/// One row of a [ChatThread] at its time: exactly one of [message] and
/// [outbox] is set.
final class ChatThreadRow {
  ChatThreadRow._message(ChatMessage this.message) : outbox = null, time = message.createdAt;

  ChatThreadRow._outbox(ChatOutboxMessageEntry this.outbox) : message = null, time = outbox.createdAt!;

  final ChatMessage? message;

  /// A send of the user's the outbox gave up on.
  final ChatOutboxMessageEntry? outbox;

  final DateTime time;

  /// Who wrote it: the sender of a stored message, or [userId] for the
  /// user's own failed send.
  String senderId(String userId) => message?.senderId ?? userId;
}
