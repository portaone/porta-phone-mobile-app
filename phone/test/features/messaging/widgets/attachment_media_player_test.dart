import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_media_player.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

/// The platform side of the player: it records what each player was created
/// with and lets a test send the events a real one would.
class _FakePlatform extends VideoPlayerPlatform {
  final created = <DataSource>[];
  final disposed = <int>[];
  final sought = <(int, Duration)>[];
  final speeds = <(int, double)>[];
  final _events = <int, StreamController<VideoEvent>>{};

  void send(int playerId, VideoEvent event) => _events[playerId]!.add(event);

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    created.add(options.dataSource);
    final id = created.length;
    _events[id] = StreamController<VideoEvent>();
    // Opened at once, as a short video read from a link would be.
    scheduleMicrotask(
      () => send(
        id,
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 10),
          size: const Size(16, 9),
        ),
      ),
    );
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async => disposed.add(playerId);

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(int playerId, bool preventsDisplaySleep) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async => speeds.add((playerId, speed));

  @override
  Future<void> seekTo(int playerId, Duration position) async => sought.add((playerId, position));

  /// The player [playerId] fails as a source that refuses its link does.
  void fail(int playerId) =>
      _events[playerId]!.addError(PlatformException(code: 'VideoError', message: 'Source error'));

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
}

/// The player's cache as the repository uses it, holding the content whole
/// once [whole] is set.
class _FakePlayerCache implements PlayerCache {
  _FakePlayerCache({this.opens = true});

  final bool opens;
  bool whole = false;

  /// Only a few bytes are missing, as after a player that read on to the end.
  bool fewMissing = false;
  final calls = <String>[];

  /// Holds [open] until completed, to see a player closed while the cache opens.
  Completer<void>? opening;

  @override
  Map<String, String> headersFor(String key) => {'x-player-cache-key': key};

  @override
  Future<bool> open(String directory, {required int maxBytes}) async {
    await opening?.future;
    if (opens) Directory(directory).createSync(recursive: true);
    return opens;
  }

  @override
  Future<({int? length, int cached})> state(String key) async {
    calls.add('state');
    // Far more missing than the gaps a player leaves, until whole.
    const length = 100 << 20;
    return (length: length, cached: whole ? length : (fewMissing ? length - 100 : 10));
  }

  @override
  Future<bool> fill(String key, Uri link, {int position = 0, int? length}) async {
    calls.add('fill');
    return false;
  }

  @override
  Future<bool> save(String key, String path, {Uri? link}) async {
    calls.add(link == null ? 'save' : 'save from link');
    if (!whole) return false;
    File(path).writeAsBytesSync(List.filled(100, 1));
    return true;
  }

  @override
  Future<Uint8List?> read(String key, {required int position, required int length, Uri? link}) async {
    calls.add('read $key');
    return null;
  }

  @override
  Future<({int width, int height, int? durationMs})?> picture(
    String key,
    String path, {
    Uri? link,
    int maxSide = 0,
    int timeMs = 0,
  }) async {
    calls.add('picture $key');
    return null;
  }

  @override
  Future<List<String>> complete() async => const [];

  @override
  Future<void> forget(Iterable<String> keys) async => calls.add('forget');

  @override
  Future<void> clear() async => calls.add('clear');

  @override
  bool isPiece(String path) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const video = MessageAttachment(id: 'v1', position: 0, kindName: 'video', statusName: 'ready');

