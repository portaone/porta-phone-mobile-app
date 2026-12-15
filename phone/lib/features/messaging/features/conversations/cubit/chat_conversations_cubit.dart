import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:stream_transform/stream_transform.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../../models/models.dart';
import 'conversations_search_cubit.dart';

part 'chat_conversations_state.dart';

part 'chat_conversations_cubit.freezed.dart';

/// The chats tab's list. It only puts what its sources give into the state;
/// what the tab shows the state derives, for the query of [ConversationsSearchCubit].
class ChatConversationsCubit extends Cubit<ChatConversationsState> {
  ChatConversationsCubit(
    ChatsRepository chatsRepository,
    ChatsOutboxRepository chatsOutboxRepository,
    ConversationOutboxRepository conversationOutboxRepository,
  ) : super(ChatConversationsState()) {
    // A chat the user deleted or left is out of the list from that moment,
    // while the core is still to be told.
    _sourcesSub = chatsRepository
        .watchChatsWithLastMessages()
        .combineLatest(
          conversationOutboxRepository.watchActions().map((actions) => actions.idsOf(ConversationKind.chat)),
          (chats, going) => state.copyWith(
            conversations: [
              for (final (chat, message) in chats)
                if (!going.contains(chat.id)) (chat: chat, message: message),
            ]..sort(_byActivity),
            initialising: false,
          ),
        )
        .listen(emit);

    // The unsent first messages come on top once they arrive; the list does
    // not wait for them.
    _outboxSub = chatsOutboxRepository.watchChatOutboxMessages().listen(
      (outbox) => emit(state.copyWith(outbox: outbox)),
    );
  }

  late final StreamSubscription _sourcesSub;
  late final StreamSubscription _outboxSub;

  /// Newest first: by the newest message, or when the chat changed.
  static int _byActivity(ChatConversationEntry a, ChatConversationEntry b) {
    final aActivity = a.message?.createdAt ?? a.chat.updatedAt;
    final bActivity = b.message?.createdAt ?? b.chat.updatedAt;
    return bActivity.compareTo(aActivity);
  }

  @override
  Future<void> close() async {
    await _sourcesSub.cancel();
    await _outboxSub.cancel();
    return super.close();
  }
}
