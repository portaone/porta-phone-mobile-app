import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import 'package:webtrit_phone/models/models.dart';

// How the files of a message that has a size of its own (an SMS or a group,
// sent as one MMS) are made smaller to fit it: the steps of a picture and of a
// sound, the fitting of a video to a number of bytes, and the least each can be
// made. The app's own policy; the core gives none of it, and its image and
// video encodings are not read for such a message.

/// The steps a picture goes down by to fit a message with a size.
abstract final class ImageShrinking {
  /// The steps a picture goes down by where the files of a message have to
  /// fit a size together (an SMS or a group, sent as one MMS): the first
  /// whose file fits the picture's part of the message is taken ([tries]
  /// adds the qualities between two steps), and under the last a picture is
  /// not sent at all. The core's image encoding is not read for such a
  /// message. The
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

  /// The floor of a picture (`AttachmentChecks.floorOf`): the least it is
  /// counted at when a message is counted before any work is done, about the
  /// most a photo took at the last of [steps] (12 to 38 KB with Android's
  /// encoder; 26 KB in the middle on iOS at its matching quality).
  static const floorBytes = 40000;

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
}

/// How a video is made to fit a message with a size.
abstract final class VideoShrinking {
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
      videoBitrate: video > VideoEncoding.fallback.videoBitrate ? VideoEncoding.fallback.videoBitrate : video,
      audioBitrate: audio,
    );
  }
}

/// A sound is sent as AAC of one channel at about [bitrate], bits a second,
/// and [sampleRate] samples a second: how a sound is made smaller where the
/// files of a message have to fit a size together, and the sound of a video
/// made for such a message.
class AudioEncoding with Equatable {
  const AudioEncoding({required this.bitrate, required this.sampleRate});

  /// The steps a sound goes down by, the first being how a voice message is
  /// recorded (`VoiceRecorder` reads its settings from it); under the last a
  /// sound is not sent at all. The sample rate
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
