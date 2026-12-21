import 'package:webtrit_phone/models/models.dart';

import 'attachment_checks.dart';

/// How one file is to be made before it is sent: by [image] and [video]
/// where its message has no size (a chat); within [ceiling] bytes, by the
/// steps, where it has one (an SMS or a group).
class AttachmentTarget {
  const AttachmentTarget({required this.image, required this.video, this.ceiling});

  final ImageEncoding image;
  final VideoEncoding video;

  /// The most bytes the file made may take; null where a message has no
  /// size of its own (a chat), and [image] and [video] alone say how a file
  /// is compressed. With it they are not used: a picture, a video and a
  /// sound are made as small as it takes to fit, by the steps of
  /// `ImageShrinking.steps`, `VideoShrinking.fitting` and
  /// `AudioEncoding.steps`, and what goes as it is is only measured.
  final int? ceiling;
}

/// What a file of a message with a size asks of the message: the bytes it
/// takes at the least ([floor]) and its [weight] in what the message has
/// over the floors of its files. A file that goes as it is, and one made
/// already, asks its own size and nothing over it (weight 0).
typedef FileClaim = ({int floor, int weight});

/// What the files of unsent messages are made to, by the kind of
/// conversation: one target for a chat, whose files are bound by no size of
/// the message, and the limits of an SMS and of a group, from which the
/// ceiling of each file is counted ([SizedMessageShares.ceilingOf]).
class OutboxAttachmentLimits {
  const OutboxAttachmentLimits({required this.chat, this.chatMaxFileSize, this.sms, this.groupMms});

  /// How the files of a chat are compressed.
  final AttachmentTarget chat;

  /// The largest file the core takes in a chat, in bytes; null where it
  /// named none.
  final int? chatMaxFileSize;

  /// What the core lets an SMS carry; null where an SMS carries no files.
  /// The size of a message is read from it for the number the message is
  /// sent from ([AttachmentsInfo.forSender]).
  final AttachmentsInfo? sms;

  /// The same of a group message.
  final AttachmentsInfo? groupMms;

  /// The bytes the files of a message of [kind] sent from [sender] may take
  /// together; null where a message has no size of its own.
  int? messageSizeOf(ConversationKind kind, {String? sender}) {
    return switch (kind) {
      ConversationKind.chat => null,
      ConversationKind.sms => sms?.forSender(sender).maxMessageSize,
      ConversationKind.groupMms => groupMms?.forSender(sender).maxMessageSize,
    };
  }

  /// The most bytes a file of a message of [kind] may have as it goes to the
  /// core, whatever was done to it; null where the core named none.
  int? maxFileSizeOf(ConversationKind kind) {
    return switch (kind) {
      ConversationKind.chat => chatMaxFileSize,
      ConversationKind.sms => sms?.maxFileSize,
      ConversationKind.groupMms => groupMms?.maxFileSize,
    };
  }

  /// How a file of a message of [kind] is prepared: as [chat] says, and
  /// where the message has a size, within [ceiling] bytes.
  ///
  /// Only whether the kind has a size at all is asked here, so the sender
  /// does not matter. [AttachmentTarget.image] and [AttachmentTarget.video]
  /// are carried because the type needs them; with a ceiling the preparer
  /// goes by the steps and does not read them.
  AttachmentTarget targetOf(ConversationKind kind, {int? ceiling}) {
    if (messageSizeOf(kind) == null) return chat;
    return AttachmentTarget(image: chat.image, video: chat.video, ceiling: ceiling);
  }
}

/// How the size of a message with a size (an SMS or a group, sent as one MMS)
/// is shared between its files.
abstract final class SizedMessageShares {
  /// How much of what a message has over the floors of its files a file of
  /// a kind is given, against the others: a video shows what it is short of
  /// soonest, a sound is past use once its speech is lost, and a picture is
  /// still a picture at a tenth of its size.
  static const _weights = {AttachmentKind.video: 4, AttachmentKind.audio: 2, AttachmentKind.image: 1};

  /// What a file of [kind] not made yet, whose source is [size] bytes, asks
  /// of a message with a size.
  static FileClaim claimOf(AttachmentKind kind, {required int size, int? durationMs, String? contentType}) {
    final shrinks = AttachmentChecks.isMadeSmaller(kind, durationMs: durationMs, contentType: contentType);
    return (
      floor: AttachmentChecks.floorOf(kind, size: size, durationMs: durationMs, contentType: contentType),
      weight: shrinks ? _weights[kind] ?? 0 : 0,
    );
  }

  /// The most bytes the file that asks [own] may be made, in a message of
  /// [messageSize] whose other files take [settled] bytes for sure - made
  /// already, or going as they are - while [waiting] are still to be made.
  ///
  /// Every file is left its floor; what the message has over the floors is
  /// shared by weight among the files still to be made, this one included.
  /// Files are made one at a time, so what one leaves of its part is there
  /// for those made after it. A message that cannot hold even the floors
  /// gives each file its part of what there is, and the file then fails for
  /// its size.
  static int ceilingOf(
    int messageSize, {
    required int settled,
    required FileClaim own,
    Iterable<FileClaim> waiting = const [],
  }) {
    final left = messageSize - settled;
    final floors = waiting.fold(own.floor, (sum, claim) => sum + claim.floor);
    final spare = left - floors;
    if (spare < 0) return floors == 0 ? 0 : (left < 0 ? 0 : left) * own.floor ~/ floors;
    if (own.weight == 0) return own.floor;
    final weights = waiting.fold(own.weight, (sum, claim) => sum + claim.weight);
    return own.floor + spare * own.weight ~/ weights;
  }
}
