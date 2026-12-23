/// Where the player's clips come from and what is kept of them - the part of
/// the player that differs between a device with files and a browser without.
///
/// [AudioPlaybackService] plays what a store gives it and nothing else in the
/// app touches a clip's bytes, files or waveform: a screen names a clip by its
/// address and its kind ([AudioClipShelf]), and the store decides what that
/// means on this platform. A new platform, or a fix of how one keeps its clips, is a
/// change of a store, not of the screens.
///
/// What a store keeps it also sizes and clears for the cache settings
/// ([keeps], [keptBytes], [forget]), so no one else needs to know where.
///
/// - [DeviceAudioClipStore]: Android and iOS. A clip is cached in a file on
///   the shelf of its kind and played from there again; its waveform is read
///   from that file once and kept beside it. A kind with no shelf is played
///   from memory and nothing of it is kept.
/// - [WebAudioClipStore]: the browser. A clip is fetched whole on every play
///   and played from memory; nothing is kept and no waveform is drawn.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as path;

import 'package:webtrit_phone/utils/directory_utils.dart';

import 'audio_peaks.dart' as audio_peaks;

final _logger = Logger('AudioClipStore');

/// The kinds of clips the player keeps apart, each on a shelf of its own, so
/// each is sized and cleared on its own.
enum AudioClipShelf { voicemail, callRecordings }

/// Where a clip is kept: the [shelf] of its kind and its name there,
/// [cacheKey], or else one made of its [uri]. Without a shelf nothing is kept.
typedef AudioClipPlace = ({AudioClipShelf? shelf, String? cacheKey, Uri? uri});

abstract class AudioClipStore {
  /// The store of the platform the app runs on; [shelves] are the
  /// directories each kind of clip is kept in where there are files, and
  /// [playerCache] the one the player keeps streamed clips in by itself.
  factory AudioClipStore.forPlatform({Map<AudioClipShelf, String> shelves = const {}, String? playerCache}) =>
      kIsWeb ? WebAudioClipStore() : DeviceAudioClipStore(shelves: shelves, playerCache: playerCache);

  /// Whether a clip can be heard on an earpiece, held to the ear like a call.
  bool get hasEarpiece;

  /// The clip at [uri], asked for with [headers], kept at [place].
  Future<AudioSource> remote({required Uri uri, required Map<String, String>? headers, required AudioClipPlace place});

  /// The clip [fetch] brings whole - a recording the server sends at once
  /// rather than streams - kept at [place]; fetched only when it is not kept.
  Future<AudioSource> fetched({required Future<Uint8List> Function() fetch, required AudioClipPlace place});

  /// The waveform kept for the clip at [place] by an earlier play; null when
  /// none is.
  Future<List<double>?> keptPeaks(AudioClipPlace place);

  /// Reads the waveform of [source], just loaded, once it is all on the
  /// device, and keeps it at [place]; [length] is how long the player found
  /// the clip to be. Null when there is none to read.
  Future<List<double>?> collectPeaks(AudioSource source, {required AudioClipPlace place, required Duration? length});

  /// Whether clips of [shelf] are kept here at all, so whether there is
  /// anything to size or clear.
  bool keeps(AudioClipShelf shelf);

  /// How much is kept of the clips of [shelf], in bytes.
  Future<int> keptBytes(AudioClipShelf shelf);

  /// Forgets every kept clip of [shelf] and its waveform; each is fetched
  /// again on its next play. A clip playing from a kept file may still hold
  /// it open: stop the player first.
  Future<void> forget(AudioClipShelf shelf);

  void dispose();
}

/// The clips of a device with files: see [AudioClipStore].
class DeviceAudioClipStore implements AudioClipStore {
  DeviceAudioClipStore({
    this.shelves = const {},
    this.playerCache,
    Future<audio_peaks.ReadPeaks?> Function(File audio)? extractPeaks,
    Future<List<double>?> Function(File file)? readPeaks,
    Future<void> Function(File file, List<double> peaks)? writePeaks,
  }) : _extractPeaks = extractPeaks ?? audio_peaks.extractPeaks,
       _readPeaks = readPeaks ?? audio_peaks.readPeaks,
       _writePeaks = writePeaks ?? audio_peaks.writePeaks;

