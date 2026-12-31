// ignore_for_file: avoid_function_literals_in_foreach_calls

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shares.dart';
import 'package:webtrit_phone/features/messaging/services/services.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

// TODO:
// -  maybe rename to "messaging connection bloc" and place /cubits and /bloc together
//
// -  initialize new socket client on reconnect because socket cant restart after _client.dispose()
//    so for multiple remote config changes app restart is required,
//    but for rare change (like customer paid montly for sms feature) it's fine

part 'messaging_event.dart';

part 'messaging_state.dart';

final _logger = Logger('MessagingBloc');

class MessagingBloc extends Bloc<MessagingEvent, MessagingState> {
  MessagingBloc(
    this._client,
    this._messagingConfig,
    this._chatsRepository,
    this._chatsOutboxRepository,
    this._smsRepository,
    this._smsOutboxRepository,
    this._groupMmsRepository,
    this._groupMmsOutboxRepository,
    this._conversationOutboxRepository,
    this._sessionRepository,
    this._attachmentsRepository,
    this._attachmentsOutboxRepository,
    this._attachmentsSettingsRepository,
    this._connectivityService,
    this._attachmentsOnScreenRepository,
    this._appLifecycle,
  ) : super(MessagingState.initial(_sessionRepository.getCurrent().userId, _client, _messagingConfig)) {
    on<Connect>(_connect);
    on<Refresh>(_refresh);
    on<Disconnect>(_onDisconnect);
    on<_ClientConnected>(_onClientConnected);
    on<_ClientDisconnected>(_onClientDisconnected);
    on<_ClientError>(_onClientError);

    _subs.add(_client.openStream.listen((_) => add(const _ClientConnected())));
    _subs.add(_client.closeStream.listen((_) => add(const _ClientDisconnected())));
    _subs.add(_client.errorStream.listen((e) => add(_ClientError(e))));
  }

  final PhoenixSocket _client;
  final MessagingConfig _messagingConfig;
  final ChatsRepository _chatsRepository;
  final ChatsOutboxRepository _chatsOutboxRepository;
  final SmsRepository _smsRepository;
  final SmsOutboxRepository _smsOutboxRepository;
  final GroupMmsRepository _groupMmsRepository;
  final GroupMmsOutboxRepository _groupMmsOutboxRepository;
  final ConversationOutboxRepository _conversationOutboxRepository;
  final SessionRepository _sessionRepository;
  final AttachmentsRepository _attachmentsRepository;
  final AttachmentsOutboxRepository _attachmentsOutboxRepository;
  final AttachmentsSettingsRepository _attachmentsSettingsRepository;
  final ConnectivityService _connectivityService;
  final AttachmentsOnScreenRepository _attachmentsOnScreenRepository;
  final AppLifecycle _appLifecycle;
  final List<StreamSubscription> _subs = [];

  /// Whether the core can be reached, for the two workers that talk to it
  /// over HTTP: asked again when the network changes and when the socket,
  /// which goes to the same core, connects.
  WhenReachable? _coreReach;
  ConversationOutboxWorker? _conversationOutboxWorker;
  ChatsSyncWorker? _chatsSyncWorker;
  ChatsOutboxWorker? _chatsOutboxWorker;
  AttachmentsOutboxWorker? _attachmentsOutboxWorker;
  AttachmentsPreloadWorker? _attachmentsPreloadWorker;
  AttachmentsCleanupWorker? _attachmentsCleanupWorker;
  SmsSyncWorker? _smsSyncWorker;
  SmsOutboxWorker? _smsOutboxWorker;
  GroupMmsSyncWorker? _groupMmsSyncWorker;
  GroupMmsOutboxWorker? _groupMmsOutboxWorker;

  void _connect(Connect event, Emitter<MessagingState> emit) async {
    // Before the check below: a core that offers nothing at all any more
    // leaves the most behind.
    unawaited(_wipeWhatTheCoreDoesNotOffer());

    if (_messagingConfig.anyMessagingEnabled == false) return;

    // -
    // Uncomment section below to wipe messaging related data
    // -
    // wipeData()

    emit(state.copyWith(status: ConnectionStatus.connecting));

    // This connect() is fire-and-forget; without a handler its error would escape to
    // runZonedGuarded and be recorded as a FATAL crash. See _onConnectError.
    unawaited(_client.connect().catchError(_onConnectError));
  }

