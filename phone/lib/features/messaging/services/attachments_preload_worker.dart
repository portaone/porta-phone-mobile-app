import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:clock/clock.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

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
/// Every fetch ahead goes through [WhenReachable]: one that fails for the
/// network while the core cannot be reached - no network, a network with no
/// way out, a core that restarts - waits there for the core and is made
/// again, with no try of its job spent. Nothing starts while the core is
/// known to be out of reach ([AttachmentsFetchQueue]).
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
    this._attachmentsRepository,
    this._attachmentsOnScreenRepository,
    this._attachmentsSettingsRepository,
    this._connectivityService,
    this._core, {
    Duration settle = defaultSettle,
    Duration dwell = defaultDwell,
  }) : _tilesDwell = DebounceMap(dwell),
       _rowsDwell = DebounceMap(dwell) {
    _queue = AttachmentsFetchQueue(
      holdWhole: _holdWhole,
      wholeSlots: _wholeSlots,
      offline: () => _outOfReach,
      isNetworkFailure: _isNetworkFailure,
      settle: settle,
    );
  }

  final ChatsRepository _chatsRepository;
  final SmsRepository _smsRepository;
  final GroupMmsRepository _groupMmsRepository;
  final AttachmentsRepository _attachmentsRepository;
  final AttachmentsOnScreenRepository _attachmentsOnScreenRepository;
  final AttachmentsSettingsRepository _attachmentsSettingsRepository;

  /// Tells the kind of the network the device is on, for the limit that holds.
  final ConnectivityService _connectivityService;

  /// Whether the core can be reached, and where a fetch waits while it cannot.
  final WhenReachable _core;
  late final AttachmentsFetchQueue _queue;

  final List<StreamSubscription<Object>> _events = [];

  /// How recent a message stored now has to be to be new. A message that
  /// arrives into the running app was sent seconds ago; one older came with
  /// a sync - a page of history, a device back after a week offline - and is
  /// fetched once its tile or its conversation's row is on screen, rather
  /// than with a hundred others at once.
  static const newWithin = Duration(hours: 24);

  /// How long a burst of asks is let settle before the first fetch starts,
  /// so that it is sorted, newest message first, and not served in the order
  /// it came.
  static const defaultSettle = Duration(milliseconds: 300);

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

  bool get _unmetered => isUnmetered(_connectivityService.currentConnectivityResults);

  /// Whether the core did not answer when it was last asked: nothing is
  /// begun then. With no network at all it is so as soon as the system says
  /// the network changed, at no cost of a request.
  bool get _outOfReach => !_core.reachable.value;

  /// [fetch] as the queue runs it: through [_core], so that a failure for
  /// the network with the core out of reach is a wait, not a try.
  Future<Object?> Function() _ahead(Future<Object?> Function() fetch) =>
      () => _core.run(fetch, isConnectionFailure: _isNetworkFailure);

  /// Whether [error] may be of the network rather than of the file: a job
  /// that failed so is tried again. The device that has just lost its
  /// network makes any failure one. A request with no answer in time counts
  /// too: the tries of a job are few, so a server that never answers cannot
  /// keep it going.
  bool _isNetworkFailure(Object error) =>
      _outOfReach || error is _NoNetwork || error is TimeoutException || isConnectionFailure(error);

  bool _holdWhole() => !_unmetered && _attachmentsRepository.reading.value;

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
    _events.add(_attachmentsOnScreenRepository.getStateAndListen().listen(_onScreenChanged));
    _events.add(_connectivityService.connectivityResultsStream.listen((_) => _resume()));
    _core.reachable.addListener(_resume);
    _attachmentsRepository.reading.addListener(_resume);
  }

  void dispose() {
    for (final events in _events) {
      events.cancel();
    }
    _events.clear();
    _attachmentsRepository.reading.removeListener(_resume);
    _core.reachable.removeListener(_resume);
    _tilesDwell.dispose();
    _rowsDwell.dispose();
    _queue.dispose();
  }

  void _stored(List<MessageAttachment> attachments, DateTime sentAt) {
    for (final attachment in attachments) {
      if (attachment.status == AttachmentStatus.ready && attachment.kind == AttachmentKind.contact) {
        unawaited(
          _queue.add(
            attachment.id,
            AttachmentFetchClass.look,
            sentAt,
            _ahead(() => _attachmentsRepository.fetchFile(attachment.id)),
          ),
        );
      }
    }
    if (sentAt.isBefore(clock.now().subtract(newWithin))) return;
    _new.addAll(attachments.map((a) => a.id));
    _fetch(attachments, sentAt, fromRow: false);
  }

  void _remove(List<String> attachmentIds) {
    _queue.drop(attachmentIds);
    _new.removeAll(attachmentIds);
    unawaited(_attachmentsRepository.remove(attachmentIds));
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
      if (look != null) unawaited(_queue.add(id, AttachmentFetchClass.look, sentAt, _ahead(look)));
      if (attachment.kind == AttachmentKind.contact) continue;
      if (_wholeAllowed(attachment, fromRow: fromRow)) {
        unawaited(
          _queue.add(id, AttachmentFetchClass.whole, sentAt, _ahead(() => _whole(attachment, fromRow: fromRow))),
        );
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
    final limit = _attachmentsSettingsRepository.getAttachmentsSettings().downloadLimitBytes(unmetered: unmetered);
    final size = attachment.size;
    return limit > 0 && size != null && size <= limit;
  }

  /// The job of the whole file of [attachment], which asks the rule again as
  /// it starts: it waited in the queue, and the network may have changed.
  Future<void> _whole(MessageAttachment attachment, {required bool fromRow}) async {
    if (!_wholeAllowed(attachment, fromRow: fromRow)) return;
    await _attachmentsRepository.fetchFile(attachment.id);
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
    if (attachment.kind == AttachmentKind.contact) return () => _attachmentsRepository.fetchFile(id);
    if (attachment.hasThumbnail) {
      if (attachment.kind != AttachmentKind.video) return () => _attachmentsRepository.fetchThumbnail(id);
      return () => _thumbnailAndHead(id);
    }
    if (attachment.kind == AttachmentKind.video) return () => _ownThumbnail(attachment);
    if (attachment.kind == AttachmentKind.image && _attachmentsRepository.file(id) != null) {
      return () => _ownThumbnail(attachment);
    }
    return null;
  }

  /// The core's thumbnail of the video [id], and on Wi-Fi its head: decided
  /// as the job runs, not when it was asked for, since the network may have
  /// changed while it waited.
  Future<void> _thumbnailAndHead(String id) async {
    await _attachmentsRepository.fetchThumbnail(id);
    if (_unmetered) await _attachmentsRepository.keepHead(id);
  }

  /// Asks for the device's own thumbnail where the core gave none; for a
  /// picture whose file is not here it does nothing until the file comes.
  Future<void> _ownThumbnail(MessageAttachment attachment) async {
    if (attachment.hasThumbnail) return;
    if (attachment.kind != AttachmentKind.image && attachment.kind != AttachmentKind.video) return;
    final made = await _attachmentsRepository.ownThumbnail(attachment.id, attachment.kind);
    // The repository answers a failure that may pass with no thumbnail; one
    // that came as the network went is tried again when it is back.
    if (made == null && _outOfReach) throw const _NoNetwork();
  }
}

