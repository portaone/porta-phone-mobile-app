import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:record/record.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';

/// A voice message as it was recorded: its file, how long it lasts and its
/// waveform for the bubble.
class VoiceRecording {
  const VoiceRecording({required this.file, required this.duration, required this.waveform});

  final File file;
  final Duration duration;

  /// [VoiceRecorder.waveformSize] values, base64.
  final String waveform;
}

/// The recording could not be started, or gave no file.
class VoiceRecorderException implements Exception {
  const VoiceRecorderException(this.reason);

  final String reason;

  @override
  String toString() => 'VoiceRecorderException($reason)';
}

/// Records a voice message with the microphone: the one class over the
/// `record` plugin. A message is recorded in the form it is sent in - AAC-LC,
/// one channel, in an m4a file - so nothing converts it afterwards.
///
/// One recording runs at a time. While it runs, [levels] tells how loud the
/// voice is, for the live wave; the same values, kept, make the waveform of
/// the finished message.
///
/// The system can halt a recording under the app: the plugin pauses it when
/// something else takes the sound - a cellular call that rings, another app -
/// or when the microphone in use goes away, a headset pulled out, and does
/// not take it up again. [halted] says so, and the time stops with it, so
/// that who shows the recording does not go on counting what is not recorded.
class VoiceRecorder {
  VoiceRecorder({AudioRecorder Function()? createRecorder}) : _createRecorder = createRecorder ?? AudioRecorder.new;

  /// Bits a second of a voice message. Speech stays clear at it, and about
  /// two minutes fit half a megabyte, the size a message of a mobile operator
  /// may have.
  ///
  /// Read from the first of [AudioEncoding.steps], with [sampleRate]: a
  /// picked sound converted for an MMS then sounds like a voice message, and
  /// the length that fits a message ([longestWithin]) counts with the same
  /// rate.
  static final bitRate = AudioEncoding.steps.first.bitrate;

  /// Samples a second: enough for the band a voice takes at [bitRate].
  static final sampleRate = AudioEncoding.steps.first.sampleRate;

  /// What a recording takes before any sound: on iOS the file begins with a
  /// region of a fixed size, 32 KB at [sampleRate]; Android has none, and is
  /// counted as if it had.
  static const _fileStartBytes = 32 * 1024;

  /// How much larger than [bitRate] times its length the sound of a
  /// recording comes out in its file, on either platform.
  static const _fileOverSound = 1.04;

  /// How long a recording may run for its file to stay within [bytes]:
  /// where a message has a size, a voice message stops by itself at it. One
  /// count for both platforms, the smaller: 112 seconds in 498750 bytes,
  /// where iOS holds about 118 and Android about 126.
  static Duration longestWithin(int bytes) {
    final forSound = bytes - _fileStartBytes;
    if (forSound <= 0) return Duration.zero;
    return Duration(milliseconds: (forSound * 8000 / (bitRate * _fileOverSound)).floor());
  }

  /// What the core takes as the waveform of a voice message.
  static const waveformSize = 64;

  /// How often the loudness is read while recording.
  static const levelInterval = Duration(milliseconds: 100);

  /// The loudness, in decibels below full scale, drawn as silence.
  static const _silenceDb = -50.0;

  final AudioRecorder Function() _createRecorder;

  AudioRecorder? _recorder;
  StreamSubscription<Amplitude>? _amplitudes;
  StreamSubscription<RecordState>? _states;
  StreamController<double>? _levels;
  StreamController<void>? _halts;
  File? _target;
  final _watch = Stopwatch();
  final _recorded = <double>[];

  /// Whether a recording runs.
  bool get isRecording => _recorder != null;

  /// How long the running recording has run; how long the last one ran once
  /// it has stopped.
  Duration get elapsed => _watch.elapsed;

  /// How loud the voice is, 0 to 1, every [levelInterval] of the running
  /// recording; closed when it ends. Empty when none runs.
  Stream<double> get levels => _levels?.stream ?? const Stream.empty();

  /// Fires when the system halts the running recording, which the app never
  /// does itself. Nothing more is recorded from then on, and [elapsed] stands
  /// still; the recording is still there to be ended with [stop], which
  /// answers what was recorded, or thrown away with [cancel]. Closed when the
  /// recording ends; empty when none runs.
  Stream<void> get halted => _halts?.stream ?? const Stream.empty();

