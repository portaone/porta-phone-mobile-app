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
  test('peaksOf: each value is the loudest of its stretch, relative to the loudest of all', () {
    final cases = <(String, Waveform, int, List<double>)>[
      ('stretches of two pixels', wave([10, 20, 40, 0, 5, 30]), 3, [0.5, 1.0, 0.75]),
      ('a recording shorter than the bars gives one value per pixel', wave([1, 2]), 100, [0.5, 1.0]),
      ('silence is all zeros, nothing is divided by zero', wave([0, 0, 0]), 3, [0, 0, 0]),
      (
        'a negative swing counts as loud as a positive one',
        Waveform(version: 2, flags: 0, sampleRate: 8000, samplesPerPixel: 200, length: 2, data: [-80, 10, -5, 40]),
        2,
        [1.0, 0.5],
      ),
    ];
    for (final (reason, waveform, bars, expected) in cases) {
      expect(peaksOf(waveform, bars: bars), expected, reason: reason);
    }
  });

  group('kept peaks', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('peaks'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('come back as they were written, to two places, in a folder made for them', () async {
      final file = peaksFileOf(File('${dir.path}/r1/vm_1.mp3'));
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