  // Handle a connect-time transport failure (DNS "Failed host lookup", connection
  // timeout, TLS) at the socket owner: route it through the existing _ClientError path
  // so it surfaces as the bloc error state instead of an uncaught FATAL. The Phoenix
  // socket reconnects on its own.
  PhoenixSocket? _onConnectError(Object e, StackTrace s) {
    _logger.warning('_connect failed', e, s);
    if (!isClosed) add(_ClientError(e));
    return null;
  }

  void _refresh(Refresh event, Emitter<MessagingState> emit) async {
    _client.dispose();
    await Future.delayed(const Duration(milliseconds: 10)); // _client.dispose() fake sync so...
    add(const Connect());
  }

  void _onClientConnected(_ClientConnected event, Emitter<MessagingState> emit) async {
    try {
      // Join channel for user specific events
      if (_client.userChannel == null) {
        final userId = _sessionRepository.getCurrent().userId;
        final userChannel = _client.createUserChannel(userId);
        final joinReq = await userChannel.join().future;
        final response = joinReq.response;

        /// Handle the workaround for core userId upgrade
        /// When the server detects that the client is using an old userId format, it responds with a "forbidden" message containing the new userId.
        /// The client then updates its session with the new userId, wipes local messaging data to prevent inconsistencies
        /// and rejoins the channel with the new userId.
        if (response is List && response[0] == 'forbidden' && response[1] is String) {
          final newUserId = response[1] as String;
          _logger.warning('UserId upgrade required, new userId: $newUserId');

          await _sessionRepository.patchSession(userId: newUserId);
          await wipeData();

          emit(state.copyWith(userId: newUserId));
          final userChannel = _client.createUserChannel(newUserId);
          await userChannel.join().future;
        }
      }

      // Before any worker starts: a worker of messages would wait for these
      // files for good, or send what the core now refuses.
      await _dropAttachmentsTheCoreDoesNotTake();

      // Init workers
      if (_messagingConfig.coreChatsSupport) {
        _chatsSyncWorker ??= ChatsSyncWorker(_client, _chatsRepository)..init();
        _chatsOutboxWorker ??= ChatsOutboxWorker(
          _client,
          _chatsRepository,
          _chatsOutboxRepository,
          _attachmentsOutboxRepository,
        )..init();
      }
      if (_messagingConfig.coreSmsSupport) {
        _smsSyncWorker ??= SmsSyncWorker(_client, _smsRepository)..init();
        _smsOutboxWorker ??= SmsOutboxWorker(
          _client,
          _smsRepository,
          _smsOutboxRepository,
          _attachmentsOutboxRepository,
        )..init();
      }
      // Only where the core offers groups: an app that joins no group topic
      // sees no groups, which is what a core without them expects.
      if (_messagingConfig.groupMmsPresent) {
        _groupMmsSyncWorker ??= GroupMmsSyncWorker(_client, _groupMmsRepository)..init();
        _groupMmsOutboxWorker ??= GroupMmsOutboxWorker(
          _client,
          _groupMmsRepository,
          _groupMmsOutboxRepository,
          _attachmentsOutboxRepository,
        )..init();
      }
      final coreReach = _coreReach ??= WhenReachable(
        check: _connectivityService.checkConnection,
        hints: [_connectivityService.connectivityResultsStream, _client.openStream],
      );
      if (_messagingConfig.coreChatsSupport || _messagingConfig.coreSmsSupport) {
        // Nothing is downloaded ahead where no kind carries files: what it
        // may take is set in the settings of attachments, which are not shown
        // then. A file the user opens is still downloaded.
        if (_messagingConfig.carriesAttachments) {
          _attachmentsPreloadWorker ??= AttachmentsPreloadWorker(
            _chatsRepository,
            _smsRepository,
            _groupMmsRepository,
            _attachmentsRepository,
            _attachmentsOnScreenRepository,
            _attachmentsSettingsRepository,
            _connectivityService,
            coreReach,
          )..init();
        }
        // With the cache, whether or not the core takes attachments now: what
        // an earlier session left on the device is cleaned all the same.
        _attachmentsCleanupWorker ??= AttachmentsCleanupWorker(
          _attachmentsRepository,
          _attachmentsOutboxRepository,
          _attachmentsSettingsRepository,
        )..init();
      }
      // The files of messages not sent yet; only where the core takes
      // attachments in a kind of conversation it has.
      final chatAttachments = _messagingConfig.coreChatsSupport ? _messagingConfig.chatAttachments : null;
      final smsAttachments = _messagingConfig.coreSmsSupport ? _messagingConfig.smsAttachments : null;
      final groupMmsAttachments = _messagingConfig.groupMmsPresent ? _messagingConfig.groupMmsAttachments : null;
      if (chatAttachments != null || smsAttachments != null || groupMmsAttachments != null) {
        _attachmentsOutboxWorker ??= AttachmentsOutboxWorker(
          _attachmentsOutboxRepository,
          OutboxAttachmentLimits(
            chat: AttachmentTarget(
              image: chatAttachments?.imageEncoding ?? ImageEncoding.fallback,
              video: chatAttachments?.videoEncoding ?? VideoEncoding.fallback,
            ),
            chatMaxFileSize: chatAttachments?.maxFileSize,
            sms: smsAttachments,
            groupMms: groupMmsAttachments,
          ),
          coreReach,
          _appLifecycle,
        )..init();
      }
      // One queue for the deletes, leaves and clears of every kind; a kind the
      // core does not offer has none there, the wipe on connect saw to that.
      _conversationOutboxWorker ??= ConversationOutboxWorker(
        _client,
        _chatsRepository,
        _smsRepository,
        _groupMmsRepository,
        _conversationOutboxRepository,
      )..init();

      emit(state.copyWith(status: ConnectionStatus.connected));
    } on Exception catch (e, s) {
      _client.dispose();
      emit(state.copyWith(status: ConnectionStatus.error, error: e));
      _logger.severe('_onClientConnected', e, s);
      CrashlyticsUtils.recordError(e, stack: s, reason: 'MessagingBloc._onClientConnected');
    }
  }

