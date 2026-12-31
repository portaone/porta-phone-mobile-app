import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/models/messaging/messaging.dart';

/// The rule for an outbox entry whose send over the socket has just failed:
/// send it again on a later pass of the worker, or stop. One rule for every
/// such outbox - chats, SMS and group MMS, messages, edits, deletes, read
/// cursors and whole-conversation actions - so the count lives here once.
/// Which codes are a refusal is said by [kRefusedCodes], which are the
/// connection's by [kPhxLostCodes].
///
/// The files of unsent messages go by HTTP and have a rule of their own, in
/// their worker.
class MessagesOutboxRetryPolicy {
  const MessagesOutboxRetryPolicy({this.limit = 7});

  /// How many sends an entry gets in all.
  final int limit;

  /// Whether the send that has just failed with [error], after [failedBefore]
  /// earlier failures of the same entry, was its last.
  bool isLast(int failedBefore, Object error) => isRefused(error) || failedBefore + 1 >= limit;

  /// Whether the server answered [error] for good rather than for now.
  bool isRefused(Object error) => error is MessagingSocketException && kRefusedCodes.contains(error.code);

  /// The code of [error] when the server refused for good, else null: what a
  /// failed message keeps to say why.
  String? refusalCode(Object error) => isRefused(error) ? (error as MessagingSocketException).code : null;

  /// Whether [error] says the connection, not the server, ended the send.
  bool isLost(Object error) => error is MessagingSocketException && kPhxLostCodes.contains(error.code);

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
}
