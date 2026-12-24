import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

// TODO:
// - add transfer
// - add incoming RTP check to verify app actions

final _logger = Logger('pjsua_call_server');

final _processes = <int, Process>{};

/// What each pjsua process printed. An entry outlives its process, so that `/log` can still
/// say how a call ended; the oldest sessions are dropped first.
final _outputs = <int, PjsuaOutput>{};
const _keptOutputs = 20;

/// The video codecs pjsua is built with, by the name the `video_codec` parameter takes.
/// pjsua finds a codec by the start of its id, so a name works whatever payload type number
/// a build gives the codec (`VP8/102` in one, `VP8/104` in another).
const _videoCodecs = {'h264': 'H264', 'vp8': 'VP8', 'vp9': 'VP9', 'h263': 'H263-1998'};

/// The video files `play_video` can send, by the name the `video_file` parameter takes.
const _videoFiles = {'clip': 'vid.avi', 'pattern': 'pattern.avi'};

void main(List<String> args) async {
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    if (record.loggerName == 'pjsua_call_server') {
      // ignore: avoid_print
      print('${record.time} ${record.level.name} ${record.message}');
    }
  });

  final serverPort = args.isNotEmpty ? (int.tryParse(args[0]) ?? 7788) : 7788;

  final server = await HttpServer.bind(InternetAddress.anyIPv4, serverPort);
  _logger.info('pjsua call server listening on http://0.0.0.0:$serverPort');

  await for (final request in server) {
    _logger.info('Received request: ${request.uri}');
    switch (request.uri.path) {
      case '/health':
        _respond(request, HttpStatus.ok, 'ok');
      case '/call':
        try {
          final params = request.uri.queryParameters;

          final options = SessionOptions.fromParams(params);
          final calle = _validateParam(params, 'calle');
          final callTarget = 'sip:$calle@${options.sipServer}';
          _logger.info('Placing pjsua call → $callTarget ($options)');

          final process = await _spawnPjsua(options, callTarget: callTarget);
          _logger.info('pjsua started with PID: ${process.pid}');

          _track(process);
          attachExitMonitor(process.pid);
          if (options.duration > 0) attachStaleProcessMonitor(process.pid, ttl: options.duration + 10);
          attachStateTicker(process.pid);
          attachStdoutConsumer(process.pid, exitOnIdle: true, callPlacedFromConsole: options.videoCodec != null);

          _respond(request, HttpStatus.ok, '${process.pid}');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to spawn pjsua: $e');
        }
      case '/register_autoanswer':
        try {
          final options = SessionOptions.fromParams(request.uri.queryParameters);
          _logger.info('Registering pjsua for auto-answer ($options)');

          final process = await _spawnPjsua(options, autoAnswer: true);
          _logger.info('pjsua started with PID: ${process.pid}');

          _track(process);
          attachExitMonitor(process.pid);
          if (options.duration > 0) attachStaleProcessMonitor(process.pid, ttl: options.duration + 10);
          attachStateTicker(process.pid);
          attachStdoutConsumer(process.pid);

          _respond(request, HttpStatus.ok, '${process.pid}');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to spawn pjsua: $e');
        }
      case '/hold':
        try {
          final pid = int.parse(_validateParam(request.uri.queryParameters, 'pid'));
          final process = _requireProcess(pid);
          process.stdin.writeln('H');
          await process.stdin.flush();
          _logger.info('hold sent to pjsua ($pid)');
          _respond(request, HttpStatus.ok, 'hold sent to pjsua ($pid)');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } on NotFoundException catch (e) {
          _respond(request, HttpStatus.notFound, e.message);
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to hold: $e');
        }
      case '/unhold':
        try {
          final pid = int.parse(_validateParam(request.uri.queryParameters, 'pid'));
          final process = _requireProcess(pid);
          process.stdin.writeln('v');
          await process.stdin.flush();
          _logger.info('unhold sent to pjsua ($pid)');
          _respond(request, HttpStatus.ok, 'unhold sent to pjsua ($pid)');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } on NotFoundException catch (e) {
          _respond(request, HttpStatus.notFound, e.message);
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to unhold: $e');
        }
      case '/hangup':
        try {
          final pid = int.parse(_validateParam(request.uri.queryParameters, 'pid'));
          final process = _requireProcess(pid);
          process.stdin.writeln('h');
          await process.stdin.flush();
          _logger.info('hangup sent to pjsua ($pid)');
          _respond(request, HttpStatus.ok, 'hangup sent to pjsua ($pid)');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } on NotFoundException catch (e) {
          _respond(request, HttpStatus.notFound, e.message);
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to hold: $e');
        }
      case '/command':
        try {
          final params = request.uri.queryParameters;
          final pid = int.parse(_validateParam(params, 'pid'));
          final command = _validateParam(params, 'cmd');
          final process = _requireProcess(pid);
          process.stdin.writeln(command);
          await process.stdin.flush();
          _logger.info('command sent to pjsua ($pid): $command');
          _respond(request, HttpStatus.ok, 'command sent to pjsua ($pid)');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } on NotFoundException catch (e) {
          _respond(request, HttpStatus.notFound, e.message);
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to send the command: $e');
        }
      case '/log':
        try {
          final params = request.uri.queryParameters;
          final pid = int.parse(_validateParam(params, 'pid'));
          final lines = int.parse(_validateParam(params, 'lines', defaultValue: '200'));
          final output = _outputs[pid];
          if (output == null) throw NotFoundException('no output kept for pjsua process $pid');
          _respond(request, HttpStatus.ok, output.tail(lines));
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } on NotFoundException catch (e) {
          _respond(request, HttpStatus.notFound, e.message);
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to read the log: $e');
        }
      case '/close':
        try {
          final pid = int.parse(_validateParam(request.uri.queryParameters, 'pid'));
          _requireProcess(pid);
          await closeProc(pid);
          _logger.info('close sent to pjsua ($pid)');
          _respond(request, HttpStatus.ok, 'instance ($pid) closed');
        } on ArgumentError catch (e) {
          _respond(request, HttpStatus.badRequest, e.message.toString());
        } on NotFoundException catch (e) {
          _respond(request, HttpStatus.notFound, e.message);
        } catch (e) {
          _respond(request, HttpStatus.internalServerError, 'failed to close: $e');
        }
      case '/transfer':
        // Answered, not thrown: an exception here leaves the request loop and ends the server
        // for every other caller.
        _respond(request, HttpStatus.notImplemented, 'transfer is not implemented');
      default:
        _respond(request, HttpStatus.notFound, 'not found');
    }
  }
}