  void _onClientDisconnected(_ClientDisconnected event, Emitter<MessagingState> emit) async {
    emit(state.copyWith(status: ConnectionStatus.connecting));
    _logger.warning('_onClientDisconnected');
  }

  void _onClientError(_ClientError event, Emitter<MessagingState> emit) {
    emit(state.copyWith(status: ConnectionStatus.error, error: Exception(event.error)));
    _logger.warning('_onClientError', event.error);
  }

  void _onDisconnect(Disconnect event, Emitter<MessagingState> emit) {
    _disposeWorkers();
    _client.dispose();
    emit(state.copyWith(status: ConnectionStatus.initial));
  }

  Future<void> wipeData() async {
    await _chatsRepository.wipeChatsData();
    await _chatsOutboxRepository.wipeOutboxData();
    // The files of the messages just wiped: the rows that named them are gone.
    await _attachmentsOutboxRepository.wipeFiles();
    await _attachmentsRepository.wipe();
    await _smsRepository.wipeData();
    await _smsOutboxRepository.wipeOutboxData();
    await _groupMmsRepository.wipeData();
    await _groupMmsOutboxRepository.wipeOutboxData();
    for (final kind in ConversationKind.values) {
      await _conversationOutboxRepository.wipeKind(kind);
    }
  }

  /// Empties what this device keeps of each kind of conversation the core
  /// does not offer now - chats, SMS, group MMS - with its outbox, decided by
  /// what the core supports, not by whether the app shows the tab: a hidden tab
  /// keeps its data for when it is shown again.
  ///
  /// Decided on purpose, and not to be reopened in review:
  /// - The stored conversations come back by sync if the kind returns; the
  ///   outbox does not, and is emptied all the same. With the kind off its
  ///   outbox worker does not run, so nothing queued can be sent anyway.
  /// - The support flags are settings of the core and its adapter, not values
  ///   that change while the user writes. A flag that reads wrong - a stale
  ///   cached system-info, an incomplete answer - is a fault of the flags and is
  ///   fixed there, not guarded against here.
  /// - Groups are emptied when the core has none (`available`), not when only
  ///   starting a new one is not possible.
  Future<void> _wipeWhatTheCoreDoesNotOffer() async {
    final config = _messagingConfig;
    try {
      if (!config.coreChatsSupport) {
        await _chatsRepository.wipeChatsData();
        await _chatsOutboxRepository.wipeOutboxData();
        await _conversationOutboxRepository.wipeKind(ConversationKind.chat);
      }
      if (!config.coreSmsSupport) {
        await _smsRepository.wipeData();
        await _smsOutboxRepository.wipeOutboxData();
        await _conversationOutboxRepository.wipeKind(ConversationKind.sms);
      }
      if (!config.coreSmsSupport || !config.coreGroupMmsAvailable) {
        await _groupMmsRepository.wipeData();
        await _groupMmsOutboxRepository.wipeOutboxData();
        await _conversationOutboxRepository.wipeKind(ConversationKind.groupMms);
      }
    } catch (e, s) {
      _logger.warning('Wiping the data of a kind the core does not offer failed', e, s);
    }
  }