  /// The directory each kind of clip is kept in.
  final Map<AudioClipShelf, String> shelves;

  /// Where the player keeps by itself what it streams without a file of its
  /// own - voicemail on iOS, the one kind streamed - counted and cleared with
  /// [AudioClipShelf.voicemail].
  final String? playerCache;

  final Future<audio_peaks.ReadPeaks?> Function(File audio) _extractPeaks;
  final Future<List<double>?> Function(File file) _readPeaks;
  final Future<void> Function(File file, List<double> peaks) _writePeaks;

  /// A clip asked for again while it is still being fetched - another clip
  /// played in between, then this one again - waits for the same fetch:
  /// two writers of one file would leave one of them failing.
  final Map<String, Future<AudioSource>> _fetching = {};

  @override
  bool get hasEarpiece => true;

  @override
  Future<AudioSource> remote({
    required Uri uri,
    required Map<String, String>? headers,
    required AudioClipPlace place,
  }) async {
    // No stable caching alternative exists in just_audio (0.10.5).
    // LockCachingAudioSource is the only built-in caching API and has been actively maintained since 2020.
    // ignore: experimental_member_use
    if (Platform.isIOS) return LockCachingAudioSource(uri, headers: headers);

    if (shelves[place.shelf] case final base?) await Directory(base).create(recursive: true);
    // ignore: experimental_member_use
    return LockCachingAudioSource(uri, headers: headers, cacheFile: fileOf(place));
  }

  @override
  Future<AudioSource> fetched({required Future<Uint8List> Function() fetch, required AudioClipPlace place}) async {
    final file = fileOf(place);
    if (file == null) return _HeldAudioSource(await fetch(), 'audio/mpeg');
    return _fetching[file.path] ??= _keep(file, fetch).whenComplete(
      // A block, not an arrow: whenComplete waits for a future its callback
      // returns, and remove() returns this very fetch.
      () {
        _fetching.remove(file.path);
      },
    );
  }

  Future<AudioSource> _keep(File file, Future<Uint8List> Function() fetch) async {
    if (!await file.exists()) {
      final bytes = await fetch();
      // Written beside the final place and moved there whole: a file under
      // the final name is always a complete clip, also after the app was
      // killed in the middle of writing one.
      final part = File('${file.path}.part');
      try {
        await part.parent.create(recursive: true);
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(file.path);
      } catch (_) {
        if (await part.exists()) await part.delete();
        rethrow;
      }
    }
    return AudioSource.file(file.path);
  }

  @override
  Future<List<double>?> keptPeaks(AudioClipPlace place) async {
    final file = fileOf(place);
    return file == null ? null : _readPeaks(audio_peaks.peaksFileOf(file));
  }

  @override
  Future<List<double>?> collectPeaks(
    AudioSource source, {
    required AudioClipPlace place,
    required Duration? length,
  }) async {
    final File recording;
    switch (source) {
      case UriAudioSource(:final uri) when uri.isScheme('file'):
        recording = File(uri.toFilePath());
      // ignore: experimental_member_use
      case LockCachingAudioSource():
        await source.downloadProgressStream.firstWhere((progress) => progress >= 1);
        recording = await source.cacheFile;
      default:
        return null;
    }
    final read = await _extractPeaks(recording);
    if (read == null || read.peaks.isEmpty) return null;
    // A download is reported whole a moment before its last bytes are on the
    // device, so the first read can cover only the start of the clip,
    // stretched over the whole waveform. Such peaks are not kept; the next
    // play reads the clip again.
    if (length == null || read.length < length * 0.95) {
      _logger.info('Waveform of ${recording.path} read ${read.length} of $length; not kept');
      return null;
    }
    if (fileOf(place) case final kept?) await _writePeaks(audio_peaks.peaksFileOf(kept), read.peaks);
    return read.peaks;
  }

