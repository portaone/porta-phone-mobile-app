import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

final _logger = Logger('AttachmentsRepository');

/// A download the core answered with something else than the file.
class AttachmentDownloadException implements Exception {
  const AttachmentDownloadException(this.attachmentId, this.statusCode);

  final String attachmentId;

  /// The status of the answer; null when the core gave no link at all.
  final int? statusCode;

  @override
  String toString() => 'AttachmentDownloadException(attachmentId: $attachmentId, statusCode: $statusCode)';
}

/// A download whose files were removed while it ran - its message was
/// deleted, the cache was cleared, the user signed out: what came is not kept.
class AttachmentGoneException implements Exception {
  const AttachmentGoneException();

  @override
  String toString() => 'AttachmentGoneException';
}

/// Makes a thumbnail of the picture [source] into [target]; null when the
/// platform cannot read the picture, which is then not tried again.
typedef PictureThumbnailMaker = Future<File?> Function(File source, File target);

/// Makes a thumbnail of the video at [link] into [target] from a frame read
/// by the link, without fetching the file; null when no frame could be read.
typedef VideoThumbnailMaker = Future<File?> Function(Uri link, File target);

/// Makes a thumbnail of the video file [source] into [target] from its first
/// frame; null when no frame could be read.
typedef VideoFileThumbnailMaker = Future<File?> Function(File source, File target);

/// The files and thumbnails of the attachments of stored messages, by the
/// core's id of the attachment: asked from here, a file comes from the device
/// when it is there and from the core when it is not.
///
/// A file is downloaded by a short-lived link ([linkOf]) and kept in
/// a folder under the temporary directory. Whether a file is on the device is
/// the file itself, never a row of the database: the OS may empty that
/// folder. A download is written under another name and renamed when it is
/// whole, so a file that is there is complete. One download runs per file at
/// a time, shared by everyone who asks for it.
///
/// A picture or a video that came with no thumbnail gets one of the device's
/// own ([ownThumbnail]), kept in the thumbnail's place and never uploaded, so
/// whoever draws it reads a thumbnail by one path whoever made it. The frame
/// of a video is cut from its head ([MediaHead]), fetched into the player's
/// cache, so the same bytes then start its player from the device.
///
/// The last use of a file is its modification time, moved when it is asked
/// for; [trim] removes by it what was not used for long, and what was used
/// longest ago while the folder is over its size.
///
/// A player may read a file by its link through the platform player's own
/// cache ([playerCacheHeaders]), which keeps what it reads in a folder inside this
/// one; once all of the file is there it becomes the ordinary file of the
/// attachment ([keepStreamed]), the same as one downloaded. What is kept of a
/// file read in part counts in the size, goes with [wipe], with its message,
/// and by [trim] as the files do.
class AttachmentsRepository with AttachmentLinkApiMapper {
  AttachmentsRepository({
    required api.WebtritApiClient apiClient,
    required String token,
    required this.root,
    http.Client? httpClient,
    PictureThumbnailMaker? pictureThumbnail,
    VideoThumbnailMaker? videoThumbnail,
    VideoFileThumbnailMaker? videoFileThumbnail,
    PlayerCache playerCache = const PlayerCache(),
    AppDatabase? appDatabase,
    bool? namesFilesForPlayers,
  }) : _client = httpClient ?? http.Client(),
       _namesFilesForPlayers = namesFilesForPlayers ?? _platformTellsFormatByName,
       _pictureThumbnail = pictureThumbnail,
       _videoThumbnail = videoThumbnail,
       _videoFileThumbnail = videoFileThumbnail,
       _playerCache = playerCache,
       _storedKinds = appDatabase?.attachmentsDao.getKinds,
       _idleTimeout = defaultDownloadIdleTimeout {
    _links = _linksBy((ids) async {
      final links = await apiClient.getAttachmentLinks(token, ids);
      return {for (final link in links) link.id: attachmentLinkFromApi(link)};
    });
  }

  /// With [requestLinks] in place of the core's answer, for a test that
  /// stands in for the core.
  @visibleForTesting
  AttachmentsRepository.withLinks(
    this.root,
    Future<Map<String, AttachmentLink>> Function(List<String> ids) requestLinks, {
    http.Client? httpClient,
    PictureThumbnailMaker? pictureThumbnail,
    VideoThumbnailMaker? videoThumbnail,
    VideoFileThumbnailMaker? videoFileThumbnail,
    PlayerCache playerCache = const PlayerCache(),
    Future<Map<String, String>> Function()? storedKinds,
    Duration downloadIdleTimeout = defaultDownloadIdleTimeout,
    bool? namesFilesForPlayers,
  }) : _client = httpClient ?? http.Client(),
       _namesFilesForPlayers = namesFilesForPlayers ?? _platformTellsFormatByName,
       _pictureThumbnail = pictureThumbnail,
       _videoThumbnail = videoThumbnail,
       _videoFileThumbnail = videoFileThumbnail,
       _playerCache = playerCache,
       _storedKinds = storedKinds,
       _idleTimeout = downloadIdleTimeout {
    _links = _linksBy(requestLinks);
  }

  /// The folder the files are kept in.
  final String root;

  /// How long before its end a link is no longer handed out: a download
  /// started with it should not find it expired on the way.
  static const linkExpiryMargin = Duration(minutes: 2);

  /// The most ids the core takes in one request for links.
  static const linksMaxBatch = 100;

  /// The links to attachments, asked for right before use. A link lives an
  /// hour and is never stored: answers are kept in memory until they are
  /// about to expire. Ids asked for within the same moment - the thumbnails
  /// of a page of messages - go to the core as one request. A link is never
  /// logged: the token in its query is the access itself.
  late final BatchLoader<String, AttachmentLink> _links;

