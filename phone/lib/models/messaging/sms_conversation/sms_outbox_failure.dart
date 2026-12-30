import 'package:equatable/equatable.dart';

import 'sms_outbox_message_delete_entry.dart';
import 'sms_outbox_message_entry.dart';

/// An SMS send the outbox gave up on, which a bubble shows as not sent and
/// offers to send again or throw away, as [ChatOutboxFailure] does for chats.
sealed class SmsOutboxFailure extends Equatable {
  const SmsOutboxFailure();

  /// The failed entry among those a bubble carries, if any. A delete comes
  /// first: once the user asked for the message to go, the delete is what
  /// they wait for. A new message has none.
  static SmsOutboxFailure? of({SmsOutboxMessageEntry? message, SmsOutboxMessageDeleteEntry? delete}) {
    if (delete != null && delete.isFailed) return SmsOutboxDeleteFailure(delete);
    if (message != null && message.isFailed) return SmsOutboxMessageFailure(message);
    return null;
  }
}

final class SmsOutboxMessageFailure extends SmsOutboxFailure {
  const SmsOutboxMessageFailure(this.entry);

  final SmsOutboxMessageEntry entry;

  @override
  List<Object?> get props => [entry];
}

final class SmsOutboxDeleteFailure extends SmsOutboxFailure {
  const SmsOutboxDeleteFailure(this.entry);

  final SmsOutboxMessageDeleteEntry entry;

  @override
  List<Object?> get props => [entry];
}
