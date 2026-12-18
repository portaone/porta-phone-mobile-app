import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

import 'attachments_fetch_queue.dart';

final _logger = Logger('AttachmentsPreloadWorker');

/// Fetches the files of stored messages before the user opens them, and
/// keeps what the device holds of them in step with the messages. Only three
/// things are fetched ahead:
/// - the attachments of a new message, one sent within [newWithin] that is
///   stored now (by the events of the repositories of chats, SMS and groups);
/// - the attachments whose tiles are on screen in an open conversation
///   ([AttachmentsOnScreenRepository]);
/// - the attachments of the last [rowMessages] messages of each conversation
///   whose row is on screen in a list of conversations.
///
/// For each, through an [AttachmentsFetchQueue], newest message first: what
/// makes a conversation look whole - the core's thumbnail of a picture or a
/// video, the head of a video with none and the frame cut from it - whatever
/// the limit of the network; then the whole file while its size is known and
/// within the limit the user set for the network the device is on now
/// ([AttachmentsSettings]), except for a row on a network that may be paid
/// for: scrolling a list does not cost megabytes there. Whole files wait
/// while a player reads on such a network. What the network allows is
/// decided again as each job starts: a job asked for on Wi-Fi that starts on
/// another network ends without fetching what that network does not allow.
///
/// Nothing starts while the device has no network, and a job that failed
/// for the network is tried again once it is back ([AttachmentsFetchQueue]).
///
/// A contact's file, a few kilobytes needed for its name, is fetched for any
/// message stored. The files of attachments that are gone are removed, and
/// what waits of them is dropped; so is what waits of a tile or a row that
/// went off screen and was asked for nothing else.
///
/// What the user opens or looks at - a tile's own thumbnail, the viewer and
/// its player, Download and Share - is not asked here: it goes to the
/// repository at once.
///
/// Its start also brings the cache within its thresholds once
/// ([AttachmentsRepository.trim]). A failure is quiet: what is not fetched
/// now is fetched when it is shown or opened.
class AttachmentsPreloadWorker {
  AttachmentsPreloadWorker(
    this._chatsRepository,
    this._smsRepository,
    this._groupMmsRepository,
    this._attachments,
    this._onScreen, {
    required AttachmentsSettingsRepository settings,
    required ConnectivityService connectivity,
    DateTime Function() now = DateTime.now,
    Duration settle = AttachmentsFetchQueue.defaultSettle,
    Duration dwell = defaultDwell,
  }) : _settings = settings,
       _connectivity = connectivity,
       _now = now,
       _tilesDwell = DebounceMap(dwell),
       _rowsDwell = DebounceMap(dwell) {
    _queue = AttachmentsFetchQueue(
      holdWhole: _holdWhole,
      wholeSlots: _wholeSlots,
      offline: () => _offline,
      isNetworkFailure: _isNetworkFailure,
      settle: settle,
    );
  }

  final ChatsRepository _chatsRepository;
  final SmsRepository _smsRepository;
  final GroupMmsRepository _groupMmsRepository;
  final AttachmentsRepository _attachments;
  final AttachmentsOnScreenRepository _onScreen;
  final AttachmentsSettingsRepository _settings;
  final ConnectivityService _connectivity;
  final DateTime Function() _now;
  late final AttachmentsFetchQueue _queue;

  final List<StreamSubscription<Object>> _events = [];

  /// How recent a message stored now has to be to be new. A message that
  /// arrives into the running app was sent seconds ago; one older came with
  /// a sync - a page of history, a device back after a week offline - and is
  /// fetched once its tile or its conversation's row is on screen, rather
  /// than with a hundred others at once.
  static const newWithin = Duration(hours: 24);

  /// How long a tile or a row has to stay on screen before anything is
  /// fetched ahead for it. A scroll builds and drops everything it passes;
  /// what is gone again within this time was not looked at, and a fetch
  /// started for it could no longer be taken back.
  static const defaultDwell = Duration(milliseconds: 400);

