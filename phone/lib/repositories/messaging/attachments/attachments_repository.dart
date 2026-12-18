import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'package:api/api.dart' as api;

import 'attachment_links.dart';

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

/// The files and thumbnails of the attachments of stored messages, by the
/// core's id of the attachment: asked from here, a file comes from the device
/// when it is there and from the core when it is not.
///
/// A file is downloaded by a short-lived link ([AttachmentLinks]) and kept in
/// a folder under the temporary directory. Whether a file is on the device is
/// the file itself, never a row of the database: the OS may empty that
/// folder. A download is written under another name and renamed when it is
/// whole, so a file that is there is complete. One download runs per file at
/// a time, shared by everyone who asks for it.
class AttachmentsRepository {
  AttachmentsRepository({
    required api.WebtritApiClient apiClient,
    required String token,
    required this.root,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client() {
    _links = AttachmentLinks((ids) async {
      final links = await apiClient.getAttachmentLinks(token, ids);
      return {
        for (final link in links)
          link.id: AttachmentLinkInfo(url: link.url, thumbnailUrl: link.thumbnailUrl, expiresAt: link.expiresAt),
      };
    });
  }

  /// With the links given, for a test that stands in for the core.
  @visibleForTesting
  AttachmentsRepository.withLinks(this.root, AttachmentLinks links, {http.Client? httpClient})
    : _client = httpClient ?? http.Client() {
    _links = links;
  }

  /// The folder the files are kept in.
  final String root;
  late final AttachmentLinks _links;
  final http.Client _client;

  final _downloads = <String, Future<File>>{};
  final _progress = <String, ValueNotifier<double?>>{};
  final _random = Random();

  File _file(String id) => File(p.join(root, id));

  File _thumbnail(String id) => File(p.join(root, '$id.thumb'));

  /// The file of the attachment [id] if it is on the device, else null. Its
  /// modification time is moved to now: that is when it was last used, which
  /// the cleanup goes by.
  File? file(String id) => _used(_file(id));

  /// The thumbnail of the attachment [id] if it is on the device, else null.
  File? thumbnail(String id) => _used(_thumbnail(id));

  File? _used(File file) {
    if (!file.existsSync()) return null;
    try {
      file.setLastModifiedSync(DateTime.now());
    } on FileSystemException {
      // The file can still be shown; only its turn in the cleanup is off.
    }
    return file;
  }

  /// The share done of the running download of the file of [id], 0 to 1;
  /// null while none runs or its length is not known.
  ValueListenable<double?> progressOf(String id) => _progress.putIfAbsent(id, () => ValueNotifier(null));

  /// The file of the attachment [id], downloaded if it is not on the device.
  Future<File> fetchFile(String id) => _fetch(id, _file(id), thumbnail: false);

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

  Future<File> _fetch(String key, File target, {required bool thumbnail, String? attachmentId}) {
    if (target.existsSync()) return Future.value(target);
    return _downloads[key] ??= _download(attachmentId ?? key, target, thumbnail: thumbnail).whenComplete(() {
      _downloads.remove(key);
      if (!thumbnail) _progress[key]?.value = null;
    });
  }

  Future<File> _download(String id, File target, {required bool thumbnail}) async {
    // A link the core refuses is asked for again once: it may have expired on
    // the way, or the access may have changed since it was given.
    for (final fresh in const [false, true]) {
      final link = await _links.of(id, fresh: fresh);
      final url = thumbnail ? link?.thumbnailUrl : link?.url;
      if (url == null) throw AttachmentDownloadException(id, null);

      final http.StreamedResponse response;
      try {
        response = await _client.send(http.Request('GET', Uri.parse(url)));
      } on http.ClientException catch (e, s) {
        Error.throwWithStackTrace(_withoutLink(e), s);
      }
      if (response.statusCode == HttpStatus.ok) return _write(id, response, target, track: !thumbnail);

      await response.stream.drain<void>();
      final refused = response.statusCode == HttpStatus.unauthorized || response.statusCode == HttpStatus.forbidden;
      if (!refused || fresh) throw AttachmentDownloadException(id, response.statusCode);
    }
    throw AttachmentDownloadException(id, null);
  }

  Future<File> _write(String id, http.StreamedResponse response, File target, {required bool track}) async {
    await target.parent.create(recursive: true);
    final part = File('${target.path}.part${_random.nextInt(1 << 32)}');
    final total = response.contentLength;
    final progress = track ? _progress.putIfAbsent(id, () => ValueNotifier(null)) : null;
    var received = 0;

    final sink = part.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (progress != null && total != null && total > 0) progress.value = received / total;
      }
      await sink.close();
      if (total != null && received != total) throw AttachmentDownloadException(id, response.statusCode);
      return await part.rename(target.path);
    } catch (e, s) {
      await sink.close().catchError((_) {});
      if (await part.exists()) await part.delete();
      final error = _withoutLink(e);
      _logger.warning('The download of an attachment broke off: $error');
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
      for (final file in [_file(id), _thumbnail(id)]) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException catch (e) {
          _logger.warning('A cached file of an attachment was not removed', e);
        }
      }
    }
  }

  /// Empties the cache: the user signed out.
  Future<void> wipe() async {
    final folder = Directory(root);
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  void dispose() {
    _client.close();
    for (final progress in _progress.values) {
      progress.dispose();
    }
    _progress.clear();
  }
}
