import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:record/record.dart';

import 'package:webtrit_phone/features/messaging/utils/voice_recorder.dart';

/// Stands for the plugin: it writes a file as it starts, and says of its
/// state what the test makes it say.
class _FakeAudioRecorder extends Fake implements AudioRecorder {
  final states = StreamController<RecordState>.broadcast();
  String? path;
  int stops = 0;

  @override
  Future<void> start(RecordConfig config, {required String path}) async {
    this.path = path;
    File(path).writeAsBytesSync(const [1, 2, 3]);
  }

  @override
  Stream<Amplitude> onAmplitudeChanged(Duration interval) => const Stream.empty();

  @override
  Stream<RecordState> onStateChanged() => states.stream;

  @override
  Future<String?> stop() async {
    stops++;
    return path;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  group('a recording the system halts', () {
    late Directory root;
    late _FakeAudioRecorder plugin;
    late VoiceRecorder recorder;

    setUp(() {
      root = Directory.systemTemp.createTempSync('voice_recorder_test_');
      plugin = _FakeAudioRecorder();
      recorder = VoiceRecorder(createRecorder: () => plugin);
    });

    tearDown(() async {
      await recorder.cancel();
      await plugin.states.close();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    test('tells who listens, stops its time there, and still answers what was recorded', () async {
      await recorder.start(File('${root.path}/f1/source.m4a'));
      var halts = 0;
      final sub = recorder.halted.listen((_) => halts++);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // A cellular call rang: the plugin paused the recording by itself.
      plugin.states.add(RecordState.pause);
      await Future<void>.delayed(Duration.zero);
      final atHalt = recorder.elapsed;
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(halts, 1);
      expect(atHalt, greaterThanOrEqualTo(const Duration(milliseconds: 50)));
      // No time is counted that nothing was recorded in.
      expect(recorder.elapsed, atHalt);

      final recording = await recorder.stop();
      expect(recording!.duration, atHalt);
      expect(recording.file.readAsBytesSync(), [1, 2, 3]);
      await sub.cancel();
    });

    test('is told once, whatever the plugin says after', () async {
      await recorder.start(File('${root.path}/f1/source.m4a'));
      var halts = 0;
      final sub = recorder.halted.listen((_) => halts++);

      plugin.states
        ..add(RecordState.record)
        ..add(RecordState.pause)
        ..add(RecordState.stop);
      await Future<void>.delayed(Duration.zero);

      expect(halts, 1);
      await sub.cancel();
    });

    test('a recording the app ends itself is no halt', () async {
      await recorder.start(File('${root.path}/f1/source.m4a'));
      var halts = 0;
      final halted = recorder.halted;
      final sub = halted.listen((_) => halts++);

      await recorder.stop();
      // What the plugin says of the app's own stop comes to nobody.
      plugin.states.add(RecordState.stop);
      await Future<void>.delayed(Duration.zero);

      expect(halts, 0);
      await sub.cancel();
    });
  });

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