/// The parameters `/call` and `/register_autoanswer` share.
class SessionOptions {
  SessionOptions({
    required this.sipServer,
    required this.sipUsername,
    required this.sipPassword,
    required this.duration,
    required this.playMusic,
    required this.playVideo,
    required this.videoFile,
    required this.videoCodec,
    required this.logLevel,
  });

  factory SessionOptions.fromParams(Map<String, String> params) {
    final duration = int.tryParse(_validateParam(params, 'duration', defaultValue: '60'));
    if (duration == null || duration < 0) throw ArgumentError('"duration" must be a number of seconds, 0 for no limit');

    final logLevel = int.tryParse(_validateParam(params, 'log_level', defaultValue: '1'));
    if (logLevel == null || logLevel < 0 || logLevel > 6) throw ArgumentError('"log_level" must be 0 to 6');

    final videoCodecName = params['video_codec'];
    final videoCodec = videoCodecName == null ? null : _videoCodecs[videoCodecName.toLowerCase()];
    if (videoCodecName != null && videoCodec == null) {
      throw ArgumentError('"video_codec" must be one of ${_videoCodecs.keys.join(', ')}');
    }

    final videoFileName = _validateParam(params, 'video_file', defaultValue: 'clip');
    final videoFile = _videoFiles[videoFileName];
    if (videoFile == null) throw ArgumentError('"video_file" must be one of ${_videoFiles.keys.join(', ')}');

    return SessionOptions(
      sipServer: _validateParam(params, 'sip_server'),
      sipUsername: _validateParam(params, 'sip_username'),
      sipPassword: _validateParam(params, 'sip_password'),
      duration: duration,
      playMusic: params['play_music'] == 'true',
      playVideo: params['play_video'] == 'true',
      videoFile: videoFile,
      videoCodec: videoCodec,
      logLevel: logLevel,
    );
  }

  final String sipServer;
  final String sipUsername;
  final String sipPassword;

  /// Seconds a call and its pjsua process may last; 0 means until `/close`.
  final int duration;
  final bool playMusic;
  final bool playVideo;

  /// File name under `media/` that `play_video` sends first.
  final String videoFile;