  /// Starts recording into [target], whose folder is made. The app must hold
  /// the microphone permission already. Throws [VoiceRecorderException] when
  /// the recording does not start.
  Future<void> start(File target) async {
    if (isRecording) throw const VoiceRecorderException('already_recording');

    final recorder = _createRecorder();
    try {
      await target.parent.create(recursive: true);
      await recorder.start(
        RecordConfig(encoder: AudioEncoder.aacLc, bitRate: bitRate, sampleRate: sampleRate, numChannels: 1),
        path: target.path,
      );
    } catch (e) {
      await _release(recorder);
      throw VoiceRecorderException('$e');
    }

    _recorder = recorder;
    _target = target;
    _recorded.clear();
    _watch
      ..reset()
      ..start();
    final levels = _levels = StreamController<double>.broadcast();
    _amplitudes = recorder.onAmplitudeChanged(levelInterval).listen((amplitude) {
      final level = levelOf(amplitude.current);
      _recorded.add(level);
      if (!levels.isClosed) levels.add(level);
    });
    // The app only ever starts and ends a recording, and stops listening
    // before it ends one: a state other than recording seen here is the
    // system's doing.
    final halts = _halts = StreamController<void>.broadcast();
    _states = recorder.onStateChanged().listen((state) {
      if (state == RecordState.record || !_watch.isRunning) return;
      _watch.stop();
      if (!halts.isClosed) halts.add(null);
    });
  }

  /// Ends the running recording and answers it; null when none runs. Throws
  /// [VoiceRecorderException] when it left no file.
  Future<VoiceRecording?> stop() async {
    final recorder = _recorder;
    final target = _target;
    if (recorder == null || target == null) return null;

    _watch.stop();
    await _end();
    try {
      await recorder.stop();
    } catch (e) {
      throw VoiceRecorderException('$e');
    } finally {
      await _release(recorder);
    }
    if (!await target.exists() || await target.length() == 0) throw const VoiceRecorderException('no_file');

    return VoiceRecording(file: target, duration: _watch.elapsed, waveform: base64Encode(waveformOf(_recorded)));
  }

  /// Ends the running recording and throws away what it recorded.
  Future<void> cancel() async {
    final recorder = _recorder;
    final target = _target;
    if (recorder == null) return;

    _watch.stop();
    await _end();
    try {
      await recorder.cancel();
    } catch (_) {
      // Nothing is kept either way.
    } finally {
      await _release(recorder);
    }
    try {
      if (target != null && await target.exists()) await target.delete();
    } on FileSystemException {
      // Its folder is removed by who asked for the recording.
    }
  }

  Future<void> _end() async {
    _recorder = null;
    _target = null;
    await _amplitudes?.cancel();
    _amplitudes = null;
    await _states?.cancel();
    _states = null;
    await _levels?.close();
    _levels = null;
    await _halts?.close();
    _halts = null;
  }

  Future<void> _release(AudioRecorder recorder) async {
    try {
      await recorder.dispose();
    } catch (_) {
      // A recorder that would not close holds nothing the next one needs.
    }
  }

  /// The loudness [dbfs], decibels below full scale as the microphone tells
  /// it (0 the loudest), as a share of the height of a bar: 0 for silence, 1
  /// for the loudest.
  @visibleForTesting
  static double levelOf(double dbfs) {
    if (dbfs.isNaN || dbfs <= _silenceDb) return 0;
    if (dbfs >= 0) return 1;
    return 1 - dbfs / _silenceDb;
  }

  /// The waveform of a recording from the loudness read while it ran:
  /// [waveformSize] values, 0 to 255, each the loudest moment of its share of
  /// the recording. A recording shorter than that many readings is stretched;
  /// one with none is silence.
  static Uint8List waveformOf(List<double> levels) {
    final waveform = Uint8List(waveformSize);
    if (levels.isEmpty) return waveform;

    for (var bar = 0; bar < waveformSize; bar++) {
      final from = bar * levels.length ~/ waveformSize;
      final to = (bar + 1) * levels.length ~/ waveformSize;
      var loudest = 0.0;
      // At least one reading a bar: with fewer readings than bars, the same
      // one stands for several.
      for (var i = from; i < (to > from ? to : from + 1); i++) {
        if (levels[i] > loudest) loudest = levels[i];
      }
      waveform[bar] = (loudest.clamp(0.0, 1.0) * 255).round();
    }
    return waveform;
  }

  /// The bars a stored [waveform] draws, each 0 to 1; null for what is not a
  /// waveform of [waveformSize] values.
  static List<double>? barsOf(String? waveform) {
    if (waveform == null) return null;
    try {
      final bytes = base64Decode(waveform);
      if (bytes.length != waveformSize) return null;
      return [for (final byte in bytes) byte / 255];
    } on FormatException {
      return null;
    }
  }
}