  static BatchLoader<String, AttachmentLink> _linksBy(
    Future<Map<String, AttachmentLink>> Function(List<String> ids) request,
  ) {
    return BatchLoader(
      request,
      maxBatch: linksMaxBatch,
      isFresh: (link) => link.expiresAt.isAfter(clock.now().add(linkExpiryMargin)),
    );
  }

  final http.Client _client;
  final PictureThumbnailMaker? _pictureThumbnail;
  final VideoThumbnailMaker? _videoThumbnail;
  final VideoFileThumbnailMaker? _videoFileThumbnail;
  final PlayerCache _playerCache;

  /// Whether a file is handed to the platform's players and readers of media
  /// under a name that ends with an extension ([playable]). The media
  /// framework of iOS tells the format of a file by the end of its name and
  /// opens none without one, while a file here is named by its id alone;
  /// Android reads the content and needs nothing.
  final bool _namesFilesForPlayers;

  static bool get _platformTellsFormatByName => Platform.isIOS;

  /// How long a download may go with nothing coming - no answer, no bytes -
  /// before it fails. The platform's client has no such limit, and a
  /// connection that stalls with no error, as a handover between networks
  /// may leave it, would hold the download, and everyone who waits for it,
  /// for good. A slow download that keeps bringing bytes goes on.
  final Duration _idleTimeout;

  static const defaultDownloadIdleTimeout = Duration(seconds: 30);

  /// The kind of every attachment of the stored messages by its id, as the
  /// core named it: what tells the files kept here apart for [usage]. Null
  /// where the repository is given no database.
  final Future<Map<String, String>> Function()? _storedKinds;

  final _downloads = <String, Future<File>>{};
  final _keeping = <String, Future<File?>>{};
  final _making = <String, Future<File?>>{};

  /// The heads being fetched for [keepHead], by the id of their attachment.
  final _heads = <String, Future<void>>{};

  /// Raised by [wipe] and [dispose], and counted per id by [remove]: work
  /// that started before - a download, a head, a thumbnail - and ends after
  /// does not put its files back in place, and what it wrote into the
  /// player's cache meanwhile goes ([_markOf], [_goneSince]).
  var _generation = 0;
  final _removals = <String, int>{};
  final _progress = <String, ValueNotifier<double?>>{};
  final _fetched = StreamController<String>.broadcast();
  final _thumbnails = StreamController<String>.broadcast();
  final _random = Random();

  /// What a file being written is named until it is whole: [trim] passes it by.
  static const _partMark = '.part';

  /// The folder of the player's cache, inside [root] so that what it keeps is
  /// counted, cleared and trimmed with the files. Its name cannot be an id:
  /// the core's ids have no dot at the start.
  static const _playerCacheFolder = '.stream';

  /// The folder of the links [playable] gives files under, inside [root] so
  /// that it goes with a wipe. It holds links only, which the walks of
  /// [trim] and [usage] pass by.
  static const _namedFolder = '.named';

  /// The folder of the copies made of files under their own names, to be
  /// opened, shared or saved by another app (`AttachmentActions`): inside
  /// [root] so that they are counted, trimmed and cleared with the files,
  /// and removed with their attachment.
  static const _copiesFolder = '.copies';

  /// Where a copy of the file of an attachment goes: a folder by its id.
  String get copiesPath => p.join(root, _copiesFolder);

  /// How long a copy made for another app is kept, whatever the period the
  /// user set for the cache: the file it was made of is still here, so it is
  /// space taken twice, and it is made again when asked for. Not shorter:
  /// nothing tells when the other app is done with it, and a letter may wait
  /// for hours with the file attached.
  static const copiesKeptFor = Duration(hours: 24);

  /// How long a file of a download not written to any more is kept before
  /// the cleanup takes it for one a run of the app left behind.
  static const partsKeptFor = Duration(hours: 1);

  /// The folder the share plugin keeps its own copies of shared files in on
  /// Android, beside [root] in the system's cache directory; it empties it
  /// only at the next share, so a wipe takes it too.
  static const _sharePluginFolder = 'share_plus';

  /// The most the player's cache keeps of files read in part, past which
  /// what was used longest ago goes. Bounded apart from the limits of the
  /// cache, which may be off: a file larger than it is never kept whole by
  /// playing, and is saved by a download as before.
  static const playerCacheMaxBytes = 256 * 1024 * 1024;

  /// The most that is fetched to fill the gaps of a file a player has read
  /// to its end ([keepStreamed]): a player passes by the bytes it has no use
  /// for - a few between two boxes of the file - and a file with a gap is
  /// never whole. More missing than this is a part the user skipped, which
  /// is not downloaded unasked.
  static const streamGapMaxBytes = 1024 * 1024;

  String get _playerCacheRoot => p.join(root, _playerCacheFolder);

  /// Whether the player's cache was opened, or not and to what end.
  Future<bool>? _playerCacheOpened;

  /// How many players read each id through the player's cache now
  /// ([playerCacheHeaders] to [releaseStreamed]): its copy there is not dropped
  /// under them, though the file is made.
  final _readers = <String, int>{};

  final _reading = ValueNotifier<bool>(false);

  /// Whether a player reads an attachment through the player's cache now:
  /// what is fetched ahead gives way to it where the network is paid for.
  ValueListenable<bool> get reading => _reading;

  /// The longest side of the frame a video's thumbnail is made from, as the
  /// frame read by a link was: the thumbnail is then made of it the way one
  /// of a picture is.
  static const _frameSide = 640;

