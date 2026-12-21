import 'package:equatable/equatable.dart';

import 'package:webtrit_phone/models/messaging/attachments/attachment_kind.dart';
import 'package:webtrit_phone/utils/string_phone_utils.dart';

/// What a message of one kind of conversation may carry, and the limits a
/// client checks before any work and before uploading; the core checks again.
/// One shape for every kind (`core.messaging.<kind>.attachments`).
class AttachmentsInfo with Equatable {
  const AttachmentsInfo({
    this.kinds = const [],
    this.maxCount,
    this.maxFileSize,
    this.maxMessageSize,
    this.tollFreeMaxMessageSize,
    this.maxVideoDurationMs,
    this.maxAudioDurationMs,
    this.imageEncoding,
    this.videoEncoding,
  });

  /// The kinds a message may carry, in the core's words; an operator may
  /// narrow them.
  final List<String> kinds;

  /// The most attachments of one message; null when the core does not say.
  final int? maxCount;

  /// One file, bytes; null for no such limit.
  final int? maxFileSize;

  /// All files of a message together, bytes; null for no such limit. Where
  /// [tollFreeMaxMessageSize] is set this is the size of a message sent from
  /// an ordinary number: a reader takes the limits of its sender with
  /// [forSender] and looks at nothing else.
  final int? maxMessageSize;

  /// The size of a message sent from a toll-free number, where the core sets
  /// another for it (a provider takes less from such a number); null when
  /// [maxMessageSize] holds for every sender.
  final int? tollFreeMaxMessageSize;

  final int? maxVideoDurationMs;
  final int? maxAudioDurationMs;

  /// How a picture is compressed before it is sent; null where the core gives
  /// no setting, and the sender then uses its own.
  final ImageEncoding? imageEncoding;

  /// How a video is compressed before it is sent; null as [imageEncoding].
  final VideoEncoding? videoEncoding;

  bool allows(AttachmentKind kind) => kinds.contains(kind.name);

  /// These limits for a message sent from [number], one of the user's own:
  /// the one place that tells a toll-free sender, so that every reader of
  /// [maxMessageSize] - the checks at the pick, the question at Send, the
  /// parts of the files, the length of a voice recording - takes the same.
  /// A sender not known, or not toll-free, has the limits as they are.
  AttachmentsInfo forSender(String? number) {
    final tollFreeSize = tollFreeMaxMessageSize;
    if (tollFreeSize == null) return this;
    return AttachmentsInfo(
      kinds: kinds,
      maxCount: maxCount,
      maxFileSize: maxFileSize,
      maxMessageSize: number != null && number.isTollFreePhone ? tollFreeSize : maxMessageSize,
      maxVideoDurationMs: maxVideoDurationMs,
      maxAudioDurationMs: maxAudioDurationMs,
      imageEncoding: imageEncoding,
      videoEncoding: videoEncoding,
    );
  }

  @override
  List<Object?> get props => [
    kinds,
    maxCount,
    maxFileSize,
    maxMessageSize,
    tollFreeMaxMessageSize,
    maxVideoDurationMs,
    maxAudioDurationMs,
    imageEncoding,
    videoEncoding,
  ];

  @override
  bool get stringify => true;
}

/// A picture is sent as a JPEG whose longest side is at most [maxSide], at
/// [quality].
class ImageEncoding with Equatable {
  const ImageEncoding({required this.maxSide, required this.quality});

  /// What a sender uses when the core gives no setting of its own.
  static const fallback = ImageEncoding(maxSide: 2048, quality: 80);

  // What the core sends is kept within these: a setting gone wrong must not
  // make the app send a stamp or a file ten times the size.
  static const _minSide = 320;
  static const _maxSide = 8192;
  static const _minQuality = 30;
  static const _maxQuality = 100;

  /// The core's setting, each value kept within sane bounds and replaced by
  /// the app's own where the core sent none.
  factory ImageEncoding.bounded({int? maxSide, int? quality}) {
    return ImageEncoding(
      maxSide: (maxSide ?? fallback.maxSide).clamp(_minSide, _maxSide),
      quality: (quality ?? fallback.quality).clamp(_minQuality, _maxQuality),
    );
  }

  final int maxSide;
  final int quality;

  @override
  List<Object?> get props => [maxSide, quality];

  @override
  bool get stringify => true;
}

/// A video is sent with its longest side at most [maxSide], its picture at
/// about [videoBitrate] and its sound at about [audioBitrate], bits a second.
class VideoEncoding with Equatable {
  const VideoEncoding({required this.maxSide, required this.videoBitrate, required this.audioBitrate});

  /// What a sender uses when the core gives no setting of its own.
  static const fallback = VideoEncoding(maxSide: 1280, videoBitrate: 2000000, audioBitrate: 128000);

  // What the core sends is kept within these, as for a picture.
  static const _minSide = 240;
  static const _maxSide = 3840;
  static const _minVideoBitrate = 150000;
  static const _maxVideoBitrate = 20000000;
  static const _minAudioBitrate = 16000;
  static const _maxAudioBitrate = 320000;

  /// The core's setting, each value kept within sane bounds and replaced by
  /// the app's own where the core sent none.
  factory VideoEncoding.bounded({int? maxSide, int? videoBitrate, int? audioBitrate}) {
    return VideoEncoding(
      maxSide: (maxSide ?? fallback.maxSide).clamp(_minSide, _maxSide),
      videoBitrate: (videoBitrate ?? fallback.videoBitrate).clamp(_minVideoBitrate, _maxVideoBitrate),
      audioBitrate: (audioBitrate ?? fallback.audioBitrate).clamp(_minAudioBitrate, _maxAudioBitrate),
    );
  }

  final int maxSide;
  final int videoBitrate;
  final int audioBitrate;

  @override
  List<Object?> get props => [maxSide, videoBitrate, audioBitrate];

  @override
  bool get stringify => true;
}
