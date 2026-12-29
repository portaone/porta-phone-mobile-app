import 'dart:async';

import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import 'package:app_database/app_database.dart';

import 'package:api/api.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

abstract class VoicemailRepository implements Refreshable {
  /// Fetches voicemails from the remote server and updates the local database.
  ///
  /// If [localeCode] is provided, it will be used to localize the request.
  /// This method does not return the fetched data directly. Instead, updates are
  /// reflected in [watchVoicemails].
  ///
  /// Additionally, any existing cached voicemails are immediately emitted to the stream,
  /// triggering all active [watchVoicemails] listeners before the remote fetch completes.
  /// Concurrent callers share one completion after all required writes. A failed
  /// attempt preserves its original error and stack even if cache fallback fails.
  /// Once the feature is known to be unavailable, later calls need no remote work.
  Future<void> fetchVoicemails({String? localeCode});

  /// Removes a voicemail with the specified [messageId] from both the remote server and the local database.
  ///
  /// If [localeCode] is provided, it will be used in the API request.
  /// Throws an error if the deletion fails on the remote server.
  Future<void> removeVoicemail(String messageId, {String? localeCode});

  /// Removes every voicemail in the local database from the remote server and,
  /// as each remote deletion succeeds, from the local database.
  ///
  /// Same contract as [removeMultipleVoicemails]: a message the server rejects
  /// stays, the rest go, and the first rejection is rethrown at the end, while
  /// a failure that is not about one message stops the loop at once.
  Future<void> removeAllVoicemails();

  /// Updates the seen status of the voicemail with the given [messageId].
  ///
  /// The new [seen] value will be sent to the remote server and applied to the local database.
  /// If [localeCode] is provided, it will be used for the API request.
  Future<void> updateVoicemailSeenStatus(String messageId, bool seen, {String? localeCode});

  /// Keeps the voicemail with the given [messageId], or stops keeping it.
  ///
  /// Independent of the seen flag in both directions: keeping a message does
  /// not mark it read, and reading one does not stop it being kept. Unsaving is
  /// this same call with [saved] false rather than an operation of its own.
  Future<void> updateVoicemailSavedStatus(String messageId, bool saved, {String? localeCode});

  /// Reads the text of a message the mailbox has one for
  /// ([Voicemail.isTranscriptionUnread]).
  ///
  /// A request for that one message, so it is for a message somebody is looking
  /// at and not for the whole list. The text is stored with the message and
  /// reaches [watchVoicemails]; it is also returned, for a message in the trash,
  /// which is not stored. Null when the backend turned out to have none.
  Future<String?> fetchVoicemailTranscription(String messageId, {String? localeCode});

  /// Watches the count of unread voicemails in the local database.
  ///
  /// Emits a new value whenever the underlying data changes.
  Stream<int> watchUnreadVoicemailsCount();

  /// Watches the list of voicemails from the local database.
  ///
  /// Emits updates whenever the voicemail list changes.
  /// If the repository is disabled, an empty stream is returned.
  Stream<List<Voicemail>> watchVoicemails();

  /// Removes the voicemails with the given [messagesIds], each from the remote
  /// server first and from the local database only once the server confirmed.
  ///
  /// The loop is resumable over messages the server itself rejected: such a
  /// message keeps its local row and the loop carries on, so a retry repeats
  /// only what is left, and the first rejection is rethrown once the loop is
  /// done so that a caller learns the list is not what it asked for.
  ///
  /// Anything that is not the server deciding about one message ends the loop
  /// at once - a dead session, voicemail switched off, a request that never
  /// arrived - because it will hold for every message left.
  Future<void> removeMultipleVoicemails(List<String> messagesIds);

  /// Puts a trashed voicemail back where it was.
  ///
  /// The message left the stored list when it was trashed, so a successful
  /// restore refreshes rather than trying to rebuild it from nothing.
  ///
  /// A message that is not in the trash - including one that was never there -
  /// is reported as not found. That is worth treating as "already restored"
  /// rather than as a failure.
  Future<void> restoreVoicemail(String messageId, {String? localeCode});

  /// Deletes a voicemail for good, wherever it currently is.
  ///
  /// This and emptying the trash are the only things that free the space a
  /// message occupies in the mailbox; moving one to the trash does not.
  Future<void> removeVoicemailPermanently(String messageId, {String? localeCode});

