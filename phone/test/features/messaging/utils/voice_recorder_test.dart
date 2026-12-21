import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/utils/voice_recorder.dart';

void main() {
  test('a recording may run as long as its file stays within the size of a message', () {
    // Half a megabyte less the margin of the core: a little under two minutes.
    final longest = VoiceRecorder.longestWithin(498750);

    // Under what either platform holds: about 118 seconds on iOS, whose file
    // begins with 32 KB that are no sound, and more on Android.
    expect(longest.inSeconds, inInclusiveRange(105, 117));
    // What is recorded in that time, with what the file adds, is within the size.
    expect(VoiceRecorder.bitRate * 1.08 * longest.inMilliseconds / 8000, lessThan(498750));
    expect(VoiceRecorder.longestWithin(0), Duration.zero);
    expect(VoiceRecorder.longestWithin(32 * 1024), Duration.zero);
  });

  group('the loudness of a moment', () {
    test('is nothing at and under the level of silence, and full at full scale', () {
      expect(VoiceRecorder.levelOf(-160), 0);
      expect(VoiceRecorder.levelOf(-50), 0);
      expect(VoiceRecorder.levelOf(0), 1);
      expect(VoiceRecorder.levelOf(3), 1);
      expect(VoiceRecorder.levelOf(double.nan), 0);
      expect(VoiceRecorder.levelOf(double.negativeInfinity), 0);
    });

    test('grows evenly with the decibels between the two', () {
      expect(VoiceRecorder.levelOf(-25), closeTo(0.5, 0.001));
      expect(VoiceRecorder.levelOf(-10), closeTo(0.8, 0.001));
    });
  });

  group('the waveform of a recording', () {
    test('is always as many values as the core takes', () {
      for (final count in [0, 1, 7, 64, 65, 1000]) {
        expect(VoiceRecorder.waveformOf(List.filled(count, 0.5)), hasLength(64), reason: '$count readings');
      }
    });

    test('of no reading is silence', () {
      expect(VoiceRecorder.waveformOf(const []), everyElement(0));
    });

    test('keeps the loudest moment of each share of a long recording', () {
      // 640 readings, ten a bar; one loud moment in the second bar.
      final levels = List.filled(640, 0.1);
      levels[13] = 1;

      final waveform = VoiceRecorder.waveformOf(levels);

      expect(waveform[0], 26);
      expect(waveform[1], 255);
      expect(waveform[2], 26);
    });

    test('stretches a recording shorter than its bars', () {
      final waveform = VoiceRecorder.waveformOf(const [0, 1]);

      expect(waveform.sublist(0, 32), everyElement(0));
      expect(waveform.sublist(32), everyElement(255));
    });

    test('holds a reading out of range within a byte', () {
      expect(VoiceRecorder.waveformOf(const [7, -3]), everyElement(inInclusiveRange(0, 255)));
    });

    test('is read back as bars, and what is not a waveform as nothing', () {
      final stored = base64Encode(VoiceRecorder.waveformOf(const [0, 1]));

      final bars = VoiceRecorder.barsOf(stored)!;
      expect(bars, hasLength(64));
      expect(bars.first, 0);
      expect(bars.last, 1);

      expect(VoiceRecorder.barsOf(null), isNull);
      expect(VoiceRecorder.barsOf('not base64 !'), isNull);
      expect(VoiceRecorder.barsOf(base64Encode([1, 2, 3])), isNull);
    });
  });
}