  late Directory root;
  late _FakePlatform platform;

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachment_media_player_test_');
    platform = _FakePlatform();
    VideoPlayerPlatform.instance = platform;
  });

  tearDown(() {
    EnvironmentConfig.clearOverrides();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  AttachmentsRepository files(PlayerCache stream, {Completer<void>? linksGate}) =>
      AttachmentsRepository.withLinks('${root.path}/cache', (ids) async {
        await linksGate?.future;
        return {
          for (final id in ids)
            id: AttachmentLink(
              url: 'https://core.example/api/v1/attachments/$id?token=t',
              thumbnailUrl: null,
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        };
      }, playerCache: stream);

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  group('the player the build is set to', () {
    test('is the caching one by default and when set so', () {
      final repository = files(_FakePlayerCache());
      expect(AttachmentMediaPlayer.of(video, repository), isA<CachingAttachmentMediaPlayer>());
      EnvironmentConfig.applyOverrides({EnvironmentConfig.ATTACHMENT_MEDIA_PLAYBACK__NAME: 'caching'});
      expect(AttachmentMediaPlayer.of(video, repository), isA<CachingAttachmentMediaPlayer>());
      repository.dispose();
    });

    test('is the streaming one when set so and for a value it does not know', () {
      final repository = files(_FakePlayerCache());
      EnvironmentConfig.applyOverrides({EnvironmentConfig.ATTACHMENT_MEDIA_PLAYBACK__NAME: 'streaming'});
      expect(AttachmentMediaPlayer.of(video, repository).runtimeType, StreamingAttachmentMediaPlayer);
      EnvironmentConfig.applyOverrides({EnvironmentConfig.ATTACHMENT_MEDIA_PLAYBACK__NAME: 'other'});
      expect(AttachmentMediaPlayer.of(video, repository).runtimeType, StreamingAttachmentMediaPlayer);
      repository.dispose();
    });
  });

  test('the streaming player reads the link as it comes, with no key and no cache', () async {
    final stream = _FakePlayerCache();
    final repository = files(stream);
    final player = StreamingAttachmentMediaPlayer(video, repository);

    await player.open(autoPlay: false);

    expect(player.isReady, isTrue);
    expect(platform.created.single.uri, 'https://core.example/api/v1/attachments/v1?token=t');
    expect(platform.created.single.httpHeaders, isEmpty);
    player.dispose();
    await settle();
    expect(stream.calls, isEmpty);
    repository.dispose();
  });

  test('plays at the speed asked for, before it is ready and after', () async {
    final stream = _FakePlayerCache();
    final repository = files(stream);
    final player = StreamingAttachmentMediaPlayer(video, repository);

    await player.setSpeed(1.5);
    expect(platform.speeds, isEmpty);
    await player.open();
    await settle();
    expect(platform.speeds.last, (1, 1.5));

    await player.setSpeed(2);
    expect(platform.speeds.last, (1, 2.0));

    player.dispose();
    await settle();
    repository.dispose();
  });

  group('the caching player', () {
    test('reads the link through the cache under the id of the attachment', () async {
      final repository = files(_FakePlayerCache());
      final player = CachingAttachmentMediaPlayer(video, repository);

      await player.open(autoPlay: false);

      expect(player.isReady, isTrue);
      expect(platform.created.single.uri, 'https://core.example/api/v1/attachments/v1?token=t');
      expect(platform.created.single.httpHeaders, {'x-player-cache-key': 'v1'});
      player.dispose();
      repository.dispose();
    });

    test('keeps the file once the player has loaded to the end, and the cache drops its copy on close', () async {
      final stream = _FakePlayerCache();
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);
      await settle();
      // As it opens it only asks whether all is there: nothing is fetched.
      expect(stream.calls, ['save']);

      stream.whole = true;
      platform.send(
        1,
        VideoEvent(
          eventType: VideoEventType.bufferingUpdate,
          buffered: [DurationRange(Duration.zero, const Duration(seconds: 10))],
        ),
      );
      await settle();

      expect(repository.file('v1'), isNotNull);
      player.dispose();
      await settle();
      expect(platform.disposed, [1]);
      expect(stream.calls, ['save', 'save', 'forget']);
      repository.dispose();
    });

    test('keeps no file while the player has not loaded to the end', () async {
      final stream = _FakePlayerCache();
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);

      platform.send(
        1,
        VideoEvent(
          eventType: VideoEventType.bufferingUpdate,
          buffered: [DurationRange(Duration.zero, const Duration(seconds: 4))],
        ),
      );
      await settle();
      player.dispose();
      await settle();

      expect(repository.file('v1'), isNull);
      // On close it had not read to the end: what was read stays for the next time, and
      // what is missing is not even measured.
      expect(stream.calls, ['save', 'save']);
      repository.dispose();
    });

    test('plays the file when the device has it, through no cache', () async {
      final repository = files(_FakePlayerCache());
      File('${root.path}/cache/v1')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      final player = CachingAttachmentMediaPlayer(video, repository);

      await player.open(autoPlay: false);

      expect(platform.created.single.sourceType, DataSourceType.file);
      expect(platform.created.single.httpHeaders, isEmpty);
      player.dispose();
      repository.dispose();
    });

    test('a download of its file while it plays leaves the cache its copy until it closes', () async {
      final stream = _FakePlayerCache()..whole = true;
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);
      await settle();
      File('${root.path}/cache/v1').deleteSync();
      stream.calls.clear();

      await repository.fetchFile('v1');
      // The player still reads it: the copy stays.
      expect(stream.calls, ['save']);

      player.dispose();
      await settle();
      expect(stream.calls, ['save', 'forget']);
      repository.dispose();
    });

    test('a player that played the file asks nothing of the cache when it closes', () async {
      final stream = _FakePlayerCache();
      final repository = files(stream);
      File('${root.path}/cache/v1')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);

      player.dispose();
      await settle();

      expect(stream.calls, isEmpty);
      repository.dispose();
    });

    test('a link refused while it plays: a fresh link, the same key, from where it was', () async {
      final stream = _FakePlayerCache();
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);
      await player.seek(const Duration(seconds: 5));
      await settle();

      platform.fail(1);
      // A fresh link waits out the batching of link requests.
      await Future<void>.delayed(BatchLoader.defaultWindow * 5);

      expect(platform.created, hasLength(2));
      expect(platform.created[1].httpHeaders, {'x-player-cache-key': 'v1'});
      // The failed player's value says zero; it goes on from where it was.
      expect(platform.sought.last, (2, const Duration(seconds: 5)));
      expect(player.error, isNull);
      expect(player.isReady, isTrue);
      expect(repository.reading.value, isTrue);
      player.dispose();
      await settle();
      // One reader for both players of the link: released once, as it closes.
      expect(repository.reading.value, isFalse);
      repository.dispose();
    });

    test('closed before its link comes, it leaves no reader counted', () async {
      final linksGate = Completer<void>();
      final repository = files(_FakePlayerCache(), linksGate: linksGate);
      final player = CachingAttachmentMediaPlayer(video, repository);

      final opening = player.open(autoPlay: false);
      await settle();
      player.dispose();
      linksGate.complete();
      await opening;
      await settle();

      expect(repository.reading.value, isFalse);
      expect(platform.created, isEmpty);
      repository.dispose();
    });

    test('closed while the cache opens for its first read, it leaves no reader counted', () async {
      final stream = _FakePlayerCache()..opening = Completer<void>();
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);

      final opening = player.open(autoPlay: false);
      await Future<void>.delayed(BatchLoader.defaultWindow * 3);
      player.dispose();
      stream.opening!.complete();
      await opening;
      await settle();

      expect(repository.reading.value, isFalse);
      repository.dispose();
    });

    test('closed before it read to the end, it fetches none of what is missing', () async {
      final stream = _FakePlayerCache()..fewMissing = true;
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);
      platform.send(
        1,
        VideoEvent(
          eventType: VideoEventType.bufferingUpdate,
          buffered: [DurationRange(Duration.zero, const Duration(seconds: 4))],
        ),
      );
      await settle();

      player.dispose();
      await settle();

      expect(stream.calls.where((call) => call == 'save from link'), isEmpty);
      repository.dispose();
    });

    test('closed after it read to the end, it fetches the few bytes it passed by', () async {
      final stream = _FakePlayerCache()..fewMissing = true;
      final repository = files(stream);
      final player = CachingAttachmentMediaPlayer(video, repository);
      await player.open(autoPlay: false);
      // The cache cannot fill while the player reads: the gaps wait for its close.
      stream.calls.clear();
      platform.send(
        1,
        VideoEvent(
          eventType: VideoEventType.bufferingUpdate,
          buffered: [DurationRange(Duration.zero, const Duration(seconds: 10))],
        ),
      );
      await settle();
      final whileReading = stream.calls.where((call) => call == 'save from link').length;

      player.dispose();
      await settle();

      expect(stream.calls.where((call) => call == 'save from link').length, greaterThan(whileReading));
      repository.dispose();
    });

    test('plays as the streaming one where the platform player has no cache', () async {
      final repository = files(_FakePlayerCache(opens: false));
      final player = CachingAttachmentMediaPlayer(video, repository);

      await player.open(autoPlay: false);

      expect(player.isReady, isTrue);
      expect(platform.created.single.httpHeaders, isEmpty);
      player.dispose();
      repository.dispose();
    });
  });
}