  /// The messages currently in the trash, newest first.
  ///
  /// Fetched on demand and never stored. The trash is a recovery screen rather
  /// than a list anyone lives in, nothing about it can be done offline, and it
  /// is the list most likely to be changed from somewhere else - so a copy of
  /// it would mostly be a wrong one. What this returns is for the screen that
  /// asked; it does not reach [watchVoicemails].
  Future<List<Voicemail>> fetchTrashedVoicemails({String? localeCode});

  /// Puts several trashed messages back at once.
  ///
  /// Same policy as [removeMultipleVoicemails]: one the server refuses does
  /// not stop the rest, and the first refusal is what the caller is told about.
  Future<void> restoreMultipleVoicemails(List<String> messagesIds);

  /// Deletes several messages for good at once, wherever they are.
  Future<void> removeMultipleVoicemailsPermanently(List<String> messagesIds);

  /// Passes a voicemail on to another user of the same backend, and answers
  /// with the id it now has in the RECIPIENT's list.
  ///
  /// Nothing local changes: the copy lands in their mailbox, not this one, and
  /// the original is untouched. The recipient is not notified either - it shows
  /// up the next time they look.
  ///
  /// [toUserId] is a user id as the contacts endpoint reports it, not a phone
  /// number; the backend checks it against that endpoint and refuses anything
  /// it does not know.
  Future<String> forwardVoicemail(String messageId, {required String toUserId, String? localeCode});

  /// Deletes everything in the trash for good.
  ///
  /// Resumable on the backend's side: whatever it managed to delete stays
  /// deleted, so a retry repeats only what is left.
  Future<void> emptyVoicemailTrash({String? localeCode});

  /// Returns `false` once the server has responded with [VoicemailNotConfiguredException]
  /// or [EndpointNotSupportedException], indicating that voicemail is permanently
  /// unavailable for this session.
  bool get isFeatureSupported;
}

final _logger = Logger('VoicemailRepository');

