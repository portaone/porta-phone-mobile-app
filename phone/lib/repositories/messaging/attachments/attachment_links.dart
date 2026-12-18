import 'dart:async';

/// A short-lived link to the file and the thumbnail of one attachment.
class AttachmentLinkInfo {
  const AttachmentLinkInfo({required this.url, required this.thumbnailUrl, required this.expiresAt});

  /// Null when the attachment has no file.
  final String? url;

  /// Null when it has no thumbnail.
  final String? thumbnailUrl;
  final DateTime expiresAt;
}

/// Asks the core for links to attachments, by id.
typedef AttachmentLinksRequest = Future<Map<String, AttachmentLinkInfo>> Function(List<String> ids);

/// The links to attachments, asked for right before use.
///
/// A link lives an hour and is never stored: answers are kept in memory until
/// they are about to expire. Ids asked for within the same moment - the
/// thumbnails of a page of messages - go to the core as one request. A link is
/// never logged: the token in its query is the access itself.
class AttachmentLinks {
  AttachmentLinks(this._request, {DateTime Function() now = DateTime.now}) : _now = now;

  /// How long before its end a link is no longer handed out: a download
  /// started with it should not find it expired on the way.
  static const expiryMargin = Duration(minutes: 2);

  /// How long ids are collected for one request.
  static const batchWindow = Duration(milliseconds: 20);

  /// The most ids the core takes in one request.
  static const maxBatch = 100;

  final AttachmentLinksRequest _request;
  final DateTime Function() _now;

  final _known = <String, AttachmentLinkInfo>{};
  final _wanted = <String>{};
  Future<void>? _batch;

  /// The link of the attachment [id], or null when the core gives none: the
  /// user may not read it, or it is gone. [fresh] asks the core again whatever
  /// is kept, for a link a download found refused.
  Future<AttachmentLinkInfo?> of(String id, {bool fresh = false}) async {
    if (fresh) _known.remove(id);
    final known = _known[id];
    if (known != null && known.expiresAt.isAfter(_now().add(expiryMargin))) return known;

    _wanted.add(id);
    await (_batch ??= _askSoon());
    return _known[id];
  }

  Future<void> _askSoon() async {
    await Future<void>.delayed(batchWindow);
    final ids = _wanted.toList();
    _wanted.clear();
    _batch = null;

    for (var start = 0; start < ids.length; start += maxBatch) {
      final end = start + maxBatch > ids.length ? ids.length : start + maxBatch;
      _known.addAll(await _request(ids.sublist(start, end)));
    }
  }

  /// Forgets every link: the user signed out.
  void clear() => _known.clear();
}
