import 'dart:io';
import 'dart:typed_data';

import 'package:api/api.dart' show WebtritApiClient;
import 'package:archive/archive.dart';
import 'package:path/path.dart' as path;

/// The recordings of calls in the history, kept on the phone once fetched.
abstract class CallRecordingsRepository {
  /// The recording [recordingId] as an MP3 file on the phone: fetched on the
  /// first call, read from the phone after.
  Future<File> file(String recordingId);

  /// Where the waveform of the recording [recordingId] is kept once read.
  File peaksFile(String recordingId);
}

class CallRecordingsRepositoryImpl implements CallRecordingsRepository {
  CallRecordingsRepositoryImpl(this._webtritApiClient, this._token, {required String cacheBasePath})
    : _cacheBasePath = cacheBasePath;

  final WebtritApiClient _webtritApiClient;
  final String _token;
  final String _cacheBasePath;

  /// A recording asked for again while it is still being fetched - a second
  /// press, a second screen - waits for the same fetch.
  final Map<String, Future<File>> _fetching = {};

  @override
  Future<File> file(String recordingId) => _fetching[recordingId] ??= _file(recordingId).whenComplete(
    // A block, not an arrow: whenComplete waits for a future its callback
    // returns, and remove() returns this very fetch.
    () {
      _fetching.remove(recordingId);
    },
  );

  @override
  File peaksFile(String recordingId) => File(path.join(_cacheBasePath, '${_key(recordingId)}.peaks'));

  Future<File> _file(String recordingId) async {
    final file = File(path.join(_cacheBasePath, '${_key(recordingId)}.mp3'));
    if (await file.exists()) return file;

    final bytes = await _webtritApiClient.getUserRecording(_token, recordingId);
    // Written beside the final place and moved there whole: a file under the
    // final name is always a complete recording, also after the app was
    // killed in the middle of writing one.
    final part = File('${file.path}.part');
    try {
      await part.parent.create(recursive: true);
      await part.writeAsBytes(_isZip(bytes) ? _firstStreamOf(bytes) : bytes, flush: true);
      await part.rename(file.path);
    } catch (_) {
      if (await part.exists()) await part.delete();
      rethrow;
    }
    return file;
  }

  /// A call with two audio streams is recorded once per stream, and the
  /// server sends the files as a ZIP, `<call>_1.mp3` and `<call>_2.mp3`, in
  /// no fixed order. Each is the whole call, both parties mixed, so the first
  /// stream is the recording.
  static Uint8List _firstStreamOf(Uint8List zip) {
    final entries = ZipDecoder().decodeBytes(zip).files.where((entry) => entry.isFile).toList()
      ..sort((a, b) => path.basename(a.name).compareTo(path.basename(b.name)));
    return entries.first.content;
  }

  /// The id as a file name: the server makes it, so it may hold anything,
  /// separators included.
  static String _key(String recordingId) => Uri.encodeComponent(recordingId).replaceAll('.', '%2E');

  /// A ZIP starts with its first local file header, `PK\x03\x04`.
  static bool _isZip(Uint8List bytes) =>
      bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b && bytes[2] == 0x03 && bytes[3] == 0x04;
}