  /// How often the share done of a file completed from the player's cache is
  /// read while it is fetched, for the progress of its download.
  static const _streamProgressEvery = Duration(milliseconds: 500);

  File _file(String id) => File(p.join(root, id));

  /// What [_goneSince] compares: taken when work on the files of [id] starts.
  (int, int) _markOf(String id) => (_generation, _removals[id] ?? 0);

  /// Whether the files of [id] were removed, or the cache wiped, since [mark]
  /// was taken.
  bool _goneSince(String id, (int, int) mark) => _markOf(id) != mark;

  File _thumbnail(String id) => File(p.join(root, '$id.thumb'));

  /// The mark of an attachment of which no thumbnail could be made: an empty
  /// file beside the others, so a picture the platform cannot read is not
  /// tried again at every message event or every build of its tile, and goes
  /// with the files of its id - removed with its message, by [trim] and at
  /// sign-out, after which it is tried once more.
  File _noThumbnail(String id) => File(p.join(root, '$id.nothumb'));

  /// The ids of the attachments whose files have just come whole onto the
  /// device by a download: a tile waiting to make its thumbnail of the file
  /// learns of it here, whoever asked for the file.
  Stream<String> get fetched => _fetched.stream;

  /// The ids of the attachments whose thumbnails have just come onto the
  /// device, the core's fetched or one made here: what shows a thumbnail it
  /// did not ask for itself learns of it here.
  Stream<String> get thumbnails => _thumbnails.stream;

  /// The file of the attachment [id] if it is on the device, else null. Its
  /// modification time is moved to now, the time it was last used, which
  /// [trim] goes by.
  File? file(String id) => _used(_file(id));

  /// The thumbnail of the attachment [id] if it is on the device, else null.
  File? thumbnail(String id) => _used(_thumbnail(id));

  /// The file of [attachment] as a player of the platform can open it, else
  /// null when it is not on the device: where the platform tells a format by
  /// the name, a link to the file that ends as the attachment's own name
  /// does, or as its type says; elsewhere, and where neither tells, the file
  /// itself.
  Future<File?> playable(MessageAttachment attachment) async {
    final file = this.file(attachment.id);
    if (file == null) return null;
    final extension = _extensionOf(attachment);
    return extension == null ? file : _named(file, attachment.id, extension);
  }

  static final _extension = RegExp(r'^[a-z0-9]{1,5}$');

  static String? _extensionOf(MessageAttachment attachment) {
    final ofName = p.extension(attachment.fileName ?? '').replaceFirst('.', '').toLowerCase();
    if (_extension.hasMatch(ofName)) return ofName;
    final type = attachment.contentType;
    final ofType = type == null ? null : extensionFromMime(type);
    if (ofType != null && ofType != 'bin') return ofType;
    return attachment.kind == AttachmentKind.video ? _videoExtension : null;
  }

  /// What a video is named by when nothing better is known: the containers
  /// of the videos a phone makes (MP4, QuickTime, 3GP) are one family, and
  /// the platform reads any of them under this name.
  static const _videoExtension = 'mp4';

  /// [file], the file of the attachment [id], through a link named with
  /// [extension] where the platform needs one ([_namesFilesForPlayers]). The
  /// link is relative, so it holds when the system moves the app's folders,
  /// and is not removed with the file: it is made anew when asked for, and a
  /// link left without its file is a few bytes that go with the next wipe.
  Future<File> _named(File file, String id, String extension) async {
    if (!_namesFilesForPlayers) return file;
    final link = Link(p.join(root, _namedFolder, '$id.$extension'));
    try {
      if (!await link.exists()) await link.create(p.join('..', id), recursive: true);
      return File(link.path);
    } on FileSystemException {
      return file;
    }
  }

  File? _used(File file) {
    if (!file.existsSync()) return null;
    try {
      file.setLastModifiedSync(clock.now());
    } on FileSystemException {
      // The file can still be shown; only its time of last use is off.
    }
    return file;
  }

  /// The share done of the running download of the file of [id], 0 to 1;
  /// null while none runs or its length is not known.
  ValueListenable<double?> progressOf(String id) => _progress.putIfAbsent(id, () => ValueNotifier(null));

  /// The file of the attachment [id], downloaded if it is not on the device.
  Future<File> fetchFile(String id) => _fetch(id, _file(id), thumbnail: false);

  /// The thumbnail of the attachment [id] of [kind] that came with none, made
  /// on this device: of a picture from its file when that is here (nothing is
  /// downloaded for it); of a video from its file when that is here, else from
  /// a frame cut from its head, fetched into the player's cache, where the
  /// player then starts from ([MediaHead]) - or, where the platform has no
  /// such cache, from a frame read by its link. Null when
  /// none can be made now - the file is not here, the kind has none, the
  /// platform could not read it before - and when the making fails. Made once
  /// for everyone who asks meanwhile. The core's own thumbnail, where there
  /// is one, is asked with [fetchThumbnail] instead.
  Future<File?> ownThumbnail(String id, AttachmentKind kind) {
    final made = thumbnail(id);
    if (made != null) return Future.value(made);
    if (_noThumbnail(id).existsSync()) return Future.value(null);
    return _making[id] ??= _makeThumbnail(id, kind).whenComplete(() {
      // A block, not an arrow: the future removed is this one, and a callback
      // that returns it would have it wait for itself.
      _making.remove(id);
    });
  }

