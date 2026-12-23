import 'dart:typed_data';

import 'package:api/api.dart' show WebtritApiClient;
import 'package:archive/archive.dart';
import 'package:path/path.dart' as path;

/// The recordings of calls in the history.
abstract class CallRecordingsRepository {
  /// The recording [recordingId] as one MP3, as the server has it. Where it
  /// is kept once played is the player's business.
  Future<Uint8List> recording(String recordingId);
}

class CallRecordingsRepositoryImpl implements CallRecordingsRepository {
  CallRecordingsRepositoryImpl(this._webtritApiClient, this._token);

  final WebtritApiClient _webtritApiClient;
  final String _token;

  @override
  Future<Uint8List> recording(String recordingId) async {
    final bytes = await _webtritApiClient.getUserRecording(_token, recordingId);
    return _isZip(bytes) ? _firstStreamOf(bytes) : bytes;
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

  /// A ZIP starts with its first local file header, `PK\x03\x04`.
  static bool _isZip(Uint8List bytes) =>
      bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b && bytes[2] == 0x03 && bytes[3] == 0x04;
}