  /// How many of the last messages of a conversation whose row is on screen
  /// are fetched ahead: what the conversation opens on.
  static const rowMessages = 5;

  /// How many whole files are fetched at a time: two on Wi-Fi, one on a
  /// network that may be paid for, so that a file the user opens meanwhile
  /// still finds the link free enough.
  static const wholeSlotsUnmetered = 2;
  static const wholeSlotsMetered = 1;

  /// The attachments asked for because their message was new: they stay in
  /// the queue when what is on screen changes.
  final _new = <String>{};

  /// What is on screen as last told, and the attachments each row asked for.
  var _shown = AttachmentsOnScreen.empty;
  final _ofRows = <ConversationOnScreen, Set<String>>{};

  /// The tiles and the rows that came on screen and have not stayed for
  /// [defaultDwell] yet.
  final DebounceMap<String> _tilesDwell;
  final DebounceMap<ConversationOnScreen> _rowsDwell;

  /// Whether the networks in use are taken for Wi-Fi, which the larger limit
  /// is for: Wi-Fi or a wired network among them. Anything else - the mobile
  /// network, a VPN alone, a kind the platform does not name - takes the
  /// stricter limit, since it may be paid for by the megabyte.
  static bool isUnmetered(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.wifi) || results.contains(ConnectivityResult.ethernet);

  bool get _unmetered => isUnmetered(_connectivity.currentConnectivityResults);

  bool get _offline => _connectivity.currentConnectivityResults.every((result) => result == ConnectivityResult.none);

  /// Whether [error] may be of the network rather than of the file: a job
  /// that failed so is tried again. The device that has just lost its
  /// network makes any failure one.
  bool _isNetworkFailure(Object error) =>
      _offline ||
      error is _NoNetwork ||
      error is SocketException ||
      error is http.ClientException ||
      error is TimeoutException ||
      error is HttpException ||
      error is TlsException;

  bool _holdWhole() => !_unmetered && _attachments.reading.value;

  int _wholeSlots() => _unmetered ? wholeSlotsUnmetered : wholeSlotsMetered;

  void _resume() => _queue.resume();

  void init() {
    _events.add(
      _chatsRepository.eventBus.listen((event) {
        switch (event) {
          case ChatMessageUpdate(:final message):
            _stored(message.attachments, message.createdAt);
          case ChatAttachmentsRemove(:final attachmentIds):
            _remove(attachmentIds);
          default:
        }
      }),
    );
    _events.add(
      _smsRepository.eventBus.listen((event) {
        switch (event) {
          case SmsMessageUpdate(:final message):
            _stored(message.attachments, message.createdAt);
          case SmsAttachmentsRemove(:final attachmentIds):
            _remove(attachmentIds);
          default:
        }
      }),
    );
    _events.add(
      _groupMmsRepository.eventBus.listen((event) {
        switch (event) {
          case GroupMmsMessageUpdate(:final message):
            _stored(message.attachments, message.createdAt);
          case GroupMmsAttachmentsRemove(:final attachmentIds):
            _remove(attachmentIds);
          default:
        }
      }),
    );
    _events.add(_onScreen.getStateAndListen().listen(_onScreenChanged));
    _events.add(_connectivity.connectivityResultsStream.listen((_) => _resume()));
    _attachments.reading.addListener(_resume);
    unawaited(_trim());
  }

  void dispose() {
    for (final events in _events) {
      events.cancel();
    }
    _events.clear();
    _attachments.reading.removeListener(_resume);
    _tilesDwell.dispose();
    _rowsDwell.dispose();
    _queue.dispose();
  }

  void _stored(List<MessageAttachment> attachments, DateTime sentAt) {
    for (final attachment in attachments) {
      if (attachment.status == AttachmentStatus.ready && attachment.kind == AttachmentKind.contact) {
        unawaited(
          _queue.add(attachment.id, AttachmentFetchClass.look, sentAt, () => _attachments.fetchFile(attachment.id)),
        );
      }
    }
    if (sentAt.isBefore(_now().subtract(newWithin))) return;
    _new.addAll(attachments.map((a) => a.id));
    _fetch(attachments, sentAt, fromRow: false);
  }