/// A job ended with nothing as the device lost its network.
class _NoNetwork implements Exception {
  const _NoNetwork();
}

/// What a fetch ahead is for, in the order the queue serves them.
@visibleForTesting
enum AttachmentFetchClass {
  /// What makes a conversation look whole: the core's thumbnails, the head
  /// of a video with none (from which its frame is cut), a contact's file. A
  /// few kilobytes each, a megabyte at most.
  look,

  /// A whole file, within the limit the user set for the network.
  whole,
}

/// The order of what the device fetches ahead, before anyone looks at it.
///
/// What the user looks at - a player's reads, a file opened, a thumbnail on
/// screen - never comes here: it is asked of the repository at once, and the
/// queue only keeps its own fetches few, so that it gives way.
///
/// Of what waits here:
/// - [AttachmentFetchClass.look] goes first, [lookSlots] at a time;
/// - [AttachmentFetchClass.whole] starts only while nothing of the first
///   class waits or runs, as many at a time as [wholeSlots] says, and none
///   while [holdWhole] says so (something plays on a network paid for);
/// - in each class, the newest message first. A burst of events - a sync
///   storing a page of history - is let settle for [settle] before the first
///   start, so that it is sorted rather than served in the order it came.
///
/// One entry per id and class: a second ask while it waits keeps the newer
/// time, while it runs is let be - the repository shares a fetch that runs.
/// [drop] takes out what waits of messages that are gone. A job's failure is
/// quiet: what is not fetched now is fetched when it is shown or opened.
///
/// While the device has no network ([offline]) nothing starts: a backlog
/// would otherwise start and fail job after job in seconds. A job that fails
/// for the network ([isNetworkFailure]) is put back to wait, up to
/// [maxAttempts] tries in all. A job that holds its slot longer than
/// [slotTimeout] - a fetch that stalled with no error - gives the slot back;
/// the fetch itself goes on, shared by the repository with whoever asks.
///
/// A part of [AttachmentsPreloadWorker], which alone makes and uses it; open
/// to tests so that its order and its slots are tested without the worker.
@visibleForTesting
class AttachmentsFetchQueue {
  AttachmentsFetchQueue({
    required bool Function() holdWhole,
    required int Function() wholeSlots,
    required this.settle,
    bool Function() offline = _never,
    bool Function(Object error) isNetworkFailure = _none,
    this.lookSlots = defaultLookSlots,
    this.slotTimeout = defaultSlotTimeout,
  }) : _holdWhole = holdWhole,
       _wholeSlots = wholeSlots,
       _offline = offline,
       _isNetworkFailure = isNetworkFailure;