  /// Takes off this device what the attachments left on it that the core has
  /// no use for now, as [_wipeWhatTheCoreDoesNotOffer] does for a whole kind
  /// of conversation and on the same grounds: the flags are settings of the
  /// core, and one that reads wrong is fixed where it is read.
  ///
  /// - A kind the core has but takes no attachments in: the files of its
  ///   messages not sent yet are taken off. The message then goes as its
  ///   text; one of files alone is removed. Left there, no worker would ever
  ///   bring the files to the core, and the message would wait for them for
  ///   good with nothing the user could do about it.
  /// - No kind carries files at all: the cache of downloaded files is
  ///   emptied too. The settings of attachments, where it is cleared and
  ///   limited, are not shown then.
  ///
  /// The attachments of stored messages are left: they are the conversation
  /// as the core gives it, and the core still shows the ones it has.
  Future<void> _dropAttachmentsTheCoreDoesNotTake() async {
    final config = _messagingConfig;
    try {
      if (config.coreChatsSupport && config.chatAttachments == null) {
        await _attachmentsOutboxRepository.discardFiles(await _chatsOutboxRepository.dropOutboxFiles());
      }
      if (config.coreSmsSupport && config.smsAttachments == null) {
        await _attachmentsOutboxRepository.discardFiles(await _smsOutboxRepository.dropOutboxFiles());
      }
      if (config.coreSmsSupport && config.coreGroupMmsAvailable && config.groupMmsAttachments == null) {
        await _attachmentsOutboxRepository.discardFiles(await _groupMmsOutboxRepository.dropOutboxFiles());
      }
      if (!config.carriesAttachments) await _attachmentsRepository.wipe();
    } catch (e, s) {
      _logger.warning('Dropping the attachments the core does not take failed', e, s);
    }
  }

  void _disposeWorkers() {
    _conversationOutboxWorker?.dispose();
    _conversationOutboxWorker = null;
    _chatsSyncWorker?.dispose();
    _chatsSyncWorker = null;
    _chatsOutboxWorker?.dispose();
    _chatsOutboxWorker = null;
    _smsSyncWorker?.dispose();
    _smsSyncWorker = null;
    _smsOutboxWorker?.dispose();
    _smsOutboxWorker = null;
    _groupMmsSyncWorker?.dispose();
    _groupMmsSyncWorker = null;
    _groupMmsOutboxWorker?.dispose();
    _groupMmsOutboxWorker = null;
    _attachmentsOutboxWorker?.dispose();
    _attachmentsOutboxWorker = null;
    _attachmentsPreloadWorker?.dispose();
    _attachmentsPreloadWorker = null;
    _attachmentsCleanupWorker?.dispose();
    _attachmentsCleanupWorker = null;
    // After the workers that wait in it: what waits there ends with them.
    _coreReach?.dispose();
    _coreReach = null;
  }

  void _disposeSubscriptions() {
    _subs.forEach((sub) => sub.cancel());
    _subs.clear();
  }

  @override
  Future<void> close() {
    _disposeWorkers();
    _disposeSubscriptions();
    _client.dispose();
    return super.close();
  }
}

/// Filters out specific error notifications based on their type and code.
/// To skip notification displaying
// bool _errorNotificationFilter(Object error) {
//   if (error is MessagingSocketException) {
//     switch (error.code) {
//       case kPhxSocketClosedCode:
//         return false;
//       case kPhxChannelClosedCode:
//         return false;
//     }
//   }
//   return true;
// }