  /// pjsua's name of the only video codec to leave enabled, or null for all of them.
  final String? videoCodec;
  final int logLevel;

  /// Naming a codec asks for video as much as playing a file does; without a file pjsua
  /// sends its own colour bars.
  bool get video => playVideo || videoCodec != null;

  @override
  String toString() =>
      'duration: ${duration}s, playMusic: $playMusic, playVideo: $playVideo, '
      'videoCodec: ${videoCodec ?? 'any'}, logLevel: $logLevel';
}

String _validateParam(Map<String, String> params, String name, {String? defaultValue}) {
  final value = params[name];
  if (value == null || value.isEmpty) {
    if (defaultValue != null) return defaultValue;
    throw ArgumentError('missing "$name" parameter');
  }
  return value;
}

Process _requireProcess(int pid) {
  final process = _processes[pid];
  if (process == null) throw NotFoundException('no active pjsua process with pid $pid');
  return process;
}

class NotFoundException implements Exception {
  NotFoundException(this.message);
  final String message;
}

void _respond(HttpRequest request, int status, String body) {
  request.response
    ..statusCode = status
    ..write(body)
    ..close();
}

void _track(Process process) {
  _processes[process.pid] = process;
  _outputs[process.pid] = PjsuaOutput();
  while (_outputs.length > _keptOutputs) {
    _outputs.remove(_outputs.keys.first);
  }
}

Future<Process> _spawnPjsua(SessionOptions options, {String? callTarget, bool autoAnswer = false}) async {
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  final musicFile = '$scriptDir/media/flying_bird.wav';

  // The chosen file first: `--auto-play-avi` sends the first one. The others are loaded too,
  // so that a call can be switched to them (`vid call cap`).
  final videoFiles = [
    '$scriptDir/media/${options.videoFile}',
    for (final file in _videoFiles.values)
      if (file != options.videoFile) '$scriptDir/media/$file',
  ];
  if (options.playVideo) {
    final missing = videoFiles.where((file) => !File(file).existsSync());
    if (missing.isNotEmpty) {
      throw StateError(
        'play_video needs ${missing.join(', ')}: uncompressed AVI files that the Docker image makes '
        'when it is built (see README, "Bundled media files")',
      );
    }
  }

  // A video codec can only be chosen through pjsua's console, and only before the call is
  // set up. A target given on the command line is dialled before the console reads anything,
  // so with a codec named the call is placed from the console too, after the codec commands.
  final consoleTarget = options.videoCodec != null ? callTarget : null;

  final process = await Process.start('pjsua', [
    '--id=sip:${options.sipUsername}@${options.sipServer}',
    '--registrar=sip:${options.sipServer}',
    '--username=${options.sipUsername}',
    '--password=${options.sipPassword}',
    '--realm=*',
    '--local-port=0',
    '--null-audio',
    '--auto-loop',
    if (options.playMusic) '--play-file=$musicFile',
    if (options.playMusic) '--auto-play',
    if (options.video) '--video',
    if (options.playVideo)
      for (final file in videoFiles) '--play-avi=$file',
    if (options.playVideo) '--auto-play-avi',
    if (options.duration > 0) '--duration=${options.duration}',
    '--log-append',
    '--no-stderr',
    '--no-color',
    '--use-compact-form',
    '--publish',
    '--log-level=${options.logLevel}',
    '--app-log-level=${options.logLevel}',
    if (autoAnswer) '--auto-answer=200',
    if (consoleTarget == null) ?callTarget,
  ]);

  final pid = process.pid;
  _logger.info('pjsua started with PID: $pid');

  final videoCodec = options.videoCodec;
  if (videoCodec != null) {
    // Priority 0 disables a codec. Raising the wanted one is not enough: pjsua answers with
    // the first codec of the caller's list that it has enabled.
    final commands = [
      for (final codec in _videoCodecs.values)
        if (codec != videoCodec) 'vid codec prio $codec 0',
      if (consoleTarget != null) ...['m', consoleTarget],
    ];
    // One write, so that the empty line of the state ticker cannot land between `m` and the
    // address it asks for.
    process.stdin.write(commands.map((command) => '$command\n').join());
    await process.stdin.flush();
  }

  return process;
}

Future<void> closeProc(int pid) async {
  final process = _processes[pid];
  if (process != null) {
    _logger.info('Closing pjsua ($pid)');
    process.stdin.writeln('q');
    await process.stdin.flush();
    await Future.delayed(const Duration(seconds: 5));
    process.kill();
    _processes.remove(pid);
  }
}

