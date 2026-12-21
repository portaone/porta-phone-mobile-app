import 'attachments/outbox_attachment.dart';

/// A stored message of a conversation, as [OutboxThread] places it.
abstract interface class ThreadMessage {
  /// The idempotency key it was sent with, when the user sent it.
  String? get idKey;
  DateTime get createdAt;
}

/// A message of the user's in the outbox, as [OutboxThread] places it.
abstract interface class ThreadOutboxEntry {
  String get idKey;

  /// The outbox gave up on it: it waits for the user.
  bool get isFailed;

  /// How many of its sends have failed so far.
  int get sendAttempts;

  /// The files it carries, in their order; empty for a text.
  List<OutboxAttachment> get attachments;

  /// The core's code of the refusal of a failed entry, which says why; null
  /// while it is sent and for one the outbox gave up on after its attempts.
  String? get failureCode;

  /// When the user sent it; null for an entry stored before the time was kept.
  DateTime? get createdAt;
}

/// What the files of an entry say to the worker that sends it, read from the
/// entry alone: the worker keeps no state about files.
extension ThreadOutboxEntryFiles on ThreadOutboxEntry {
  /// A file failed for good: the message cannot go as the user made it.
  bool get filesFailed => attachments.anyFailed;

  /// A file could not be made to fit: the files are too large for one message.
  bool get filesTooLarge => attachments.anyTooLarge;

  /// The core took no more uploads from this user for now.
  bool get filesOverPendingUploads => attachments.anyOverPendingUploads;

  /// A stage still runs on one of its files.
  bool get filesInWork => attachments.anyInWork;

  /// Every file is on the core, or it has none: the message can be sent.
  bool get filesReady => attachments.allUploaded;
}

/// A conversation - a chat, SMS or a group - as the user reads it, newest
/// first, for the phone and the watch alike: [sending], the user's messages
/// still on their way, are the newest of all; then [rows], the stored messages
/// and the user's sends the outbox gave up on, each at its time.
///
/// A failed message stays where it was sent: what the others wrote later
/// comes after it. Sent again, it is on its way once more and the newest.
final class OutboxThread<M extends ThreadMessage, O extends ThreadOutboxEntry> {
  const OutboxThread._(this.sending, this.rows);

  /// The thread of the stored [messages] (newest first, as the conversation
  /// keeps them) and the [outbox] messages of the same conversation. A stored
  /// message whose send is still in the outbox is left to the outbox entry.
  factory OutboxThread.of({required List<M> messages, required List<O> outbox}) {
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

    final rows = <OutboxThreadRow<M, O>>[];
    var s = 0;
    var f = 0;
    while (s < stored.length || f < failed.length) {
      // A failed send goes before a stored message of the same time: it was
      // the user's last word then.
      final takeFailed =
          f < failed.length && (s == stored.length || !failed[f].createdAt!.isBefore(stored[s].createdAt));
      rows.add(takeFailed ? OutboxThreadRow._outbox(failed[f++]) : OutboxThreadRow._message(stored[s++]));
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

    return OutboxThread._(sending, rows);
  }

  /// Newest first. Each is pending, or failed with no time to place it by.
  final List<O> sending;

  /// Newest first.
  final List<OutboxThreadRow<M, O>> rows;
}

/// One row of an [OutboxThread] at its time: exactly one of [message] and
/// [outbox] is set.
final class OutboxThreadRow<M extends ThreadMessage, O extends ThreadOutboxEntry> {
  OutboxThreadRow._message(M this.message) : outbox = null, time = message.createdAt;

  OutboxThreadRow._outbox(O this.outbox) : message = null, time = outbox.createdAt!;

  final M? message;

  /// A send of the user's the outbox gave up on.
  final O? outbox;

  final DateTime time;
}