  static bool _never() => false;

  static bool _none(Object error) => false;

  /// How many fetches that make a conversation look whole run at a time: a
  /// thumbnail is a few kilobytes and a head a megabyte at most, so a few
  /// together fill a conversation quickly without taking the whole link.
  static const defaultLookSlots = 3;

  /// How long a job may hold its slot. A download that gets no bytes fails
  /// on its own long before; this is for what the app cannot see stall - a
  /// call into the platform's player - and is long enough for a whole file
  /// within the limits on a slow network.
  static const defaultSlotTimeout = Duration(minutes: 10);

  /// How many times in all a job that fails for the network is tried.
  static const maxAttempts = 3;

  final int lookSlots;
  final Duration settle;
  final Duration slotTimeout;
  final bool Function() _holdWhole;
  final int Function() _wholeSlots;
  final bool Function() _offline;
  final bool Function(Object error) _isNetworkFailure;

  final _waiting = <String, _Entry>{};
  final _running = <String, _Entry>{};
  var _order = 0;
  Timer? _settling;
  final _deadlines = <Timer>{};
  var _disposed = false;

  /// The ids waiting in [kind], in the order they would start.
  List<String> waiting(AttachmentFetchClass kind) =>
      (_waiting.values.where((entry) => entry.kind == kind).toList()..sort(_newestFirst)).map((e) => e.id).toList();

  /// The ids running in [kind].
  Iterable<String> running(AttachmentFetchClass kind) =>
      _running.values.where((entry) => entry.kind == kind).map((entry) => entry.id);

  /// Asks for [fetch] of the attachment [id] of a message sent at [sentAt].
  /// Completes when the fetch is done, failed or dropped - for whoever waits
  /// to show what it brings, never with an error.
  Future<void> add(String id, AttachmentFetchClass kind, DateTime sentAt, Future<Object?> Function() fetch) {
    if (_disposed) return Future.value();
    final key = _keyOf(id, kind);
    final running = _running[key];
    if (running != null) return running.done.future;
    final known = _waiting[key];
    if (known != null) {
      if (sentAt.isAfter(known.sentAt)) _waiting[key] = known.copyWith(sentAt: sentAt, fetch: fetch);
      return known.done.future;
    }
    final entry = _Entry(id: id, kind: kind, sentAt: sentAt, order: _order++, fetch: fetch, done: Completer<void>());
    _waiting[key] = entry;
    _schedule();
    return entry.done.future;
  }

  /// Takes out what waits of the attachments [ids]; what runs ends as it will,
  /// and is not put back when it fails.
  void drop(Iterable<String> ids) {
    final gone = ids.toSet();
    _waiting.removeWhere((_, entry) {
      if (!gone.contains(entry.id)) return false;
      entry.finish();
      return true;
    });
    for (final entry in _running.values) {
      if (gone.contains(entry.id)) entry.dropped = true;
    }
  }

  /// Looks again at what may start: something that held them has changed -
  /// a player closed, the network came back or became Wi-Fi.
  void resume() => _pump();

  void dispose() {
    _disposed = true;
    _settling?.cancel();
    for (final deadline in _deadlines) {
      deadline.cancel();
    }
    _deadlines.clear();
    for (final entry in _waiting.values) {
      entry.finish();
    }
    _waiting.clear();
  }

