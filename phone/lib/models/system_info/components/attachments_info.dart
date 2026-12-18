import 'dart:math' as math;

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

  /// The steps a picture goes down by where the files of a message have to
  /// fit a size together and the core gives no setting (an SMS or a group,
  /// sent as one MMS): the first whose file fits the picture's part of the
  /// message is taken ([tries] adds the qualities between two steps), and
  /// under the last a picture is not sent at all. The
  /// side and the quality fall together: for one size in bytes a larger
  /// picture at a lower quality and a smaller one at a higher look alike,
  /// until under a quality of 40 the blocks show on skin and sky.
  static const steps = [
    ImageEncoding(maxSide: 2048, quality: 80),
    ImageEncoding(maxSide: 1600, quality: 70),
    ImageEncoding(maxSide: 1280, quality: 60),
    ImageEncoding(maxSide: 1024, quality: 60),
    ImageEncoding(maxSide: 800, quality: 50),
    ImageEncoding(maxSide: 640, quality: 40),
  ];

  /// The least a photo of a phone took at each of [steps], bytes, of ten
  /// photos tried with Android's encoder: a step is not worth trying for a
  /// part of the message smaller than this. The count only spares tries; the
  /// file made is measured. On iOS the quality is converted before it is
  /// handed to the encoder (`AttachmentPreparer.iosQualityFor`), so the
  /// sizes there meet these.
  static const _leastBytesOfSteps = [310000, 127000, 62000, 43000, 20000, 12000];

  /// What is tried, in order, for a picture that has to fit a number of
  /// bytes: every one of [steps], and between two of them the upper one's
  /// side with the quality lowered ten at a time down to the lower one's,
  /// before the side is given up. A step is a little over half of the one
  /// before it, so without the tries between a photo a few bytes over a step
  /// would be sent at half the size it could have.
  static final List<ImageEncoding> tries = [
    for (final (index, step) in steps.indexed) ...[
      step,
      if (index + 1 < steps.length)
        for (var quality = step.quality - _qualityStep; quality >= steps[index + 1].quality; quality -= _qualityStep)
          ImageEncoding(maxSide: step.maxSide, quality: quality),
    ],
  ];

  static const _qualityStep = 10;

  /// The least a photo takes at each of [tries], as [_leastBytesOfSteps]
  /// says for a step, and for a try between two steps a size between
  /// theirs, in the proportion of its place between them.
  static final List<num> _leastBytesOfTries = [
    for (final (index, step) in steps.indexed) ...[
      _leastBytesOfSteps[index],
      if (index + 1 < steps.length)
        for (
          var quality = step.quality - _qualityStep, place = 1;
          quality >= steps[index + 1].quality;
          quality -= _qualityStep, place++
        )
          _leastBytesOfSteps[index] *
              math.pow(
                _leastBytesOfSteps[index + 1] / _leastBytesOfSteps[index],
                place / ((step.quality - steps[index + 1].quality) ~/ _qualityStep + 1),
              ),
    ],
  ];

  /// What is kept for a picture when a message is counted before any work is
  /// done: about the most a photo took at the last of [steps] (12 to 38 KB
  /// with Android's encoder; 26 KB in the middle on iOS at its matching
  /// quality).
  static const reserveBytes = 40000;

  /// The index of the first of [tries] worth making for a picture whose
  /// longest side is [longestSide], to have a file of at most [bytes]: so one
  /// or two compressions are usual, and a try that could fit is seldom passed
  /// by. A picture smaller than a try's side is not enlarged, and its file is
  /// the smaller by the square of the sides.
  static int firstTryFor({required int bytes, required int longestSide}) {
    for (final (index, encoding) in tries.indexed) {
      final shrink = longestSide < encoding.maxSide ? longestSide / encoding.maxSide : 1.0;
      if (_leastBytesOfTries[index] * shrink * shrink <= bytes) return index;
    }
    return tries.length - 1;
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

  /// The least a video is made where the files of a message have to fit a
  /// size together: a small frame that still shows who and what, with the
  /// sound of a phone call.
  static const least = VideoEncoding(maxSide: 320, videoBitrate: 80000, audioBitrate: 16000);

  /// What the file takes besides its picture and sound: the tables of its
  /// frames, about as many bytes a second whatever the bitrates.
  static const _containerBitrate = 6000;

  /// An encoder runs a little over the bitrate it is asked for.
  static const _encoderOvershoot = 0.92;

  /// The longest side by the bitrate of the picture, largest first: a frame
  /// larger than its bitrate can fill is all blocks.
  static const _sidesByBitrate = [(1500000, 1280), (900000, 854), (400000, 640), (200000, 480)];

  /// The bytes a video lasting [durationMs] takes at [least].
  static int leastBytes(int durationMs) {
    return (least.videoBitrate + least.audioBitrate + _containerBitrate) * durationMs ~/ 8000;
  }

  /// How a video lasting [durationMs] is made to take at most [bytes]: the
  /// bitrates counted from the size and the length, and the frame chosen by
  /// what the picture's bitrate can fill. Null when it would not fit even at
  /// [least]. The file made is measured all the same: an encoder keeps to no
  /// bitrate exactly.
  static VideoEncoding? fitting({required int bytes, required int durationMs}) {
    if (durationMs <= 0 || bytes < leastBytes(durationMs)) return null;
    final total = bytes * 8000 ~/ durationMs;
    final audio = AudioEncoding.forVideo(total).bitrate;
    final video = ((total - audio - _containerBitrate) * _encoderOvershoot).floor();
    var side = least.maxSide;
    for (final (bitrate, larger) in _sidesByBitrate.reversed) {
      if (video >= bitrate) side = larger;
    }
    return VideoEncoding(
      maxSide: side,
      videoBitrate: video > fallback.videoBitrate ? fallback.videoBitrate : video,
      audioBitrate: audio,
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

/// A sound is sent as AAC of one channel at about [bitrate], bits a second,
/// and [sampleRate] samples a second: how a sound is made smaller where the
/// files of a message have to fit a size together, and the sound of a video
/// made for such a message.
class AudioEncoding with Equatable {
  const AudioEncoding({required this.bitrate, required this.sampleRate});

  /// The steps a sound goes down by, the first being how a voice message is
  /// recorded; under the last a sound is not sent at all. The sample rate
  /// falls with the bitrate: the encoder then spends its bits on the band a
  /// voice takes.
  static const steps = [
    AudioEncoding(bitrate: 32000, sampleRate: 22050),
    AudioEncoding(bitrate: 24000, sampleRate: 16000),
    AudioEncoding(bitrate: 16000, sampleRate: 16000),
  ];

  /// How much larger than its bitrate times its length a file comes out:
  /// 4 to 8 % on Android, where the stream keeps to the bitrate asked and the
  /// file adds about a kilobit a second, and 5 to 8 % on iOS at the lower
  /// steps.
  static const _fileOverSound = 1.09;

  /// The step for the sound of a video that has [totalBitrate] for its
  /// picture and sound together: the sound takes the smaller part.
  static AudioEncoding forVideo(int totalBitrate) {
    if (totalBitrate >= 300000) return steps[0];
    if (totalBitrate >= 150000) return steps[1];
    return steps[2];
  }

  /// The step that has [bitrate]; the nearest one below it, or the last,
  /// for a bitrate that is none of the steps.
  static AudioEncoding ofBitrate(int bitrate) {
    return steps.firstWhere((step) => step.bitrate <= bitrate, orElse: () => steps.last);
  }

  /// The first of [steps] at which a sound lasting [durationMs] takes at
  /// most [bytes]; null when it would not even at the last.
  static AudioEncoding? fitting({required int bytes, required int durationMs}) {
    for (final step in steps) {
      if (step.bytesFor(durationMs) <= bytes) return step;
    }
    return null;
  }

  /// The bytes a sound lasting [durationMs] takes at the last of [steps].
  static int leastBytes(int durationMs) => steps.last.bytesFor(durationMs);

  final int bitrate;
  final int sampleRate;

  /// About the bytes of a file lasting [durationMs] at this step.
  int bytesFor(int durationMs) => (bitrate * _fileOverSound * durationMs / 8000).ceil();

  @override
  List<Object?> get props => [bitrate, sampleRate];

  @override
  bool get stringify => true;
}
