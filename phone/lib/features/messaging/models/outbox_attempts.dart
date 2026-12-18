import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';

/// Why a message was given up on when one of its files failed for good: the
/// device's own word, kept where the core's refusal code of a message is.
const kAttachmentFailedCode = 'attachment_failed';

/// The files of a message are over the size one message may have. The
/// core's refusal of such a message, and the device's own word for one it
/// finds so before it uploads anything: an Edit puts either right.
const kFilesTooLargeCode = 'mms_media_too_large';

/// The core no longer has an upload a message names: it was removed for not
/// being sent in time. Not a refusal of the message - the file goes again.
/// A message that only passes on the files of another has none to send
/// again, and is kept as failed under this code.
const kAttachmentNotFoundCode = 'attachment_not_found';

/// The rule for an outbox entry whose send has just failed: send it again on a
/// later pass of the worker, or stop. One rule for every outbox - chats, SMS
/// and group MMS, messages, edits, deletes, read cursors and whole-conversation
/// actions - so the count and the codes live here once.
class OutboxAttempts {
  const OutboxAttempts({this.limit = 7});

  /// Answers no number of retries changes: the conversation or the message is
  /// gone, the user may not do this, or the core refuses the message for what
  /// it is. Sending again would only hold the entry back from the user for the
  /// rest of its attempts. A failed message keeps the code, to say why.
  static const refusedCodes = {
    'forbidden',
    'message_not_found',
    'chat_not_found',
    'sms_conversation_not_found',
    'sms_message_not_found',
    'group_mms_conversation_not_found',
    'group_mms_message_not_found',
    'group_mms_not_supported',
    'group_mms_toll_free',
    'group_mms_too_small',
    'group_mms_too_large',
    'sms_toll_free',
    'invalid_phone_number',
    'empty_content',
    'idempotency_key_reused',
    'attachments_not_supported',
    'too_many_attachments',
    'attachment_kind_not_allowed',
    'attachment_too_large',
    'mms_not_supported',
    kFilesTooLargeCode,
  };

  /// Refusals a retry by the user would only repeat: the same text, under the
  /// same idempotency key, is refused the same way. A failed message refused
  /// so offers no Retry, only Delete. The others can pass later - groups
  /// switched on, the user given the number back.
  static const unretryableCodes = {'idempotency_key_reused', 'empty_content', kAttachmentNotFoundCode};

  /// A send the connection took from under it: the socket or the channel
  /// closed while it was out. Nothing was refused, and the entry waits for the
  /// next connection as it waits while offline, so it spends no attempt.
  ///
  /// A send with no answer in time is not among them, although a dead network
  /// ends that way too: a server that never answers one entry - Core's crash on
  /// a resend of the first message to a new participant - looks the same, and
  /// an uncounted entry would be sent on every pass for good.
  static const lostCodes = {kPhxSocketClosedCode, kPhxChannelClosedCode};

  /// How many sends an entry gets in all.
  final int limit;

  /// Whether the send that has just failed with [error], after [failedBefore]
  /// earlier failures of the same entry, was its last.
  bool isLast(int failedBefore, Object error) => isRefused(error) || failedBefore + 1 >= limit;

  /// Whether the server answered [error] for good rather than for now.
  bool isRefused(Object error) => error is MessagingSocketException && refusedCodes.contains(error.code);

  /// The code of [error] when the server refused for good, else null: what a
  /// failed message keeps to say why.
  String? refusalCode(Object error) => isRefused(error) ? (error as MessagingSocketException).code : null;

  /// Whether [error] says the connection, not the server, ended the send.
  bool isLost(Object error) => error is MessagingSocketException && lostCodes.contains(error.code);

  /// Applies the rule to an entry whose send has just failed with [error],
  /// after [failedBefore] earlier failures. A send the connection took away
  /// changes nothing. Otherwise [retryLater] counts the failure and leaves the
  /// entry for the next pass, or [giveUp] ends its sending; [reportGiveUp]
  /// then reports a give-up after the attempts, not a refusal, which is the
  /// core's answer rather than a fault.
  Future<void> afterFailure(
    int failedBefore,
    Object error, {
    required Future<Object?> Function() retryLater,
    required Future<Object?> Function() giveUp,
    required void Function() reportGiveUp,
  }) async {
    if (isLost(error)) return;
    if (!isLast(failedBefore, error)) {
      await retryLater();
      return;
    }
    await giveUp();
    if (!isRefused(error)) reportGiveUp();
  }

  /// Whether the user may send a message that failed with [failureCode] again.
  static bool canRetry(String? failureCode) => !unretryableCodes.contains(failureCode);
}
