import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';

/// The rule for an outbox entry whose send has just failed: send it again on a
/// later pass of the worker, or stop.
///
/// The chat outbox worker applies it to every kind of entry it sends -
/// messages, edits, deletes and read cursors - so the count lives here once
/// instead of in each of them.
class ChatOutboxAttempts {
  const ChatOutboxAttempts({this.limit = 7});

  /// Answers no number of retries changes: the message or the chat is gone, or
  /// the user may not do this. Sending again would only hold the entry back
  /// from the user for the rest of its attempts.
  static const refusedCodes = {'forbidden', 'message_not_found', 'chat_not_found'};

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

  /// Whether [error] says the connection, not the server, ended the send.
  bool isLost(Object error) => error is MessagingSocketException && lostCodes.contains(error.code);
}
