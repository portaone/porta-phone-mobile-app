/// The loudness of a recording along its length, as the waveform of a clip
/// draws it: [peaksBars] values from 0 (silence) to 1 (the loudest moment).
///
/// Mailboxes send no waveform with a message, so the phone reads it from the
/// recording itself once the recording is on the phone - after its first
/// play - and keeps it in a small file in the clip cache, so the row shows it
/// from then on, also after the app restarts.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:just_waveform/just_waveform.dart';

/// How many values a recording's peaks have; the waveform resamples them to
/// the bars that fit its width.
const peaksBars = 100;

/// The peaks of a recording, and how long the part the decoder read lasts.
typedef ReadPeaks = ({List<double> peaks, Duration length});

/// Reads the peaks of [audio] with the platform's decoder (MediaCodec on
/// Android, AVAssetReader on iOS); null when the file cannot be decoded.
Future<ReadPeaks?> extractPeaks(File audio) async {
  final wave = File('${audio.path}.wave');
  try {
    final done = await JustWaveform.extract(
      audioInFile: audio,
      waveOutFile: wave,
      zoom: const WaveformZoom.pixelsPerSecond(40),
    ).firstWhere((progress) => progress.waveform != null);
    final waveform = done.waveform!;
    return (peaks: peaksOf(waveform), length: waveform.duration);
  } finally {
    if (await wave.exists()) await wave.delete();
  }
}

/// Folds [waveform] into [bars] values, each the loudest sample of its stretch
/// relative to the loudest of the whole recording.
List<double> peaksOf(Waveform waveform, {int bars = peaksBars}) {
  final pixels = waveform.length;
  if (pixels == 0) return const [];
  final count = math.min(bars, pixels);
  final loudness = List<int>.generate(count, (bar) {
    final from = bar * pixels ~/ count;
    final to = math.max(from + 1, (bar + 1) * pixels ~/ count);
    var loudest = 0;
    for (var i = from; i < to; i++) {
      loudest = math.max(loudest, math.max(waveform.getPixelMin(i).abs(), waveform.getPixelMax(i).abs()));
    }
    return loudest;
  });
  final top = loudness.reduce(math.max);
  if (top == 0) return List.filled(count, 0);
  return [for (final value in loudness) value / top];
}

/// The file the peaks of the recording cached as [recording] are kept in; the
/// recording itself need not be there (iOS caches it where just_audio picks).
File peaksFileOf(File recording) => File('${recording.path}.peaks');

/// Reads peaks kept by [writePeaks]; null when there are none, or when the
/// app was killed while writing them.
Future<List<double>?> readPeaks(File file) async {
  try {
    if (!await file.exists()) return null;
    return [for (final v in jsonDecode(await file.readAsString()) as List) (v as num).toDouble()];
  } on FormatException {
    return null;
  }
}

/// Keeps [peaks] in [file], rounded to two places: a hundred numbers of a
/// few bytes each.
Future<void> writePeaks(File file, List<double> peaks) async {
  await file.parent.create(recursive: true);
  await file.writeAsString(jsonEncode([for (final p in peaks) (p * 100).round() / 100]));
}