  void _remove(List<String> attachmentIds) {
    _queue.drop(attachmentIds);
    _new.removeAll(attachmentIds);
    unawaited(_attachments.remove(attachmentIds));
  }

  void _onScreenChanged(AttachmentsOnScreen now) {
    final before = _shown;
    _shown = now;

    for (final MapEntry(key: id, value: shown) in now.attachments.entries) {
      if (before.attachments[id] != shown) _tilesDwell.schedule(id, () => _tileStayed(id));
    }
    for (final conversation in now.conversations) {
      if (!before.conversations.contains(conversation)) {
        _rowsDwell.schedule(conversation, () => _rowStayed(conversation));
      }
    }
    for (final id in before.attachments.keys) {
      if (!now.attachments.containsKey(id)) _tilesDwell.cancel(id);
    }
    for (final conversation in before.conversations) {
      if (!now.conversations.contains(conversation)) _rowsDwell.cancel(conversation);
    }

    final gone = <String>{
      for (final id in before.attachments.keys)
        if (!now.attachments.containsKey(id)) id,
      for (final conversation in before.conversations)
        if (!now.conversations.contains(conversation)) ...?_ofRows.remove(conversation),
    };
    // What waits only for what went off screen goes: a fast scroll leaves
    // nothing of what it passed by in the queue.
    final stillWanted = {...now.attachments.keys, ..._new, for (final ids in _ofRows.values) ...ids};
    _queue.drop(gone.difference(stillWanted));
  }

  void _tileStayed(String id) {
    final shown = _shown.attachments[id];
    if (shown != null) _fetch([shown.attachment], shown.sentAt, fromRow: false);
  }

  void _rowStayed(ConversationOnScreen conversation) {
    if (_shown.conversations.contains(conversation)) unawaited(_rowShown(conversation));
  }

  Future<void> _rowShown(ConversationOnScreen conversation) async {
    final List<(List<MessageAttachment>, DateTime)> messages;
    try {
      messages = await _lastMessages(conversation);
    } catch (e) {
      _logger.fine('The last messages of a conversation were not read: ${e.runtimeType}');
      return;
    }
    // The row may have gone meanwhile.
    if (!_shown.conversations.contains(conversation)) return;
    _ofRows[conversation] = {
      for (final (attachments, _) in messages)
        for (final attachment in attachments) attachment.id,
    };
    for (final (attachments, sentAt) in messages) {
      _fetch(attachments, sentAt, fromRow: true);
    }
  }

  Future<List<(List<MessageAttachment>, DateTime)>> _lastMessages(ConversationOnScreen conversation) async =>
      switch (conversation.kind) {
        ConversationKind.chat => [
          for (final m in await _chatsRepository.getMessageHistory(conversation.id, limit: rowMessages))
            (m.attachments, m.createdAt),
        ],
        ConversationKind.sms => [
          for (final m in await _smsRepository.getMessageHistory(conversation.id, limit: rowMessages))
            (m.attachments, m.createdAt),
        ],
        ConversationKind.groupMms => [
          for (final m in await _groupMmsRepository.getMessageHistory(conversation.id, limit: rowMessages))
            (m.attachments, m.createdAt),
        ],
      };

  /// Asks for what [attachments] of a message sent at [sentAt] need; [fromRow]
  /// when a row of a list of conversations asked.
  void _fetch(List<MessageAttachment> attachments, DateTime sentAt, {required bool fromRow}) {
    for (final attachment in attachments) {
      if (attachment.status != AttachmentStatus.ready) continue;
      final id = attachment.id;
      // Each fetch answers from the device when the file is there, and one
      // that runs already is shared: nothing is downloaded twice.
      final look = _lookOf(attachment);
      if (look != null) unawaited(_queue.add(id, AttachmentFetchClass.look, sentAt, look));
      if (attachment.kind == AttachmentKind.contact) continue;
      if (_wholeAllowed(attachment, fromRow: fromRow)) {
        unawaited(_queue.add(id, AttachmentFetchClass.whole, sentAt, () => _whole(attachment, fromRow: fromRow)));
      }
    }
  }