  void _schedule() {
    if (_settling != null) return;
    if (settle == Duration.zero) {
      _pump();
      return;
    }
    _settling = Timer(settle, () {
      _settling = null;
      _pump();
    });
  }

  void _pump() {
    if (_disposed) return;
    while (true) {
      final next = _next();
      if (next == null) return;
      _start(next);
    }
  }

  _Entry? _next() {
    if (_offline()) return null;
    final looks = _waiting.values.where((entry) => entry.kind == AttachmentFetchClass.look).toList();
    final runningLooks = _running.values.where((entry) => entry.kind == AttachmentFetchClass.look).length;
    if (looks.isNotEmpty) {
      if (runningLooks >= lookSlots) return null;
      return (looks..sort(_newestFirst)).first;
    }
    // Whole files give way to everything that makes a conversation look whole.
    if (runningLooks > 0 || _holdWhole()) return null;
    final wholes = _waiting.values.where((entry) => entry.kind == AttachmentFetchClass.whole).toList();
    if (wholes.isEmpty) return null;
    final runningWholes = _running.length - runningLooks;
    if (runningWholes >= _wholeSlots()) return null;
    return (wholes..sort(_newestFirst)).first;
  }

  void _start(_Entry entry) {
    final key = _keyOf(entry.id, entry.kind);
    _waiting.remove(key);
    _running[key] = entry;
    // Counts only: an id is the key of the player's cache and is kept out of logs.
    _logger.fine(
      'A fetch ahead started (${entry.kind.name}): ${running(entry.kind).length} of its class running, '
      '${_waiting.length} waiting',
    );
    Future<Object?> fetch;
    try {
      fetch = entry.fetch();
    } catch (e) {
      fetch = Future.error(e);
    }
    // The slot is given back once: when the job ends, or when it has held
    // the slot too long, whichever comes first.
    var held = true;
    bool release() {
      if (!held) return false;
      held = false;
      if (identical(_running[key], entry)) _running.remove(key);
      return true;
    }

    late final Timer deadline;
    deadline = Timer(slotTimeout, () {
      _deadlines.remove(deadline);
      if (!release()) return;
      _logger.fine('A fetch ahead held its slot too long (${entry.kind.name}); it goes on without it');
      entry.finish();
      _pump();
    });
    _deadlines.add(deadline);
    unawaited(
      fetch.then<void>(
        (_) {
          deadline.cancel();
          _deadlines.remove(deadline);
          if (release()) entry.finish();
          _pump();
        },
        onError: (Object e) {
          deadline.cancel();
          _deadlines.remove(deadline);
          if (!release()) return;
          final again = !_disposed && !entry.dropped && entry.attempts < maxAttempts && _isNetworkFailure(e);
          _logger.fine('A file was not fetched ahead: ${e.runtimeType}${again ? ', tried again later' : ''}');
          if (again && !_waiting.containsKey(key)) {
            _waiting[key] = entry.again();
          } else {
            entry.finish();
          }
          _pump();
        },
      ),
    );
  }

  static int _newestFirst(_Entry a, _Entry b) {
    final byTime = b.sentAt.compareTo(a.sentAt);
    return byTime != 0 ? byTime : a.order.compareTo(b.order);
  }

  static String _keyOf(String id, AttachmentFetchClass kind) => '${kind.index}:$id';
}

class _Entry {
  _Entry({
    required this.id,
    required this.kind,
    required this.sentAt,
    required this.order,
    required this.fetch,
    required this.done,
    this.attempts = 1,
  });

  final String id;
  final AttachmentFetchClass kind;
  final DateTime sentAt;
  final int order;
  final Future<Object?> Function() fetch;
  final Completer<void> done;

  /// Which try of the job this is, counting from 1.
  final int attempts;

  /// Its message went while it ran: it is not put back.
  bool dropped = false;

  void finish() {
    if (!done.isCompleted) done.complete();
  }

  _Entry copyWith({required DateTime sentAt, required Future<Object?> Function() fetch}) =>
      _Entry(id: id, kind: kind, sentAt: sentAt, order: order, fetch: fetch, done: done, attempts: attempts);

  /// The same job, to be tried once more.
  _Entry again() =>
      _Entry(id: id, kind: kind, sentAt: sentAt, order: order, fetch: fetch, done: done, attempts: attempts + 1);
}
