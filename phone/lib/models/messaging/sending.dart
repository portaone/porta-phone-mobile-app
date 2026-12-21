import 'package:equatable/equatable.dart';

import 'outbox_thread.dart';

/// Where one of the user's messages stands on its whole way: [pending] in the
/// outbox of the device, [notSent] when the outbox gave up or the core refused
/// it (it never reached the server), then as the core reports it: [waiting]
/// for the provider's answer, [sent] (taken, no receipt from the carrier),
/// [delivered], or [notDelivered] by the provider or the carrier. The core and
/// the stored messages know only the last four.
enum SendingStatus { pending, notSent, waiting, sent, delivered, notDelivered }

/// Why the core says a message was not delivered, one set for every provider.
enum DeliveryFailureReason {
  /// The number cannot get this kind of message: a landline, an invalid or
  /// deactivated number, a phone without MMS.
  cannotReceive,

  /// The recipient asked not to get messages from this number.
  optedOut,

  /// A spam filter or a block list of the provider or the carrier.
  blocked,

  /// The user's number may not send: not registered, verified or enabled.
  senderNotAllowed,
}

/// Why a message did not get where it was going, by where it stopped. A new
/// kind of failure is a new subtype, and every place that words a failure
/// has to say what it means.
sealed class SendingFailure extends Equatable {
  const SendingFailure();
}

/// The message did not leave: the core refused it, or the device gave up on
/// it before the core had it, as when one of its files failed. [code] says
/// which and why - the core's refusal code or the device's own word, kept by
/// the outbox in the one place; what a code means to the user and whether
/// sending again can help is told by the code alone.
final class NotSent extends SendingFailure {
  const NotSent(this.code);

  final String code;

  /// What an outbox entry kept of why it was given up on, if anything.
  static NotSent? of(String? code) => code == null ? null : NotSent(code);

  @override
  List<Object?> get props => [code];
}

/// The server sent the message and the provider or the carrier did not
/// deliver it.
final class DeliveryFailure extends SendingFailure {
  const DeliveryFailure(this.reason);

  final DeliveryFailureReason reason;

  @override
  List<Object?> get props => [reason];
}

/// Where a message still in the outbox stands: on its way, or given up on
/// (it never left), with the code of why when there was one.
/// A stored message says the rest itself.
extension ThreadOutboxEntrySending on ThreadOutboxEntry {
  SendingStatus get sendingStatus => isFailed ? SendingStatus.notSent : SendingStatus.pending;

  NotSent? get sendingFailure => NotSent.of(failureCode);
}