  Future<File?> _makeThumbnail(String id, AttachmentKind kind) async {
    final mark = _markOf(id);
    final target = _thumbnail(id);
    // The maker writes JPEG and is told so by the name's extension.
    final part = File('${target.path}$_partMark${_random.nextInt(1 << 32)}.jpg');
    try {
      final File? made;
      switch (kind) {
        case AttachmentKind.image:
          final make = _pictureThumbnail;
          final source = _file(id);
          if (make == null || !source.existsSync()) return null;
          await target.parent.create(recursive: true);
          made = await make(source, part);
        case AttachmentKind.video:
          final file = _file(id);
          final fromFile = _videoFileThumbnail;
          if (fromFile != null && file.existsSync()) {
            await target.parent.create(recursive: true);
            made = await fromFile(await _named(file, id, _videoExtension), part);
            break;
          }
          if (_pictureThumbnail != null && await _openPlayerCache()) {
            await target.parent.create(recursive: true);
            made = await _thumbnailOfHead(id, part);
            break;
          }
          final make = _videoThumbnail;
          if (make == null) return null;
          final link = await linkOf(id);
          if (link == null) return null;
          await target.parent.create(recursive: true);
          made = await make(link, part);
        default:
          return null;
      }
      // Its message was deleted or the cache cleared meanwhile: neither the
      // thumbnail nor the mark is put back.
      if (_goneSince(id, mark)) return null;
      if (made == null) {
        await _noThumbnail(id).create(recursive: true);
        return null;
      }
      final thumbnail = await made.rename(target.path);
      if (!_thumbnails.isClosed) _thumbnails.add(id);
      return thumbnail;
    } catch (e) {
      // A passing failure - the link, the network - is tried again later.
      // The type alone: a failure to rename names the paths, whose file name is the id.
      _logger.fine('A thumbnail of an attachment was not made: ${e.runtimeType}');
      return null;
    } finally {
      if (await part.exists()) await part.delete();
      // The head fetched for the frame went on after its files were removed.
      if (_goneSince(id, mark)) await _forgetStreamed([id]);
    }
  }

  /// The thumbnail of the video [id] made into [part] of a frame cut from its
  /// head, which is fetched into the player's cache on the way and stays
  /// there: one fetch of the start of the file serves the thumbnail and the
  /// start of its player. Null when the content has no picture; throws on a
  /// failure that may pass. A link the core refuses is asked for again once.
  Future<File?> _thumbnailOfHead(String id, File part) async {
    final frame = File('${part.path}.frame.jpg');
    try {
      for (final fresh in const [false, true]) {
        final link = await linkOf(id, fresh: fresh);
        if (link == null) return null;
        try {
          await _fetchHead(id, link);
        } on Exception catch (e) {
          if (fresh || !_refusedLink(e)) rethrow;
          continue;
        }
        final taken = await _playerCache.picture(id, frame.path, link: link, maxSide: _frameSide);
        if (taken == null) return null;
        return await _pictureThumbnail!(frame, part);
      }
      return null;
    } finally {
      if (await frame.exists()) await frame.delete();
    }
  }

  /// Keeps the head of the content of [id] in the player's cache, so that a
  /// player of it starts from the device: for a file that needs no frame cut
  /// from its head, since the core has its thumbnail. Nothing where the file
  /// is on the device, or the platform's player has no such cache. What the
  /// cache holds of it already is not asked again, and everyone who asks
  /// meanwhile shares the one fetch. Throws on a failure that may pass.
  Future<void> keepHead(String id) {
    if (_file(id).existsSync()) return Future.value();
    return _heads[id] ??= _keepHead(id).whenComplete(() {
      // A block, not an arrow: see ownThumbnail.
      _heads.remove(id);
    });
  }

  Future<void> _keepHead(String id) async {
    if (!await _openPlayerCache()) return;
    final mark = _markOf(id);
    try {
      // A link the core refuses is asked for again once.
      for (final fresh in const [false, true]) {
        final link = await linkOf(id, fresh: fresh);
        if (link == null) return;
        try {
          return await _fetchHead(id, link);
        } on Exception catch (e) {
          if (fresh || !_refusedLink(e)) rethrow;
        }
      }
    } finally {
      // Its message was deleted or the cache cleared meanwhile: what the
      // fetch wrote after that goes too.
      if (_goneSince(id, mark)) await _forgetStreamed([id]);
    }
  }

  /// Whether [error] of a read of the player's cache by a link may be that
  /// the core refused the link: the platform fails a read so, and answers a
  /// range it could not fill with no error at all.
  static bool _refusedLink(Exception error) => error is PlatformException || error is MediaHeadRangeNotFilled;

  /// Fetches the head of the content of [id] into the player's cache by
  /// [link]: its index and its first seconds, by the fewest ranges.
  Future<void> _fetchHead(String id, Uri link) async {
    final start = await _playerCache.read(id, position: 0, length: MediaHead.probeBytes, link: link);
    final length = (await _playerCache.state(id)).length;
    if (start == null || length == null) throw StateError('The length of the content is not known');
    final ranges = await MediaHead.fetch(
      start: start,
      length: length,
      read: (position, count) => _playerCache.read(id, position: position, length: count, link: link),
      fill: (position, count) => _playerCache.fill(id, link, position: position, length: count),
    );
    final bytes = ranges.fold<int>(0, (sum, range) => sum + range.$2 - range.$1);
    _logger.fine('The head of an attachment was kept: $bytes bytes in ${ranges.length} ranges of $length');
  }

  /// The thumbnail of the attachment [id], downloaded if it is not on the device.
  Future<File> fetchThumbnail(String id) => _fetch('$id.thumb', _thumbnail(id), thumbnail: true, attachmentId: id);

  /// A link to the file of the attachment [id], for what reads it from the
  /// core as it goes - a player - and keeps nothing; null when the core gives
  /// none. It lives an hour: [fresh] asks the core again, for a link that was
  /// refused. It is the access itself and must never reach a log.
  Future<Uri?> linkOf(String id, {bool fresh = false}) async {
    final url = (await _links.of(id, fresh: fresh))?.url;
    return url == null ? null : Uri.tryParse(url);
  }

