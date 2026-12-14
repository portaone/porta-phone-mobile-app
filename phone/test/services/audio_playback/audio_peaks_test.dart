import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_waveform/just_waveform.dart';

import 'package:webtrit_phone/services/audio_playback/audio_peaks.dart';

Waveform wave(List<int> loudness) => Waveform(
  version: 2,
  flags: 0,
  sampleRate: 8000,
  samplesPerPixel: 200,
  length: loudness.length,
  data: [
    for (final v in loudness) ...[-v, v],
  ],
);

void main() {
  group('peaksOf', () {
    test('each value is the loudest of its stretch, relative to the loudest of all', () {
      final peaks = peaksOf(wave([10, 20, 40, 0, 5, 30]), bars: 3);

      expect(peaks, [0.5, 1.0, 0.75]);
    });

    test('a recording shorter than the bars gives one value per pixel', () {
      expect(peaksOf(wave([1, 2]), bars: 100), [0.5, 1.0]);
    });

    test('silence is all zeros, nothing is divided by zero', () {
      expect(peaksOf(wave([0, 0, 0]), bars: 3), [0, 0, 0]);
    });

    test('a negative swing counts as loud as a positive one', () {
      final w = Waveform(
        version: 2,
        flags: 0,
        sampleRate: 8000,
        samplesPerPixel: 200,
        length: 2,
        data: [-80, 10, -5, 40],
      );

      expect(peaksOf(w, bars: 2), [1.0, 0.5]);
    });
  });

  group('kept peaks', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('peaks'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('come back as they were written, to two places', () async {
      final file = peaksFileOf(File('${dir.path}/vm_1.mp3'));
      await writePeaks(file, [0, 0.333, 1]);

      expect(file.path, endsWith('vm_1.mp3.peaks'));
      expect(await readPeaks(file), [0, 0.33, 1]);
    });

    test('a missing or half-written file reads as none', () async {
      expect(await readPeaks(File('${dir.path}/none.peaks')), isNull);
      final broken = File('${dir.path}/broken.peaks')..writeAsStringSync('[0.1, ');
      expect(await readPeaks(broken), isNull);
    });
  });
}