  /// Whether the whole file of [attachment] may be fetched ahead on the
  /// network the device is on now: its size is known and within the limit
  /// the user set for that network, and a row does not ask on a network that
  /// may be paid for.
  bool _wholeAllowed(MessageAttachment attachment, {required bool fromRow}) {
    final unmetered = _unmetered;
    if (fromRow && !unmetered) return false;
    final limit = _settings.getAttachmentsSettings().downloadLimitBytes(unmetered: unmetered);
    final size = attachment.size;
    return limit > 0 && size != null && size <= limit;
  }

  /// The job of the whole file of [attachment], which asks the rule again as
  /// it starts: it waited in the queue, and the network may have changed.
  Future<void> _whole(MessageAttachment attachment, {required bool fromRow}) async {
    if (!_wholeAllowed(attachment, fromRow: fromRow)) return;
    await _attachments.fetchFile(attachment.id);
    await _ownThumbnail(attachment);
  }

  /// What makes [attachment] look whole, when there is anything to fetch for
  /// it: the core's thumbnail; for a video with none, its head and the frame
  /// cut from it; for a picture with none whose file is here, a thumbnail of
  /// it; a contact's file.
  ///
  /// A video the core has a thumbnail of - one sent by this app, which makes
  /// it - needs no frame and so would get no head, and start from the network
  /// where a video with none starts from the device. On Wi-Fi it is given its
  /// head too; on a network that may be paid for it is not: there the head of
  /// a video with no thumbnail buys its picture, and this one would buy only
  /// a quicker start.
  Future<Object?> Function()? _lookOf(MessageAttachment attachment) {
    final id = attachment.id;
    if (attachment.kind == AttachmentKind.contact) return () => _attachments.fetchFile(id);
    if (attachment.hasThumbnail) {
      if (attachment.kind != AttachmentKind.video) return () => _attachments.fetchThumbnail(id);
      return () => _thumbnailAndHead(id);
    }
    if (attachment.kind == AttachmentKind.video) return () => _ownThumbnail(attachment);
    if (attachment.kind == AttachmentKind.image && _attachments.file(id) != null) {
      return () => _ownThumbnail(attachment);
    }
    return null;
  }

  /// The core's thumbnail of the video [id], and on Wi-Fi its head: decided
  /// as the job runs, not when it was asked for, since the network may have
  /// changed while it waited.
  Future<void> _thumbnailAndHead(String id) async {
    await _attachments.fetchThumbnail(id);
    if (_unmetered) await _attachments.keepHead(id);
  }

  /// Asks for the device's own thumbnail where the core gave none; for a
  /// picture whose file is not here it does nothing until the file comes.
  Future<void> _ownThumbnail(MessageAttachment attachment) async {
    if (attachment.hasThumbnail) return;
    if (attachment.kind != AttachmentKind.image && attachment.kind != AttachmentKind.video) return;
    final made = await _attachments.ownThumbnail(attachment.id, attachment.kind);
    // The repository answers a failure that may pass with no thumbnail; one
    // that came as the network went is tried again when it is back.
    if (made == null && _offline) throw const _NoNetwork();
  }

  Future<void> _trim() async {
    final settings = _settings.getAttachmentsSettings();
    try {
      await _attachments.trim(unusedFor: settings.keepFor, maxBytes: settings.cacheLimitBytes);
    } catch (e) {
      _logger.fine('The cache of attachments was not trimmed: ${e.runtimeType}');
    }
  }
}

/// A job ended with nothing as the device lost its network.
class _NoNetwork implements Exception {
  const _NoNetwork();
}
