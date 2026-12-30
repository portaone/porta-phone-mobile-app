part of 'chat_conversations_cubit.dart';

/// A chat with its newest message, as the list shows it.
typedef ChatConversationEntry = ({Chat chat, ChatMessage? message});

@freezed
class ChatConversationsState with DiagnosticableTreeMixin, _$ChatConversationsState {
  // Not const: the drafts the view reads are worked out once per state, below.
  ChatConversationsState({this.conversations = const [], this.outbox = const [], this.initialising = true});

  /// The chats, newest first.
  final List<ChatConversationEntry> conversations;

  /// Chat messages not sent yet.
  final List<ChatOutboxMessageEntry> outbox;

  /// Until the chats have given their first list.
  final bool initialising;

  /// [conversations] the [search] finds: by the chat's name, a member's
  /// contact or the text of the newest message.
  List<ChatConversationEntry> conversationsMatching(ConversationsSearchState search) {
    if (search.isEmpty) return conversations;
    return conversations.where((e) {
      final (:chat, :message) = e;
      return search.inText(chat.name) ||
          chat.members.any((m) => search.inUser(m.userId)) ||
          search.inText(message?.content);
    }).toList();
  }

  /// The first messages to participants with no chat yet that the [search]
  /// finds, one per participant: they wait on top of the conversations. A
  /// message to someone with a stored direct chat is in that chat instead.
  List<ChatListDraft> draftsMatching(ConversationsSearchState search) => search.isEmpty
      ? _drafts
      : _drafts.where((draft) => search.findsByUser(draft.participantId, draft.entry.content)).toList();

  /// [draftsMatching] before the search.
  late final List<ChatListDraft> _drafts = () {
    final withChat = {
      for (final (:chat, message: _) in conversations)
        if (chat.type == ChatType.direct) ...chat.members.map((member) => member.userId),
    };
    final byParticipant = <String, ChatListDraft>{};
    for (final entry in outbox) {
      final participantId = entry.participantId;
      if (entry.chatId == null && participantId != null && !withChat.contains(participantId)) {
        byParticipant.putIfAbsent(participantId, () => ChatListDraft(entry));
      }
    }
    return byParticipant.values.toList();
  }();
}