  /// The request headers with which a player reads the link of the
  /// attachment [id] through its own cache: what it reads is kept on the
  /// device under the id, whatever link it comes by, and becomes the file of
  /// the attachment once all of it is here ([keepStreamed]). Null when the
  /// platform's player has no such cache: it then reads the link as it comes
  /// and keeps nothing.
  ///
  /// A player that gets them reads [id] through the cache until it calls
  /// [releaseStreamed], once: meanwhile the cache's copy stays even when the
  /// file is made, so that a replay reads nothing from the core.
  Future<Map<String, String>?> playerCacheHeaders(String id) async {
    if (!await _openPlayerCache()) return null;
    _readers.update(id, (count) => count + 1, ifAbsent: () => 1);
    if (!_fetched.isClosed) _reading.value = true;
    return _playerCache.headersFor(id);
  }

  Future<bool> _openPlayerCache() =>
      _playerCacheOpened ??= _playerCache.open(_playerCacheRoot, maxBytes: playerCacheMaxBytes).catchError((Object e) {
        _logger.warning('The player cache of attachments did not open: ${e.runtimeType}');
        return false;
      });

  /// The player's cache may hold something: it was opened in this run, or
  /// its folder is left from another. While neither, it is not asked at all.
  bool get _playerCacheMayHold => _playerCacheOpened != null || Directory(_playerCacheRoot).existsSync();

  bool _isStreamed(String id) => (_readers[id] ?? 0) > 0;

  /// The file of the attachment [id], made from what a player has read of it
  /// through its cache ([playerCacheHeaders]) when that is all of it, and told on
  /// [fetched] like a download. The file when it is on the device already;
  /// null when the cache does not hold all of it.
  ///
  /// With [fillGaps] - the player has read to the end - what it passed by is
  /// fetched on the way, by its ranges, when that is no more than
  /// [streamGapMaxBytes]; else nothing is downloaded for it.
  Future<File?> keepStreamed(String id, {bool fillGaps = false}) {
    final target = _file(id);
    if (target.existsSync()) return Future.value(target);
    if (!_playerCacheMayHold) return Future.value(null);
    // A download of the file that runs already reads the same missing ranges
    // and ends in the same file.
    final download = _downloads[id];
    if (download != null) return download.then<File?>((file) => file, onError: (Object _) => null);
    final mark = _markOf(id);
    return _keeping[id] ??=
        _fromStream(id, target, missingMax: fillGaps ? streamGapMaxBytes : 0, track: false, mark: mark)
            .then((kept) {
              if (kept.file != null && !_fetched.isClosed) _fetched.add(id);
              return kept.file;
            })
            .whenComplete(() {
              // A block, not an arrow: see ownThumbnail.
              _keeping.remove(id);
            });
  }

  /// The file of [id] written from the player's cache into [target]: from
  /// what it holds alone when that is all of it, else - when no more than
  /// [missingMax] bytes are missing - with those read by their ranges from
  /// the link on the way, [track] telling the share done meanwhile. [held]
  /// says whether the cache held any of it. Nothing is put in place when the
  /// files of [id] went since [mark], and the cache's copy goes too.
  Future<({File? file, bool held})> _fromStream(
    String id,
    File target, {
    required int missingMax,
    required bool track,
    required (int, int) mark,
  }) async {
    if (!await _openPlayerCache()) return (file: null, held: false);
    final part = File('${target.path}$_partMark${_random.nextInt(1 << 32)}');
    var held = false;
    try {
      if (!await _playerCache.save(id, part.path)) {
        if (missingMax <= 0) return (file: null, held: false);
        final state = await _playerCache.state(id);
        final length = state.length;
        held = state.cached > 0;
        // Nothing kept is the same requests as a download, which writes the
        // file once instead of twice. Larger than the cache it would not be
        // kept whole while it is read.
        if (length == null || !held || length > playerCacheMaxBytes) return (file: null, held: held);
        if (length - state.cached > missingMax) return (file: null, held: held);
        if (!await _saveFetching(id, part, length: length, track: track)) return (file: null, held: held);
      }
      if (_goneSince(id, mark)) {
        await _forgetStreamed([id]);
        return (file: null, held: false);
      }
      return (file: await part.rename(target.path), held: true);
    } catch (e) {
      _logger.warning('What was played of an attachment was not kept: ${e.runtimeType}');
      return (file: null, held: held);
    } finally {
      if (await part.exists()) await part.delete();
    }
  }

  Future<bool> _saveFetching(String id, File part, {required int length, required bool track}) async {
    final progress = track ? _progress.putIfAbsent(id, () => ValueNotifier(null)) : null;
    final poll = progress == null
        ? null
        : Timer.periodic(_streamProgressEvery, (_) => unawaited(_showStreamProgress(id, length, progress)));
    try {
      // A link the core refuses is asked for again once, as for a download.
      for (final fresh in const [false, true]) {
        final link = await linkOf(id, fresh: fresh);
        if (link == null) return false;
        if (await _playerCache.save(id, part.path, link: link)) return true;
      }
      return false;
    } finally {
      poll?.cancel();
    }
  }

  Future<void> _showStreamProgress(String id, int length, ValueNotifier<double?> progress) async {
    try {
      final state = await _playerCache.state(id);
      // An answer that comes after the download ended would show it running.
      if (_fetched.isClosed || !_downloads.containsKey(id)) return;
      progress.value = (state.cached / length).clamp(0.0, 1.0);
    } catch (_) {
      // Only the progress shown is off.
    }
  }

