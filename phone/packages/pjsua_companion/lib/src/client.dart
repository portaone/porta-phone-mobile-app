import 'dart:convert';
import 'dart:io';

class PjsuaCompanionClient {
  const PjsuaCompanionClient({required this.host, required this.port});

  final String host;
  final int port;

  /// Registers [sipUsername] and calls [callee]. Returns the id to pass to the other methods.
  ///
  /// [callDuration] of zero keeps the call and the process until [close]. [videoCodec] is
  /// `h264`, `vp8`, `vp9` or `h263`: the only video codec offered. [videoFile] is `clip` or
  /// `pattern`; [playVideo] and the files need the Docker image. [logLevel] above the default
  /// puts the SIP messages into [log].
  Future<int> call(
    String callee, {
    required String sipServer,
    required String sipUsername,
    required String sipPassword,
    Duration callDuration = const Duration(seconds: 60),
    bool playMusic = false,
    bool playVideo = false,
    String? videoFile,
    String? videoCodec,
    int? logLevel,
  }) async {
    final body = await _get('/call', {
      'calle': callee,
      ..._sessionParams(
        sipServer: sipServer,
        sipUsername: sipUsername,
        sipPassword: sipPassword,
        callDuration: callDuration,
        playMusic: playMusic,
        playVideo: playVideo,
        videoFile: videoFile,
        videoCodec: videoCodec,
        logLevel: logLevel,
      ),
    });
    return int.parse(body.trim());
  }

  /// Registers [sipUsername] and answers every call it gets. The parameters are those of
  /// [call].
  Future<int> registerAutoanswer({
    required String sipServer,
    required String sipUsername,
    required String sipPassword,
    Duration callDuration = const Duration(seconds: 60),
    bool playMusic = false,
    bool playVideo = false,
    String? videoFile,
    String? videoCodec,
    int? logLevel,
  }) async {
    final body = await _get(
      '/register_autoanswer',
      _sessionParams(
        sipServer: sipServer,
        sipUsername: sipUsername,
        sipPassword: sipPassword,
        callDuration: callDuration,
        playMusic: playMusic,
        playVideo: playVideo,
        videoFile: videoFile,
        videoCodec: videoCodec,
        logLevel: logLevel,
      ),
    );
    return int.parse(body.trim());
  }

  Map<String, String> _sessionParams({
    required String sipServer,
    required String sipUsername,
    required String sipPassword,
    required Duration callDuration,
    required bool playMusic,
    required bool playVideo,
    required String? videoFile,
    required String? videoCodec,
    required int? logLevel,
  }) {
    return {
      'sip_server': sipServer,
      'sip_username': sipUsername,
      'sip_password': sipPassword,
      'duration': callDuration.inSeconds.toString(),
      if (playMusic) 'play_music': 'true',
      if (playVideo) 'play_video': 'true',
      'video_file': ?videoFile,
      'video_codec': ?videoCodec,
      'log_level': ?logLevel?.toString(),
    };
  }

  /// Types [command] into the console of pjsua, for what has no method of its own: `dq` for
  /// the statistics of the call, `vid call cap 1 <device>` to send another video. What pjsua
  /// answers appears in [log] a few seconds later.
  Future<void> command(int pid, String command) async {
    await _get('/command', {'pid': '$pid', 'cmd': command});
  }

  /// The last [lines] lines pjsua printed, without its menu. Works after the process ended.
  Future<String> log(int pid, {int lines = 200}) {
    return _get('/log', {'pid': '$pid', 'lines': '$lines'});
  }

  Future<void> close(int pid) async {
    await _get('/close', {'pid': '$pid'});
  }

  Future<void> hangup(int pid) async {
    await _get('/hangup', {'pid': '$pid'});
  }

  Future<void> hold(int pid) async {
    await _get('/hold', {'pid': '$pid'});
  }

  Future<void> unhold(int pid) async {
    await _get('/unhold', {'pid': '$pid'});
  }

  Future<String> _get(String path, Map<String, String> params) async {
    final uri = Uri.http('$host:$port', path, params);
    final client = HttpClient();
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      final response = await req.close().timeout(const Duration(seconds: 10));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) {
        throw Exception('pjsua call server responded ${response.statusCode} for $uri: $body');
      }
      return body;
    } finally {
      client.close();
    }
  }
}
