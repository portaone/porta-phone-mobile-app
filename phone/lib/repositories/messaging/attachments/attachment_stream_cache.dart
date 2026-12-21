import 'package:flutter/services.dart';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

final _logger = Logger('AttachmentStreamCache');

/// The cache of the platform's player: what a player reads of a file by its
/// link is kept on the device under a key, so that it is read from the device
/// the next time whatever link it then comes by, and becomes an ordinary file
/// once all of it is here. One download serves both the playing and the
/// keeping.
///
/// It knows nothing of what the file is - a video, a sound, anything a player
/// reads by range - and is keyed by the id of the attachment, never by the
/// link, whose token changes with every link the core gives.
///
/// [AttachmentsRepository] owns it: the folder, the file it ends in, the size
/// and the clearing go through there.
abstract interface class AttachmentStreamCache {
  /// The request headers with which a player reads a link so that what it
  /// reads is kept under [key]. They are taken off before the request is sent.
  Map<String, String> headersFor(String key);

  /// Opens the cache in [directory], held to [maxBytes]: past it, what was
  /// used longest ago goes. False when the platform's player has no such
  /// cache - a player then reads its link as it comes and keeps nothing.
  Future<bool> open(String directory, {required int maxBytes});

  /// How long the content kept under [key] is - null while no answer of the
  /// core has told it - and how many of its bytes are kept.
  Future<({int? length, int cached})> state(String key);

  /// Reads from [link] into what is kept under [key] the parts of the range
  /// from [position], [length] bytes long (null: to the end), that are not
  /// kept yet, each by a request of its own range; answers whether all came.
  /// The way a player fills the cache, without playing: the bytes a player
  /// skipped, or a part read before it is played.
  Future<bool> fill(String key, Uri link, {int position = 0, int? length});

  /// Writes the content kept under [key] into the file [path], and answers
  /// whether all of it was written. A false leaves no file at [path].
  ///
  /// Without [link] nothing is fetched: only content kept whole is written.
  /// With [link], what is not kept is read from it on the way, by the ranges
  /// that are missing, and kept as a player's reads are - the length must be
  /// known already ([state]). One pass, rather than [fill] and then a write:
  /// a player reading the same key holds the part it is loading, which a
  /// separate fill could not keep, while a pass that writes the file takes
  /// those bytes from the link without waiting for the player.
  Future<bool> save(String key, String path, {Uri? link});

  /// The bytes of the content kept under [key] from [position], [length] of
  /// them or fewer where the content ends. With [link], what is not kept is
  /// read from it by its range and kept, as a player's reads are; while the
  /// length of the content is not known yet, the request is made to the end,
  /// so that its answer tells the length, and broken off once the bytes asked
  /// have come. Without [link] only what is kept is read: null when not all of
  /// it is. A failure of the network throws.
  Future<Uint8List?> read(String key, {required int position, required int length, Uri? link});

  /// A still picture of the content kept under [key], for content that has
  /// one - the frame of a video at [timeMs] - written as a JPEG into [path],
  /// turned upright, its longest side at most [maxSide] (0: as it is). The
  /// platform reads the content through this cache: what is kept is read from
  /// the device, and with [link] what is not is read from it and kept, so the
  /// bytes the picture needed are not fetched again by a player.
  ///
  /// Answers the picture's size and, when the content states it, its length
  /// in time; null when the content has no picture there - a sound alone, a
  /// broken file - which asking again would not change. A failure to read the
  /// content, which may pass, throws.
  Future<({int width, int height, int? durationMs})?> picture(
    String key,
    String path, {
    Uri? link,
    int maxSide = 0,
    int timeMs = 0,
  });

  /// The keys whose content is kept whole: each can become its file by
  /// [save] with no request. What a player read to the end in a run that
  /// stopped before its file was made.
  Future<List<String>> complete();

  /// Drops what is kept under [keys].
  Future<void> forget(Iterable<String> keys);

  /// Drops all that is kept, and leaves the cache open and usable in its
  /// folder: the folder itself and the few bytes of bookkeeping in it stay,
  /// and are not to be removed from outside while the cache is open.
  Future<void> clear();

  /// Whether the file at [path], under the folder given to [open], is a piece
  /// of kept content - which the limits of the attachments cache may remove -
  /// rather than the cache's own bookkeeping, a few bytes it needs to run.
  bool isPiece(String path);
}

/// The cache of the player `video_player` runs on, through the method channel
/// that the app's forks of its platform sides add: on Android Media3's cache
/// under the player's data source, on iOS a resource loader of AVFoundation
/// over pieces of its own. A platform without a fork has no such channel:
/// [open] answers false there.
class PlatformAttachmentStreamCache implements AttachmentStreamCache {
  const PlatformAttachmentStreamCache();

  static const _channel = MethodChannel('io.flutter.plugins.videoplayer/player_cache');

  /// The header the fork reads the key from; it is never sent.
  static const keyHeader = 'x-player-cache-key';

  /// The endings of the files the content is kept in: Media3's on Android,
  /// the iOS fork's own on iOS. The rest of the folder is bookkeeping.
  static const _pieceSuffixes = ['.exo', '.data'];

  @override
  Map<String, String> headersFor(String key) => {keyHeader: key};

  @override
  Future<bool> open(String directory, {required int maxBytes}) async {
    try {
      return await _channel.invokeMethod<bool>('open', {'directory': directory, 'maxBytes': maxBytes}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      _logger.warning('The player cache did not open: ${e.message}');
      return false;
    }
  }

  @override
  Future<({int? length, int cached})> state(String key) async {
    final state = await _channel.invokeMapMethod<String, int>('state', {'key': key});
    final length = state?['length'] ?? -1;
    return (length: length < 0 ? null : length, cached: state?['cached'] ?? 0);
  }

  @override
  Future<bool> fill(String key, Uri link, {int position = 0, int? length}) async {
    final args = {'key': key, 'url': link.toString(), 'position': position, 'length': ?length};
    return await _channel.invokeMethod<bool>('fill', args) ?? false;
  }

  @override
  Future<bool> save(String key, String path, {Uri? link}) async {
    final args = {'key': key, 'path': path, 'url': ?link?.toString()};
    return await _channel.invokeMethod<bool>('save', args) ?? false;
  }

  @override
  Future<Uint8List?> read(String key, {required int position, required int length, Uri? link}) {
    final args = {'key': key, 'position': position, 'length': length, 'url': ?link?.toString()};
    return _channel.invokeMethod<Uint8List>('read', args);
  }

  @override
  Future<({int width, int height, int? durationMs})?> picture(
    String key,
    String path, {
    Uri? link,
    int maxSide = 0,
    int timeMs = 0,
  }) async {
    final args = {'key': key, 'path': path, 'maxSide': maxSide, 'timeMs': timeMs, 'url': ?link?.toString()};
    final taken = await _channel.invokeMapMethod<String, Object?>('picture', args);
    if (taken == null) return null;
    return (
      width: (taken['width'] as num?)?.toInt() ?? 0,
      height: (taken['height'] as num?)?.toInt() ?? 0,
      durationMs: (taken['durationMs'] as num?)?.toInt(),
    );
  }

  @override
  Future<List<String>> complete() async {
    return await _channel.invokeListMethod<String>('complete') ?? const [];
  }

  @override
  Future<void> forget(Iterable<String> keys) async {
    await _channel.invokeMethod<void>('forget', {'keys': keys.toList()});
  }

  @override
  Future<void> clear() async {
    await _channel.invokeMethod<void>('clear');
  }

  @override
  bool isPiece(String path) => _pieceSuffixes.any(p.basename(path).endsWith);
}