  /// A player that asked [playerCacheHeaders] for the attachment [id] is done.
  /// When its file is on the device - kept now from what the player read
  /// ([keepStreamed], with its gaps filled when [readToEnd]: the player read
  /// to the end), or there before - and no other player reads it, what the
  /// player's cache holds of it goes: the file serves from now on, and the
  /// two copies are not kept side by side. A release with no reader counted
  /// does nothing.
  Future<void> releaseStreamed(String id, {bool readToEnd = false}) async {
    final count = _readers[id];
    if (count == null) return;
    if (count > 1) {
      _readers[id] = count - 1;
    } else {
      _readers.remove(id);
    }
    // A player may close after the repository was disposed, at sign-out.
    if (!_fetched.isClosed) _reading.value = _readers.isNotEmpty;
    final file = await keepStreamed(id, fillGaps: readToEnd);
    // Read after the await: a player may have opened it again meanwhile.
    if (file == null || _isStreamed(id) || !_playerCacheMayHold) return;
    await _forgetStreamed([id]);
  }

  /// Content the player's cache holds whole without its file - the run that
  /// read it ended before the file was made - becomes the file, from what is
  /// held and with no request or link, and the cache's copy goes. What a
  /// player reads now is left to it.
  Future<void> _keepWholeStreamed() async {
    if (!_playerCacheMayHold || !await _openPlayerCache()) return;
    final List<String> keys;
    try {
      keys = await _playerCache.complete();
    } catch (e) {
      _logger.warning('The player cache of attachments was not read: ${e.runtimeType}');
      return;
    }
    for (final key in keys) {
      // The keys are ids, which name files in this folder; another one was
      // not put there by this repository.
      if (key.isEmpty || key.startsWith('.') || p.basename(key) != key || _isStreamed(key)) continue;
      final file = await keepStreamed(key);
      // Read again: a player may have opened it while the file was written.
      if (file != null && !_isStreamed(key)) await _forgetStreamed([key]);
    }
  }

  Future<void> _forgetStreamed(Iterable<String> ids) async {
    try {
      if (await _openPlayerCache()) await _playerCache.forget(ids);
    } catch (e) {
      _logger.warning('The player cache of attachments was not emptied of some: ${e.runtimeType}');
    }
  }

  Future<File> _fetch(String key, File target, {required bool thumbnail, String? attachmentId}) {
    if (target.existsSync()) return Future.value(target);
    return _downloads[key] ??= _download(attachmentId ?? key, target, thumbnail: thumbnail)
        .then((file) {
          if (!thumbnail && !_fetched.isClosed) _fetched.add(key);
          if (thumbnail && attachmentId != null && !_thumbnails.isClosed) _thumbnails.add(attachmentId);
          return file;
        })
        .whenComplete(() {
          _downloads.remove(key);
          if (!thumbnail) _progress[key]?.value = null;
        });
  }

  Future<File> _download(String id, File target, {required bool thumbnail}) async {
    final mark = _markOf(id);
    // What a player has read of the file is not fetched again: the file is
    // written from the player's cache, and only what it lacks is read, by
    // its ranges. Where that fails the file is downloaded as a whole.
    var streamHeld = false;
    if (!thumbnail && _playerCacheMayHold) {
      final keeping = await _keeping[id];
      if (keeping != null) return keeping;
      final kept = await _fromStream(id, target, missingMax: playerCacheMaxBytes, track: true, mark: mark);
      final file = kept.file;
      if (file != null) {
        if (!_isStreamed(id)) await _forgetStreamed([id]);
        return file;
      }
      streamHeld = kept.held;
      if (_goneSince(id, mark)) throw const AttachmentGoneException();
    }
    // A link that is refused is asked for again once: it may have expired on
    // the way, or the access may have changed since it was given. The link may
    // be the core's own or one straight to its file store, and a store answers
    // an expired link with 403 or, as some do, with 400.
    for (final fresh in const [false, true]) {
      final link = await _links.of(id, fresh: fresh);
      final url = thumbnail ? link?.thumbnailUrl : link?.url;
      if (url == null) throw AttachmentDownloadException(id, null);

      final http.StreamedResponse response;
      try {
        response = await _client.send(http.Request('GET', Uri.parse(url))).timeout(_idleTimeout);
      } on http.ClientException catch (e, s) {
        Error.throwWithStackTrace(_withoutLink(e), s);
      }
      if (response.statusCode == HttpStatus.ok) {
        final file = await _write(id, response, target, track: !thumbnail, mark: mark);
        // The file serves from now on: the part a player read is not kept beside it.
        if (streamHeld && !_isStreamed(id)) await _forgetStreamed([id]);
        return file;
      }

      await response.stream.drain<void>();
      final refused = const {
        HttpStatus.badRequest,
        HttpStatus.unauthorized,
        HttpStatus.forbidden,
      }.contains(response.statusCode);
      if (!refused || fresh) throw AttachmentDownloadException(id, response.statusCode);
    }
    throw AttachmentDownloadException(id, null);
  }

