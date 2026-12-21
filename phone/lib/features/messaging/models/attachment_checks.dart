import 'package:webtrit_phone/models/models.dart';

import 'animated_picture.dart';
import 'attachment_shrinking.dart';

/// Why a picked file is not taken into a message.
enum AttachmentRefusal {
  /// This kind of conversation does not carry files of this kind.
  kindNotAllowed,

  /// The file is larger than one file, or one whole message, may be.
  tooLarge,

  /// The video or the sound lasts longer than it may, or than a message
  /// with a size can carry however small it is made.
  tooLong,

  /// A sound for a message with a size that the device cannot convert: such
  /// a message carries sound in the one form made for it, never as it came.
  formatNotSupported,
}

/// The simple facts checked when a file is picked, before any work is done
/// on it, against what a message of the conversation may carry: a refusal in
/// the middle of sending is then rare. The core checks again.
///
/// Where the core sets the size of a whole message ([AttachmentsInfo.maxMessageSize]:
/// an SMS or a group, whose files go as one MMS) the files of a message are
/// bound together, and pictures, videos and sounds are converted to fit - a
/// sound always, so that what goes is of the one form made for such a
/// message, and one the device cannot convert is refused.
/// How small each can be made at the least is known before any work
/// ([floorOf]); a file that cannot fit a message even alone is refused at
/// the pick, and files that do not fit one message together go in several
/// ([messagesOf]) - which is the sender's to agree to first, an MMS being
/// charged for ([asksBeforeSplitting]). Elsewhere (a chat) only the count
/// binds, and files over it go in further messages without a question.
class AttachmentChecks {
  const AttachmentChecks(this.limits);

  final AttachmentsInfo limits;

  /// Kinds that are always converted before they are sent: the size of what
  /// was picked says nothing of the size of what goes.
  static const _converted = {AttachmentKind.image, AttachmentKind.video};

  /// Whether several messages are made of the picked files only once the
  /// user has agreed to it.
  bool get asksBeforeSplitting => limits.maxMessageSize != null;

  /// Whether a file is converted to fit a message with a size: a picture
  /// that is no animation, and a video or a picked sound whose length the
  /// platform could tell. The rest goes as it is, by its own size - a voice
  /// message among it, which is recorded in the form it is sent in.
  static bool isMadeSmaller(AttachmentKind kind, {int? durationMs, String? contentType}) {
    return switch (kind) {
      AttachmentKind.image => !AnimatedPicture.goesAsItCameWithSize(contentType),
      AttachmentKind.video || AttachmentKind.audio => durationMs != null && durationMs > 0,
      _ => false,
    };
  }

  /// The least bytes a file of [kind] takes of a message with a size: the
  /// last step of what it is made smaller by, or its own [size] when it goes
  /// as it is. A count made before any work; what is made is measured.
  static int floorOf(AttachmentKind kind, {required int size, int? durationMs, String? contentType}) {
    if (!isMadeSmaller(kind, durationMs: durationMs, contentType: contentType)) return size;
    return switch (kind) {
      AttachmentKind.image => size < ImageShrinking.floorBytes ? size : ImageShrinking.floorBytes,
      // Always converted, so their own size is no bound either way.
      AttachmentKind.video => VideoShrinking.leastBytes(durationMs!),
      _ => AudioEncoding.leastBytes(durationMs!),
    };
  }

  /// Why a file of [kind], [size] bytes long, lasting [durationMs] and of
  /// [contentType], is not taken into a message; null when it is.
  /// [convertible] is whether the device can convert it, asked for a sound
  /// where a message has a size.
  AttachmentRefusal? refusalOf(
    AttachmentKind kind, {
    required int size,
    int? durationMs,
    String? contentType,
    bool convertible = true,
  }) {
    if (!limits.allows(kind)) return AttachmentRefusal.kindNotAllowed;

    // A file that goes only converted and cannot be, or whose length is not
    // known to count its size from, does not go.
    if (goesOnlyConverted(kind)) {
      if (!convertible || !isMadeSmaller(kind, durationMs: durationMs)) return AttachmentRefusal.formatNotSupported;
    }

    final maxFileSize = limits.maxFileSize;
    if (maxFileSize != null && !_converted.contains(kind) && size > maxFileSize) return AttachmentRefusal.tooLarge;

    // A file that does not fit a message even alone and at its smallest.
    final maxMessageSize = limits.maxMessageSize;
    if (maxMessageSize != null) {
      final floor = floorOf(kind, size: size, durationMs: durationMs, contentType: contentType);
      if (floor > maxMessageSize) {
        final lasts = kind != AttachmentKind.image;
        return lasts && isMadeSmaller(kind, durationMs: durationMs, contentType: contentType)
            ? AttachmentRefusal.tooLong
            : AttachmentRefusal.tooLarge;
      }
    }

    final maxDurationMs = switch (kind) {
      AttachmentKind.video => limits.maxVideoDurationMs,
      AttachmentKind.audio || AttachmentKind.voice => limits.maxAudioDurationMs,
      _ => null,
    };
    if (maxDurationMs != null && durationMs != null && durationMs > maxDurationMs) return AttachmentRefusal.tooLong;

    return null;
  }

  /// Whether a file of [kind] goes in a message by these limits only
  /// converted, as [isConvertedOnly] says.
  bool goesOnlyConverted(AttachmentKind kind) => isConvertedOnly(kind, sized: limits.maxMessageSize != null);

  /// Whether a file of [kind] goes only converted, never as it came, in a
  /// message that has a size ([sized]): a sound, since such a message
  /// carries sound in one form only. One the device cannot convert does not
  /// go at all.
  static bool isConvertedOnly(AttachmentKind kind, {required bool sized}) => sized && kind == AttachmentKind.audio;

  /// [files] as the messages they go in, in the order picked: a message
  /// carries at most [AttachmentsInfo.maxCount] files, and where it has a
  /// size, no more files than fit it at their smallest. A message is filled
  /// before the next is begun, so the order stays and the messages are few.
  List<List<ComposeAttachment>> messagesOf(List<ComposeAttachment> files) {
    final maxCount = limits.maxCount;
    final maxSize = limits.maxMessageSize;

    final messages = <List<ComposeAttachment>>[];
    var taken = 0;
    for (final file in files) {
      final floor = maxSize == null
          ? 0
          : floorOf(file.kind, size: file.size, durationMs: file.durationMs, contentType: file.contentType);
      final full =
          messages.isEmpty ||
          (maxCount != null && maxCount > 0 && messages.last.length >= maxCount) ||
          (maxSize != null && taken + floor > maxSize);
      if (full) {
        messages.add([]);
        taken = 0;
      }
      messages.last.add(file);
      taken += floor;
    }
    return messages.isEmpty ? [files] : messages;
  }

  /// [files] as the messages they go in by [limits], as [messagesOf] splits
  /// them; all in one message where there are no limits to split them by.
  static List<List<ComposeAttachment>> messagesFor(AttachmentsInfo? limits, List<ComposeAttachment> files) {
    return limits != null ? AttachmentChecks(limits).messagesOf(files) : [files];
  }
}
