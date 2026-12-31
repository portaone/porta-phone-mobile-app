import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';
import 'package:stream_transform/stream_transform.dart';

import 'package:webtrit_phone/features/messaging/cubits/conversation_user_settings/conversation_user_settings_cubit.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

final _logger = Logger('UnreadCountCubit');

/// How many conversations are unread - per conversation for the row badges,
/// and in total for the tab and the bottom bar.
///
/// The totals leave muted conversations out. The user asked to hear nothing
/// from them, and a badge that grows for them says otherwise; the row's own
/// count still shows what was missed, where the user looks for it. That is
/// decided here, once, so a reader of a total never has to know about the
/// mutes - and follows [ConversationUserSettingsCubit]'s clock, since a mute
/// lapses with no message arriving to recount on.
///
/// A kind of conversation that is switched off counts nothing. The local
/// database keeps whatever was synced while it was on - turning a kind off
/// stops its sync and hides its screens but removes no rows - so counting
/// those rows would leave a badge the user has no screen to clear.
class UnreadCountCubit extends Cubit<UnreadCountState> {
  UnreadCountCubit({
    required this.chatsRepository,
    required this.smsRepository,
    required this.groupMmsRepository,
    required this.sessionRepository,
    required this.userSettings,
    required this.messagingConfig,
    this.updateDebounce = const Duration(seconds: 1),
  }) : super(UnreadCountState.initial());

  final ChatsRepository chatsRepository;
  final SmsRepository smsRepository;
  final GroupMmsRepository groupMmsRepository;
  final SessionRepository sessionRepository;
  final ConversationUserSettingsCubit userSettings;

  /// Which kinds of conversation the user has; a kind that is not present
  /// is not counted.
  final MessagingConfig messagingConfig;

  final Duration updateDebounce;

  bool get _chatsEnabled => messagingConfig.chatsPresent;

  bool get _smsEnabled => messagingConfig.smsPresent;

  bool get _groupMmsEnabled => messagingConfig.groupMmsPresent;

  StreamSubscription? _chatsUpdatesSub;
  StreamSubscription? _smsUpdatesSub;
  StreamSubscription? _groupMmsUpdatesSub;
  StreamSubscription? _userSettingsSub;

  Map<int, int> _chatCounts = const {};
  Map<int, int> _smsCounts = const {};
  Map<int, int> _groupMmsCounts = const {};

  void init() {
    _logger.fine('Initializing');
    _updateUnreadCount();
    if (_chatsEnabled) {
      _chatsUpdatesSub = chatsRepository.eventBus.debounce(updateDebounce).listen((_) => _updateUnreadCount());
    }
    if (_smsEnabled) {
      _smsUpdatesSub = smsRepository.eventBus.debounce(updateDebounce).listen((_) => _updateUnreadCount());
    }
    if (_groupMmsEnabled) {
      _groupMmsUpdatesSub = groupMmsRepository.eventBus.debounce(updateDebounce).listen((_) => _updateUnreadCount());
    }
    // The counts are unchanged by a mute; only the totals over them move.
    _userSettingsSub = userSettings.stream.listen((_) => _emit());
  }

  void _updateUnreadCount() async {
    final userId = sessionRepository.getCurrent().userId;
    if (_chatsEnabled) _chatCounts = await chatsRepository.unreadedCountPerChat(userId);
    if (_smsEnabled) _smsCounts = await smsRepository.unreadedCountPerConversation(userId);
    if (_groupMmsEnabled) {
      final tenantId = sessionRepository.getCurrent().tenantId;
      _groupMmsCounts = await groupMmsRepository.unreadCountPerConversation(tenantId, userId);
    }
    if (isClosed) return;
    _emit();
  }

  void _emit() {
    final settings = userSettings.state;
    final newState = UnreadCountState.fromCountPerChat(
      _chatCounts,
      _smsCounts,
      groupMmsUnreadCounts: _groupMmsCounts,
      mutedChatIds: settings.mutedChatIds,
      mutedSmsConversationIds: settings.mutedSmsConversationIds,
      mutedGroupMmsConversationIds: settings.mutedGroupMmsConversationIds,
    );
    emit(newState);

    _logger.fine('UnreadMessagesState: $newState');
  }

  @override
  Future<void> close() {
    _logger.fine('Closing');
    _chatsUpdatesSub?.cancel();
    _smsUpdatesSub?.cancel();
    _groupMmsUpdatesSub?.cancel();
    _userSettingsSub?.cancel();
    return super.close();
  }
}

class UnreadCountState with Equatable {
  UnreadCountState._(
    this.chatUnreadCounts,
    this.chatsWithUnreadCount,
    this.smsUnreadCounts,
    this.smsConversationsWithUnreadCount,
    this.groupMmsUnreadCounts,
  );

  factory UnreadCountState.initial() => UnreadCountState._({}, 0, {}, 0, {});

  /// Totals over the counts, with the muted conversations left out; the
  /// counts themselves are kept whole for the row badges.
  factory UnreadCountState.fromCountPerChat(
    Map<int, int> chatUnreadCounts,
    Map<int, int> smsUnreadCounts, {
    Map<int, int> groupMmsUnreadCounts = const {},
    Set<int> mutedChatIds = const {},
    Set<int> mutedSmsConversationIds = const {},
    Set<int> mutedGroupMmsConversationIds = const {},
  }) {
    int unreadAndNotMuted(Map<int, int> counts, Set<int> muted) {
      return counts.entries.where((e) => e.value > 0 && !muted.contains(e.key)).length;
    }

    return UnreadCountState._(
      chatUnreadCounts,
      unreadAndNotMuted(chatUnreadCounts, mutedChatIds),
      smsUnreadCounts,
      // Groups live in the SMS tab, so they count towards its total.
      unreadAndNotMuted(smsUnreadCounts, mutedSmsConversationIds) +
          unreadAndNotMuted(groupMmsUnreadCounts, mutedGroupMmsConversationIds),
      groupMmsUnreadCounts,
    );
  }

  final Map<int, int> chatUnreadCounts;

  /// How many chats are unread and not muted - what a tab or a bar shows.
  final int chatsWithUnreadCount;

  final Map<int, int> smsUnreadCounts;

  /// How many text conversations, group ones included, are unread and not muted.
  final int smsConversationsWithUnreadCount;

  final Map<int, int> groupMmsUnreadCounts;

  /// The row's own count: unread whether muted or not.
  int unreadCountForChatConversation(int id) => chatUnreadCounts[id] ?? 0;

  int unreadCountForSmsConversation(int id) => smsUnreadCounts[id] ?? 0;

  int unreadCountForGroupMmsConversation(int id) => groupMmsUnreadCounts[id] ?? 0;

  @override
  List<Object?> get props => [
    chatUnreadCounts,
    chatsWithUnreadCount,
    smsUnreadCounts,
    smsConversationsWithUnreadCount,
    groupMmsUnreadCounts,
  ];

  @override
  bool get stringify => true;
}