  Future<File> _write(
    String id,
    http.StreamedResponse response,
    File target, {
    required bool track,
    required (int, int) mark,
  }) async {
    await target.parent.create(recursive: true);
    final part = File('${target.path}$_partMark${_random.nextInt(1 << 32)}');
    final total = response.contentLength;
    final progress = track ? _progress.putIfAbsent(id, () => ValueNotifier(null)) : null;
    var received = 0;

    final sink = part.openWrite();
    try {
      await for (final chunk in response.stream.timeout(_idleTimeout)) {
        sink.add(chunk);
        received += chunk.length;
        if (progress != null && total != null && total > 0) progress.value = received / total;
      }
      await sink.close();
      if (total != null && received != total) throw AttachmentDownloadException(id, response.statusCode);
      // Its message was deleted or the cache cleared while it came.
      if (_goneSince(id, mark)) throw const AttachmentGoneException();
      return await part.rename(target.path);
    } catch (e, s) {
      await sink.close().catchError((_) {});
      if (await part.exists()) await part.delete();
      final error = _withoutLink(e);
      // The type and the status alone: the exceptions name the id or the paths.
      final status = error is AttachmentDownloadException ? ' (${error.statusCode})' : '';
      _logger.warning('The download of an attachment broke off: ${error.runtimeType}$status');
      Error.throwWithStackTrace(error, s);
    }
  }

  /// [error] as it may be logged and passed on: the exception of an HTTP
  /// client names the address it was asked for, and the address of a link
  /// carries its token, which is the access itself.
  static Object _withoutLink(Object error) =>
      error is http.ClientException ? http.ClientException(error.message) : error;

  /// Takes [file] and [thumbnail] into the cache as those of the attachment
  /// [id]: the sender's own copies of what it has just sent, which then need
  /// no download.
  Future<void> adopt(String id, {File? file, File? thumbnail}) async {
    await Directory(root).create(recursive: true);
    if (file != null) await _move(file, _file(id));
    if (thumbnail != null) await _move(thumbnail, _thumbnail(id));
  }

  Future<void> _move(File from, File to) async {
    if (!await from.exists()) return;
    try {
      await from.rename(to.path);
    } on FileSystemException {
      // Another volume: the support and temporary directories need not share one.
      await from.copy(to.path);
      await from.delete();
    }
  }

  /// Removes what the device keeps of the attachments [ids]: their message
  /// was deleted.
  Future<void> remove(Iterable<String> ids) async {
    for (final id in ids) {
      _removals.update(id, (count) => count + 1, ifAbsent: () => 1);
    }
    if (_playerCacheMayHold) await _forgetStreamed(ids);
    for (final id in ids) {
      final copies = p.join(copiesPath, id);
      for (final FileSystemEntity entry in [
        _file(id),
        _thumbnail(id),
        _noThumbnail(id),
        // Removed whole, so only a folder inside that of the copies: an id
        // that is empty or names a way up must not take more with it.
        if (p.isWithin(copiesPath, copies)) Directory(copies),
      ]) {
        try {
          if (await entry.exists()) await entry.delete(recursive: true);
        } on FileSystemException catch (e) {
          _logger.warning('A cached file of an attachment was not removed: ${e.runtimeType}');
        }
      }
    }
  }

  /// How many bytes the cache holds now.
  Future<int> sizeBytes() => directorySizeBytes(Directory(root));

  /// What the cache holds now, by what the files are: every file under
  /// [root] is counted once, so the parts add up to [sizeBytes]. A file of an
  /// attachment is named by its id alone and is of the kind its message says;
  /// what a player kept of a file read in part is a part of its own, since no
  /// kind can be told of a piece; the rest - thumbnails, a file whose message
  /// the device no longer has, a copy made of a file for another app, the
  /// bookkeeping - is the last part.
  Future<AttachmentsCacheUsage> usage() async {
    final folder = Directory(root);
    if (!await folder.exists()) return AttachmentsCacheUsage.empty;

    final kinds = await _storedKinds?.call() ?? const <String, String>{};
    final bytes = <AttachmentsCachePart, int>{};
    await for (final entry in folder.list(recursive: true, followLinks: false)) {
      if (entry is! File) continue;
      // A file removed while the folder is walked counts for nothing.
      final size = await entry.length().catchError((Object _) => 0);
      final part = _partOf(entry.path, kinds);
      bytes[part] = (bytes[part] ?? 0) + size;
    }
    return AttachmentsCacheUsage(bytes);
  }

  AttachmentsCachePart _partOf(String path, Map<String, String> kinds) {
    if (p.isWithin(_playerCacheRoot, path)) {
      return _playerCache.isPiece(path) ? AttachmentsCachePart.partlyDownloaded : AttachmentsCachePart.other;
    }
    final kind = kinds[p.basename(path)];
    return kind == null ? AttachmentsCachePart.other : AttachmentsCachePart.of(AttachmentKind.of(kind));
  }

  /// Empties the cache: the user cleared it. What runs meanwhile puts
  /// nothing back.
  Future<void> wipe() async {
    _generation++;
    _removals.clear();
    await _wipe(root, _playerCache, mayHold: _playerCacheMayHold, open: _openPlayerCache);
  }

  /// Empties the cache kept in [root] where no repository of it is open: at
  /// sign-out, which comes after the session's repository was disposed, so
  /// that the player's cache is emptied through itself as [wipe] does, not
  /// its folder removed from under it.
  static Future<void> wipeFolder(String root, {PlayerCache playerCache = const PlayerCache()}) {
    final playerCacheRoot = p.join(root, _playerCacheFolder);
    return _wipe(
      root,
      playerCache,
      mayHold: Directory(playerCacheRoot).existsSync(),
      open: () => playerCache.open(playerCacheRoot, maxBytes: playerCacheMaxBytes),
    );
  }