  /// The file the clip at [place] is kept in; null without a shelf or a name.
  @visibleForTesting
  File? fileOf(AudioClipPlace place) {
    final base = shelves[place.shelf];
    if (base == null) return null;
    final rawKey = place.cacheKey ?? place.uri?.pathSegments.where((s) => s.isNotEmpty).join('_') ?? '';
    if (rawKey.isEmpty) return null;
    // Prevent path traversal from server-provided keys: strip path
    // separators, and reject the special directory names `.`/`..` which would
    // otherwise escape the shelf via path.join even without a separator.
    final key = rawKey.replaceAll(RegExp(r'[/\\]'), '_');
    if (key == '.' || key == '..') return null;
    return File(path.join(base, key));
  }

  List<Directory> _keptIn(AudioClipShelf shelf) => [
    if (shelves[shelf] case final base?) Directory(base),
    if (shelf == AudioClipShelf.voicemail && playerCache != null) Directory(playerCache!),
  ];

  @override
  bool keeps(AudioClipShelf shelf) => shelves.containsKey(shelf);

  @override
  Future<int> keptBytes(AudioClipShelf shelf) async {
    var total = 0;
    for (final directory in _keptIn(shelf)) {
      try {
        total += await directorySizeBytes(directory);
      } catch (e, s) {
        _logger.warning('Failed to size ${directory.path}', e, s);
      }
    }
    return total;
  }

  @override
  Future<void> forget(AudioClipShelf shelf) async {
    for (final directory in _keptIn(shelf)) {
      try {
        await deleteDirectoryRecursively(directory);
      } catch (e, s) {
        _logger.warning('Failed to clear ${directory.path}', e, s);
      }
    }
  }

  @override
  void dispose() {}
}

/// The clips of the browser: see [AudioClipStore].
class WebAudioClipStore implements AudioClipStore {
  WebAudioClipStore({http.Client? httpClient}) : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  /// The browser owns the audio device: there is no earpiece to choose.
  @override
  bool get hasEarpiece => false;

  /// Fetched with [headers] rather than handed to the browser by address:
  /// the audio element it plays from sends none of the headers that
  /// authorise the request.
  @override
  Future<AudioSource> remote({
    required Uri uri,
    required Map<String, String>? headers,
    required AudioClipPlace place,
  }) async {
    final response = await _httpClient.get(uri, headers: headers);
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}', uri);
    return _HeldAudioSource(response.bodyBytes, response.headers['content-type'] ?? 'audio/mpeg');
  }

  @override
  Future<AudioSource> fetched({required Future<Uint8List> Function() fetch, required AudioClipPlace place}) async =>
      _HeldAudioSource(await fetch(), 'audio/mpeg');

  @override
  Future<List<double>?> keptPeaks(AudioClipPlace place) async => null;

  @override
  Future<List<double>?> collectPeaks(
    AudioSource source, {
    required AudioClipPlace place,
    required Duration? length,
  }) async => null;

  @override
  bool keeps(AudioClipShelf shelf) => false;

  @override
  Future<int> keptBytes(AudioClipShelf shelf) async => 0;

  @override
  Future<void> forget(AudioClipShelf shelf) async {}

  @override
  void dispose() => _httpClient.close();
}

/// A clip held in memory, handed to the player whole: in the browser the
/// player asks once for all of it and plays it from there.
// ignore: experimental_member_use
class _HeldAudioSource extends StreamAudioSource {
  _HeldAudioSource(this._bytes, this._contentType);

  final Uint8List _bytes;
  final String _contentType;

  @override
  // ignore: experimental_member_use
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = start ?? 0;
    final to = end ?? _bytes.length;
    // ignore: experimental_member_use
    return StreamAudioResponse(
      sourceLength: _bytes.length,
      contentLength: to - from,
      offset: from,
      stream: Stream.value(_bytes.sublist(from, to)),
      contentType: _contentType,
    );
  }
}