void attachExitMonitor(int pid) {
  final process = _processes[pid];
  if (process != null) {
    process.exitCode.then((code) {
      _logger.info('pjsua ($pid) exited with code $code');
      _processes.remove(pid);
    });
  }
}

void attachStaleProcessMonitor(int pid, {int ttl = 60}) {
  final startTime = DateTime.now();
  Timer.periodic(Duration(seconds: 10), (timer) async {
    if (_processes[pid] != null) {
      if (DateTime.now().difference(startTime).inSeconds > ttl) {
        _logger.info('pjsua ($pid) is stale, removing');
        closeProc(pid);
      }
    } else {
      timer.cancel();
    }
  });
}

void attachStateTicker(int pid) {
  Timer.periodic(const Duration(seconds: 1), (timer) async {
    if (_processes[pid] != null) {
      _processes[pid]!.stdin.writeln('');
      await _processes[pid]!.stdin.flush();
    } else {
      timer.cancel();
    }
  });
}

final _activeCallCount = RegExp(r'You have (\d+) active call');

/// [callPlacedFromConsole]: the call starts only after pjsua has printed its first menu, which
/// already says "0 active call"; the process is then closed on the first zero that follows a
/// call, not on the first zero.
void attachStdoutConsumer(int pid, {bool exitOnIdle = false, bool callPlacedFromConsole = false}) {
  final process = _processes[pid];
  if (process == null) return;
  var sawCall = false;
  process.stdout.transform(Utf8Decoder(allowMalformed: true)).forEach((chunk) async {
    _logger.info('pjsua ($pid): $chunk');
    _logger.info('pjsua ($pid): ${chunk.length} \n-------------------------------');
    _outputs[pid]?.add(chunk);

    if (!exitOnIdle) return;

    var idle = false;
    if (callPlacedFromConsole) {
      for (final match in _activeCallCount.allMatches(chunk)) {
        if (match.group(1) != '0') {
          sawCall = true;
          idle = false;
        } else if (sawCall) {
          idle = true;
        }
      }
    } else {
      idle = chunk.contains('You have 0 active call');
    }

    if (idle) {
      _logger.info('0 active call detected, shutting down pjsua ($pid)');
      closeProc(pid);
    }
  });
}

/// The output of one pjsua process without what its console repeats.
///
/// The state ticker makes pjsua print its menu and account list every second. Kept as they
/// come, a few minutes of them push every SIP message out of the buffer, so the menu is
/// dropped and a status line is kept only when it differs from the last one of its kind.
class PjsuaOutput {
  static const _maxLines = 5000;

  static final _menuLine = RegExp(r'^[|+]');
  static final _prompt = RegExp(r'^(>>>+ ?)+');
  static final _statusNoise = RegExp(r'^\s*(Account list:|Buddy list:|-none-|Online status:.*)\s*$');
  static final _accountLine = RegExp(r'^\s*\*?\[\s*(\d+)\]\s');
  static final _expires = RegExp(r'\(expires=\d+\)');

  final _lines = ListQueue<String>();
  final _lastStatus = <String, String>{};
  var _unfinished = '';

  void add(String chunk) {
    final parts = (_unfinished + chunk).split('\n');
    _unfinished = parts.removeLast();
    for (final part in parts) {
      final line = part.replaceFirst(_prompt, '').trimRight();
      if (line.isEmpty || _menuLine.hasMatch(line) || _statusNoise.hasMatch(line)) continue;

      final statusKey = _statusKey(line);
      if (statusKey != null) {
        // The seconds left of a registration change on every print and say nothing new.
        final comparable = line.replaceAll(_expires, '');
        if (_lastStatus[statusKey] == comparable) continue;
        _lastStatus[statusKey] = comparable;
      }

      _lines.addLast(line);
      if (_lines.length > _maxLines) _lines.removeFirst();
    }
  }

  String? _statusKey(String line) {
    if (_activeCallCount.hasMatch(line)) return 'calls';
    if (line.startsWith('Current call id=')) return 'current call';
    final account = _accountLine.firstMatch(line);
    return account == null ? null : 'account ${account.group(1)}';
  }

  String tail(int count) => _lines.skip(_lines.length > count ? _lines.length - count : 0).join('\n');
}