  static Future<void> _wipe(
    String root,
    PlayerCache stream, {
    required bool mayHold,
    required Future<bool> Function() open,
  }) async {
    // The player's cache is emptied through itself and its folder is left to
    // it: removed from outside, the folder would take the cache's own
    // bookkeeping with it while the cache stays open, and what it kept after
    // that in this run would be lost at the next start.
    var streamCleared = false;
    if (mayHold) {
      try {
        if (await open()) {
          await stream.clear();
          streamCleared = true;
        }
      } catch (e) {
        _logger.warning('The player cache of attachments was not emptied: ${e.runtimeType}');
      }
    }
    final shared = Directory(p.join(p.dirname(root), _sharePluginFolder));
    try {
      if (await shared.exists()) await shared.delete(recursive: true);
    } on FileSystemException catch (e) {
      _logger.warning('The share plugin\'s copies of attachments were not removed: ${e.runtimeType}');
    }
    final folder = Directory(root);
    if (!await folder.exists()) return;
    if (!streamCleared) {
      await folder.delete(recursive: true);
      return;
    }
    await for (final entry in folder.list(followLinks: false)) {
      if (p.basename(entry.path) == _playerCacheFolder) continue;
      await entry.delete(recursive: true);
    }
  }

  /// Brings the cache within its two thresholds in one pass over its folder:
  /// what was not used for longer than [unusedFor] goes, and then, while what
  /// is left is over [maxBytes] (null: no limit), what was used longest ago.
  /// A file still being written is passed by. Returns how many files went.
  ///
  /// Before that, what the player's cache holds whole of an attachment whose
  /// file is not here becomes that file, with no request: the run that read
  /// it may have ended first. The cache is opened for it only when its folder
  /// is there.
  Future<int> trim({required Duration unusedFor, int? maxBytes}) async {
    // First what a player kept whole becomes its file: otherwise it would
    // wait for its video to be opened again, and be counted twice meanwhile.
    await _keepWholeStreamed();
    final folder = Directory(root);
    if (!await folder.exists()) return 0;
    final oldest = clock.now().subtract(unusedFor);

    final kept = <(File, FileStat)>[];
    var removed = await _trimCopies() + await _trimParts(folder);
    await for (final entry in _trimmable(folder)) {
      final FileStat stat;
      try {
        stat = await entry.stat();
      } on FileSystemException {
        continue;
      }
      if (stat.modified.isBefore(oldest)) {
        if (await _delete(entry)) removed++;
      } else {
        kept.add((entry, stat));
      }
    }

    if (maxBytes != null) {
      var total = kept.fold<int>(0, (sum, it) => sum + it.$2.size);
      kept.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final (file, stat) in kept) {
        if (total <= maxBytes) break;
        if (await _delete(file)) {
          removed++;
          total -= stat.size;
        }
      }
    }
    if (removed > 0) _logger.info('The cache of attachments was trimmed by $removed files');
    return removed;
  }

  /// Removes the files left half written: a download writes into a file of
  /// its own, named apart, and an app that ends in the middle of one leaves
  /// it, as large as it got, with nothing to find it by - the next download
  /// of the same file takes a new name. One not written to for [partsKeptFor]
  /// is nobody's: a download that goes on writes all the time, and one that
  /// stands still is ended long before. Answers how many went.
  Future<int> _trimParts(Directory folder) async {
    final oldest = clock.now().subtract(partsKeptFor);
    var removed = 0;
    await for (final entry in folder.list(followLinks: false)) {
      if (entry is! File || !p.basename(entry.path).contains(_partMark)) continue;
      try {
        if (!(await entry.stat()).modified.isBefore(oldest)) continue;
      } on FileSystemException {
        continue;
      }
      if (await _delete(entry)) removed++;
    }
    return removed;
  }

  /// Removes the copies made for other apps that are older than
  /// [copiesKeptFor], each with its folder. Answers how many folders went.
  Future<int> _trimCopies() async {
    final copies = Directory(copiesPath);
    if (!await copies.exists()) return 0;
    final oldest = clock.now().subtract(copiesKeptFor);
    var removed = 0;
    await for (final folder in copies.list(followLinks: false)) {
      if (folder is! Directory) continue;
      try {
        // By the newest file in it: a copy made again a minute ago keeps it.
        var fresh = false;
        await for (final entry in folder.list(followLinks: false)) {
          if (!(await entry.stat()).modified.isBefore(oldest)) fresh = true;
        }
        if (fresh) continue;
        await folder.delete(recursive: true);
        removed++;
      } on FileSystemException catch (e) {
        _logger.warning('A copy of an attachment was not removed: ${e.runtimeType}');
      }
    }
    return removed;
  }

  /// The files [trim] goes over by the user's period and size: those of the
  /// attachments, but not one still being written, and the pieces the
  /// player's cache keeps of files read in part, but not its bookkeeping. The
  /// player's cache finds a piece removed so when it next reaches it, and
  /// reads that part from the core again. The copies made for other apps have
  /// a period of their own ([_trimCopies]).
  Stream<File> _trimmable(Directory folder) async* {
    await for (final entry in folder.list(followLinks: false)) {
      if (entry is File && !p.basename(entry.path).contains(_partMark)) yield entry;
    }
    final stream = Directory(_playerCacheRoot);
    if (!await stream.exists()) return;
    await for (final entry in stream.list(recursive: true, followLinks: false)) {
      if (entry is File && _playerCache.isPiece(entry.path)) yield entry;
    }
  }

  Future<bool> _delete(File file) async {
    try {
      await file.delete();
      return true;
    } on FileSystemException catch (e) {
      _logger.warning('A cached file of an attachment was not removed: ${e.runtimeType}');
      return false;
    }
  }

  void dispose() {
    // What still runs - at sign-out the folder is wiped after this - puts
    // nothing back.
    _generation++;
    _reading.dispose();
    _fetched.close();
    _thumbnails.close();
    _client.close();
    for (final progress in _progress.values) {
      progress.dispose();
    }
    _progress.clear();
  }
}