class VoicemailRepositoryImpl
    with DialogInfoDriftMapper, PresenceInfoDriftMapper, ContactsDriftMapper, VoicemailMapper
    implements VoicemailRepository {
  /// [trashSupported] is not a display concern and has no default on purpose.
  /// A plain delete means the trash on every backend that has one, so a caller
  /// that cannot show a trash has to say so here - otherwise the messages it
  /// deletes go on occupying the mailbox with nothing able to reach them.
  VoicemailRepositoryImpl({
    required WebtritApiClient webtritApiClient,
    required String token,
    required AppDatabase appDatabase,
    required bool trashSupported,
  }) : _webtritApiClient = webtritApiClient,
       _token = token,
       _appDatabase = appDatabase,
       _trashSupported = trashSupported {
    _initialize();
  }

  final WebtritApiClient _webtritApiClient;
  final String _token;
  final AppDatabase _appDatabase;
  final bool _trashSupported;

  // If the repository is disabled, the stream controller is not initialized.
  // In such cases, subscribers will receive an empty stream instead.
  StreamController<List<Voicemail>>? _updatesController;
  StreamSubscription? _databaseSubscription;

  // Fetch callers and mutations awaiting a fetch observe the same outcome on
  // every path, without a separately completed coordination future.
  Future<void>? _fetching;
  bool _featureSupported = true;

  // The texts being read, by message: the two screens of voicemail may show
  // the same message, and one request answers both.
  final _transcriptionReads = <String, Future<String?>>{};

  // The messages whose text could not be read, for the next read of the mailbox
  // that goes through: see [_readFailedTranscriptions].
  final _failedTranscriptions = <String>{};
  bool _readingFailedTranscriptions = false;

  @override
  bool get isFeatureSupported => _featureSupported;

  @override
  bool get isActive => _featureSupported;

  void _initialize() {
    _updatesController = StreamController<List<Voicemail>>.broadcast(onListen: _onListen, onCancel: _onCancel);

    // The eager fetch has no awaiting owner. Its error is already logged, and a
    // rejected session is reported by the API client; ignoring this detached observation does not change
    // the shared future's failure for polling or UI callers joining the fetch.
    fetchVoicemails().ignore();
  }

  void _onListen() {
    _databaseSubscription = _appDatabase.voicemailDao.watchVoicemailsWithContacts().listen((dataList) {
      final items = dataList.map(_voicemailFromDriftWithContact).toList();
      _updatesController?.add(items);
    });
  }

  void _onCancel() {
    _databaseSubscription?.cancel();
  }

  @override
  Future<void> fetchVoicemails({String? localeCode}) {
    final fetching = _fetching;
    if (fetching != null) return fetching;
    if (!_featureSupported) return Future.value();

    return _fetching = _fetchVoicemails(localeCode: localeCode).whenComplete(() => _fetching = null);
  }

  Future<void> _fetchVoicemails({String? localeCode}) async {
    try {
      /// Do not emit unknown status to show updating state, because it leads to UI flicker on SettingsScreen
      /// especially on android if user checks status bar and app changes its lifecycle from innactive to resumed (WT-1424)
      ///
      /// Add separate event if needed
      await _emitCachedVoicemails();

      final remoteItems = await _webtritApiClient.getUserVoicemailList(_token, locale: localeCode);

      for (final item in remoteItems.items) {
        await _appDatabase.voicemailDao.insertOrUpdateVoicemail(
          voicemailToDrift(item, _webtritApiClient.getVoicemailAttachmentUrl(item.id)),
        );
      }

      // Only once every message above was stored, so the listing is known to be
      // complete: whatever is still here and was not in it is gone from the
      // mailbox. That is how a message deleted from another device stops
      // showing, and since a trashed message leaves this listing entirely, it
      // is also how one thrown away elsewhere does.
      //
      // The position matters as much as the call. A failure anywhere above
      // leaves the loop through the catch below without reaching this line, so
      // a refresh that only half happened never decides that the rest is gone.
      await _appDatabase.voicemailDao.deleteVoicemailsNotIn(remoteItems.items.map((item) => item.id));

      // Not waited for: the mailbox is read, and changes to it wait for that.
      unawaited(_readFailedTranscriptions());
    } catch (e, st) {
      final isExpected = e is VoicemailNotConfiguredException || e is EndpointNotSupportedException;
      _logger.warning('Failed to fetch voicemails', e, isExpected ? null : st);
      if (isExpected) _featureSupported = false;

      // Cache fallback is for presentation, not evidence of a successful cycle.
      // A secondary read failure must not replace the original refresh failure.
      try {
        await _emitCachedVoicemails();
      } catch (cacheError, cacheStack) {
        _logger.warning('Failed to emit cached voicemails after refresh failure', cacheError, cacheStack);
      }

      rethrow;
    }
  }

  /// Retrieves local voicemails and pushes them to the stream controller.
  Future<void> _emitCachedVoicemails() async {
    final dataList = await _appDatabase.voicemailDao.getVoicemailsWithContacts();
    final items = dataList.map(_voicemailFromDriftWithContact).toList();

    if (items.isNotEmpty) {
      _updatesController?.add(items);
    }
  }

  /// Removes a specific voicemail from both the remote server and the local database.
  ///
  /// If a [fetchVoicemails] operation is currently active, this method waits for it to complete
  /// before proceeding, ensuring no concurrent modifications to the same data set.
  ///
  /// The voicemail is first deleted from the remote server. If that succeeds,
  /// it is then removed from the local database.
  ///
  /// Throws an error if the remote deletion fails. The local record remains untouched in that case.
  ///
  /// [messageId] – the ID of the voicemail to remove.
  /// [localeCode] – optional locale code for the API request.
  @override
  Future<void> removeVoicemail(String messageId, {String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    await _webtritApiClient.deleteUserVoicemail(
      _token,
      messageId,
      // Where there is a trash the message goes there and stays reachable.
      // Where there is not, the deletion has to be final: a message left in
      // a trash this build offers no way into is one nobody can get back to
      // and nobody can empty.
      permanent: !_trashSupported,
      locale: localeCode,
      options: RequestOptions.withNoRetries(),
    );

    await _appDatabase.voicemailDao.deleteVoicemailById(messageId);
  }

  @override
  Future<void> removeAllVoicemails() async {
    if (_fetching != null) {
      await _fetching;
    }

    final allVoicemails = await _appDatabase.voicemailDao.getAllVoicemails();
    await _applyToEach(allVoicemails.map((voicemail) => voicemail.id), removeVoicemail);
  }

  /// Updates the `seen` status of a voicemail, ensuring consistency with any ongoing fetch operation.
  ///
  /// If [fetchVoicemails] is currently in progress, this method waits for it to complete
  /// before proceeding. This guarantees sequential consistency and avoids conflicts
  /// between reading/updating local voicemail state during synchronization.
  ///
  /// The update is applied optimistically to the local database first, and then propagated
  /// to the remote server. If the remote update fails, the local change is reverted to the
  /// value the message had before the call, and the failure is rethrown.
  ///
  /// The remote call is awaited, and sent without retries: the revert is only possible
  /// while its outcome is still known here, and a caller that reports the failure needs it
  /// to arrive as the result of this future rather than as an unhandled error somewhere
  /// later.
  ///
  /// The revert restores the value read before the optimistic write. A refresh that lands
  /// inside that window can write the mailbox's own value and have it undone; the flag is
  /// a boolean, so there is nothing in the row itself to tell the two writers apart, and
  /// the next refresh settles it.
  ///
  /// [messageId] – the ID of the voicemail to update.
  /// [seen] – the new seen status to apply.
  /// [localeCode] – optional locale code for the API request.
  @override
  Future<void> updateVoicemailSeenStatus(String messageId, bool seen, {String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    final previous = await _appDatabase.voicemailDao.getVoicemailById(messageId);
    if (previous == null) return;

    final before = VoicemailDataCompanion(id: Value(previous.id), seen: Value(previous.seen));
    final after = VoicemailDataCompanion(id: Value(previous.id), seen: Value(seen));
    await _appDatabase.voicemailDao.updateVoicemail(after);

    try {
      await _webtritApiClient.updateUserVoicemail(
        _token,
        messageId,
        seen: seen,
        locale: localeCode,
        // Same policy as the delete beside it: someone is waiting on the screen
        // for this flag to settle, and the default three retries a second apart
        // would hold the tile in its optimistic state for most of half a minute
        // before admitting the mailbox never took the change.
        options: RequestOptions.withNoRetries(),
      );
    } catch (e) {
      await _appDatabase.voicemailDao.updateVoicemail(before);
      rethrow;
    }
  }

  @override
  Future<String?> fetchVoicemailTranscription(String messageId, {String? localeCode}) =>
      _transcriptionReads[messageId] ??= _readTranscription(messageId, localeCode: localeCode).whenComplete(() {
        // A block, not an expression: the removed value is this very future,
        // and returned it would be waited for.
        _transcriptionReads.remove(messageId);
      });

  Future<String?> _readTranscription(
    String messageId, {
    String? localeCode,
    RequestOptions options = const RequestOptions(),
  }) async {
    final UserVoicemail details;
    try {
      details = await _webtritApiClient.getUserVoicemail(_token, messageId, locale: localeCode, options: options);
    } catch (_) {
      _failedTranscriptions.add(messageId);
      rethrow;
    }
    _failedTranscriptions.remove(messageId);

    final transcription = details.transcription;
    if (transcription == null) return null;

    // Writes nothing for a message that is in the trash or has left the
    // mailbox since: there is no row of it.
    await _appDatabase.voicemailDao.updateVoicemail(
      VoicemailDataCompanion(id: Value(messageId), transcription: Value(transcription)),
    );

    return transcription;
  }

  /// Reads the texts that could not be read before, now that the backend
  /// answers again. Without it a list opened offline would go on showing its
  /// messages as if they had no text.
  ///
  /// One at a time and one try each: nobody is waiting, and the next read of
  /// the mailbox comes back to what is left. A message of the trash is dropped,
  /// it is not stored and the screen asks for its text itself.
  Future<void> _readFailedTranscriptions() async {
    if (_readingFailedTranscriptions) return;

    _readingFailedTranscriptions = true;
    try {
      for (final messageId in _failedTranscriptions.toList()) {
        final stored = await _appDatabase.voicemailDao.getVoicemailById(messageId);
        if (stored == null || !stored.transcriptionAvailable || stored.transcription != null) {
          _failedTranscriptions.remove(messageId);
          continue;
        }

        try {
          await (_transcriptionReads[messageId] ??=
              _readTranscription(messageId, options: RequestOptions.withNoRetries()).whenComplete(() {
                _transcriptionReads.remove(messageId);
              }));
        } on RequestFailure catch (e) {
          _logger.fine('Still no text of voicemail $messageId: $e');
        }
      }
    } catch (e, s) {
      // The connection is gone again, so the rest would fail the same way.
      _logger.fine('Stopped reading the texts of voicemails', e, s);
    } finally {
      _readingFailedTranscriptions = false;
    }
  }

  @override
  Future<void> restoreVoicemail(String messageId, {String? localeCode}) =>
      _restoreVoicemails([messageId], localeCode: localeCode);

  /// Reads the mailbox after something was restored into it.
  ///
  /// The row went when the message was trashed, and what comes back carries
  /// more than a restore answers with, so the mailbox is asked again rather
  /// than the row guessed at.
  ///
  /// A failure here is the refresh's own and is not thrown: the restore
  /// happened, and reporting it as a failed restore would be telling the
  /// caller the opposite of what the backend did. What is left is a list that
  /// is behind, which the next read puts right and reports for itself.
  Future<void> _rereadAfterRestore({String? localeCode}) async {
    // A read already under way cannot be the one to end on: polling does not
    // wait for a restore, so it may have listed the mailbox before the last
    // message came back, and joining it would leave that message out. It is
    // waited out and a read started after the restores is made instead. How it
    // ended is its own callers' to hear, not this one's.
    try {
      await _fetching;
    } catch (_) {}

    try {
      await fetchVoicemails(localeCode: localeCode);
    } catch (e, s) {
      _logger.warning('Restored but could not re-read the mailbox', e, s);
    }
  }

  @override
  Future<void> removeVoicemailPermanently(String messageId, {String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    await _webtritApiClient.deleteUserVoicemail(
      _token,
      messageId,
      permanent: true,
      locale: localeCode,
      options: RequestOptions.withNoRetries(),
    );

    await _appDatabase.voicemailDao.deleteVoicemailById(messageId);
  }

  @override
  Future<List<Voicemail>> fetchTrashedVoicemails({String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    final response = await _webtritApiClient.getUserVoicemailList(
      _token,
      folder: VoicemailFolder.trash,
      locale: localeCode,
    );

    final trashed = <Voicemail>[];
    for (final item in response.items) {
      final row = voicemailToDrift(item, _webtritApiClient.getVoicemailAttachmentUrl(item.id));

      trashed.add(voicemailFromDrift(row, await _contactOf(row.sender)));
    }

    return trashed;
  }

  /// The address book's card for a number, null when it has none.
  ///
  /// A trashed message is not in the stored list - it left on its way to the
  /// trash - so the contact join that names the inbox cannot reach it, and the
  /// number is resolved one message at a time instead. The lookup is the same
  /// exact-number match that join uses, and the card is built from the same
  /// row and the same numbers, so a message reads the same on either side of
  /// the trash.
  Future<Contact?> _contactOf(String sender) async {
    // A message listed without a sender has nobody to look up.
    if (sender.isEmpty) return null;

    final contact = await _appDatabase.contactsDao.getContactByPhoneNumber(sender);
    return contact != null ? contactFromDrift(contact.contact, phones: contact.phones) : null;
  }

  @override
  Future<String> forwardVoicemail(String messageId, {required String toUserId, String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    return await _webtritApiClient.forwardUserVoicemail(
      _token,
      messageId,
      toUserId: toUserId,
      // One key per deliberate forward. The client retries a request that
      // failed below HTTP, and a forward that timed out may well have been
      // delivered, so without a key a flaky network turns one message into
      // several; with it the retry answers with the original result.
      idempotencyKey: const Uuid().v4(),
      locale: localeCode,
    );
  }

  @override
  Future<void> emptyVoicemailTrash({String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    await _webtritApiClient.emptyUserVoicemailTrash(
      _token,
      locale: localeCode,
      options: RequestOptions.withNoRetries(),
    );

    // Nothing local to do: what the trash held had already left the stored
    // list on its way there.
  }

  /// Keeps a voicemail, or stops keeping it, the same way the seen flag is set.
  ///
  /// The two are separate flags on the backend, set by separate calls, so this
  /// sends `saved` alone and leaves `seen` untouched.
  ///
  /// A message the mailbox cannot hold the flag for reports no `saved` at all,
  /// and a caller is expected not to offer the control there; asking anyway is
  /// left to the backend to refuse rather than guessed at here, since the local
  /// row only says what the last refresh reported.
  @override
  Future<void> updateVoicemailSavedStatus(String messageId, bool saved, {String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    final previous = await _appDatabase.voicemailDao.getVoicemailById(messageId);
    if (previous == null) return;

    final before = VoicemailDataCompanion(id: Value(previous.id), saved: Value(previous.saved));
    final after = VoicemailDataCompanion(id: Value(previous.id), saved: Value(saved));
    await _appDatabase.voicemailDao.updateVoicemail(after);

    try {
      await _webtritApiClient.updateUserVoicemail(
        _token,
        messageId,
        saved: saved,
        locale: localeCode,
        options: RequestOptions.withNoRetries(),
      );
    } catch (_) {
      await _appDatabase.voicemailDao.updateVoicemail(before);
      rethrow;
    }
  }

  /// Watches the number of voicemails that are currently marked as unread.
  ///
  /// Emits a new value whenever a voicemail is added, removed, or has its seen
  /// flag changed.
  ///
  /// Counted in the database rather than derived from [watchVoicemails]: that
  /// list carries the contact each voicemail resolves to, so a caller holding
  /// it open for the whole session - the unread counter behind a badge does -
  /// would have the contact join re-run for it on every contacts write. The
  /// two agree because a voicemail's read status is exactly its `seen` flag.
  @override
  Stream<int> watchUnreadVoicemailsCount() {
    return _appDatabase.voicemailDao.watchUnreadVoicemailsCount();
  }

  /// Watches the list of voicemails currently stored in the local database.
  ///
  /// Emits the full list of [Voicemail] objects whenever:
  /// - the database content changes (insert/update/delete),
  /// - or the repository pushes cached/remote updates.
  ///
  /// If the repository is disabled (e.g. due to feature flag or configuration),
  /// returns an empty stream that never emits values.
  ///
  /// Returns a broadcast [Stream<List<Voicemail>>], or an empty stream if disabled.
  @override
  Stream<List<Voicemail>> watchVoicemails() {
    return _updatesController?.stream ?? const Stream.empty();
  }

  Voicemail _voicemailFromDriftWithContact(VoicemailWithContact data, {ReadStatus? readStatus}) {
    final contact = data.contact;

    return voicemailFromDrift(
      data.voicemail,
      contact != null ? contactFromDrift(contact, phones: data.contactPhones) : null,
      readStatus: readStatus,
    );
  }

  @override
  Future<void> refresh() {
    return fetchVoicemails();
  }

  @override
  Future<void> removeMultipleVoicemails(List<String> messagesIds) async {
    if (_fetching != null) {
      await _fetching;
    }

    await _applyToEach(messagesIds, removeVoicemail);
  }

  @override
  Future<void> restoreMultipleVoicemails(List<String> messagesIds) => _restoreVoicemails(messagesIds);

  /// Puts every one of [messageIds] back, then reads the mailbox once.
  ///
  /// Once for the batch rather than once per message: the read asks the
  /// backend about every message in the mailbox, so reading after each restore
  /// made ten messages into a mailbox of thirty cost several hundred requests,
  /// one after another, with the trash on screen unchanged until the last.
  ///
  /// The read follows whatever the batch came to, as long as something was
  /// restored - a batch that stopped halfway still moved messages, and the
  /// stored list has to learn of them. Its own failure is not thrown, for the
  /// reason [_rereadAfterRestore] gives.
  Future<void> _restoreVoicemails(Iterable<String> messageIds, {String? localeCode}) async {
    if (_fetching != null) {
      await _fetching;
    }

    var restoredAny = false;

    Future<void> restoreOne(String messageId) async {
      await _webtritApiClient.restoreUserVoicemail(
        _token,
        messageId,
        locale: localeCode,
        options: RequestOptions.withNoRetries(),
      );
      restoredAny = true;
    }

    try {
      await _applyToEach(messageIds, restoreOne);
    } finally {
      if (restoredAny) await _rereadAfterRestore(localeCode: localeCode);
    }
  }

  @override
  Future<void> removeMultipleVoicemailsPermanently(List<String> messagesIds) async {
    if (_fetching != null) {
      await _fetching;
    }

    await _applyToEach(messagesIds, removeVoicemailPermanently);
  }

  /// Runs [apply] over [messageIds] one at a time, in order.
  ///
  /// A message the server rejected is logged and skipped so that the rest are
  /// still tried, and the first rejection is kept and rethrown once the loop is
  /// done. Anything else is rethrown where it happened: see
  /// [_isMessageRejection].
  ///
  /// One policy for every bulk action, because the reasoning is the same
  /// whichever it is - one message the server will not touch is no reason to
  /// leave the other ninety-nine alone, and a condition that holds for all of
  /// them is no reason to ask a hundred times.
  Future<void> _applyToEach(Iterable<String> messageIds, Future<void> Function(String messageId) apply) async {
    Object? firstRejection;
    StackTrace? firstStack;

    for (final messageId in messageIds) {
      try {
        await apply(messageId);
      } catch (e, st) {
        if (!_isMessageRejection(e)) rethrow;

        _logger.warning('Voicemail $messageId was refused', e, st);
        firstRejection ??= e;
        firstStack ??= st;
      }
    }

    if (firstRejection != null) {
      Error.throwWithStackTrace(firstRejection, firstStack!);
    }
  }

  /// Whether [error] is the server rejecting this one message, rather than a
  /// condition that will hold for every message left in the loop.
  ///
  /// Only a rejection is worth skipping over. Everything else - an expired
  /// session, an account that is gone, voicemail switched off, an endpoint this
  /// deployment does not serve - fails identically for every message, so
  /// carrying on would spend one doomed request per message and report the
  /// last message's problem instead of the real one. A mailbox of a hundred
  /// messages makes that minutes of waiting.
  ///
  /// The test is deliberately narrow: the client raises a [RequestFailure]
  /// subclass of its own for every condition it recognises, and none of those
  /// are about a single message, so what counts as a rejection is a plain
  /// [RequestFailure] carrying the status the server answered with. A request
  /// that never arrived - a timeout, a dead socket - is not a [RequestFailure]
  /// at all, and an exception the client learns to map later will stop the loop
  /// rather than be mistaken for one message's problem.
  static bool _isMessageRejection(Object error) =>
      error is RequestFailure && error.runtimeType == RequestFailure && error.statusCode != null;
}

/// A no-op implementation of [VoicemailRepository] used when voicemail functionality
/// is disabled or not available.
///
/// All methods in this repository perform no actions and return default or
/// empty values (e.g., `Future.value()`, `Stream.value(0)`, `Stream.value(const [])`).
///
/// This serves as a placeholder to prevent errors when other parts of the application
/// attempt to interact with the [VoicemailRepository] interface, even if the feature
/// is not enabled.

class EmptyVoicemailRepository implements VoicemailRepository {
  const EmptyVoicemailRepository();

  @override
  bool get isActive => false;

  @override
  Future<void> fetchVoicemails({String? localeCode}) => Future.value();

  @override
  Future<void> removeVoicemail(String messageId, {String? localeCode}) => Future.value();

  @override
  Future<void> removeAllVoicemails() => Future.value();

  @override
  Future<void> updateVoicemailSeenStatus(String messageId, bool seen, {String? localeCode}) => Future.value();

  @override
  Future<void> updateVoicemailSavedStatus(String messageId, bool saved, {String? localeCode}) => Future.value();

  @override
  Future<String?> fetchVoicemailTranscription(String messageId, {String? localeCode}) => Future.value();

  @override
  Future<void> restoreVoicemail(String messageId, {String? localeCode}) => Future.value();

  @override
  Future<void> removeVoicemailPermanently(String messageId, {String? localeCode}) => Future.value();

  @override
  Future<void> emptyVoicemailTrash({String? localeCode}) => Future.value();

  @override
  Future<void> restoreMultipleVoicemails(List<String> messagesIds) => Future.value();

  @override
  Future<void> removeMultipleVoicemailsPermanently(List<String> messagesIds) => Future.value();

  @override
  Future<String> forwardVoicemail(String messageId, {required String toUserId, String? localeCode}) => Future.value('');

  @override
  Future<List<Voicemail>> fetchTrashedVoicemails({String? localeCode}) => Future.value(const []);

  @override
  Stream<int> watchUnreadVoicemailsCount() => Stream.value(0);

  @override
  Stream<List<Voicemail>> watchVoicemails() => Stream.value(const []);

  @override
  Future<void> refresh() => Future.value();

  @override
  Future<void> removeMultipleVoicemails(List<String> messagesIds) => Future.value();

  @override
  bool get isFeatureSupported => false;
}
