import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The conversations on a watch: the section's title, the list pill
/// (Messages, SMS - in place of the tabs), the search as a button under it,
/// the bar and a row per conversation; New chat (New SMS) is the edge button,
/// there at the start and the end of the list. No app bar, no floating button, no swipe:
/// deleting or leaving a conversation stays on the phone.
///
/// The pill stays where it is on every state. On its way the list is a
/// loading page, saying how the chat connection stands while it is not up;
/// with no conversations, a state page with the pill on top and New chat on
/// the edge; a search that finds nothing stays the list, a line saying so,
/// so the field being typed in is not rebuilt.
class ConversationsWatchBody extends StatelessWidget {
  const ConversationsWatchBody({
    super.key,
    required this.section,
    required this.query,
    required this.onSearch,
    required this.onNew,
  });

  final WatchSection<ConversationsTab> section;

  /// What the list is narrowed by.
  final String query;

  final ValueChanged<String> onSearch;

  /// Starts a conversation of the kind shown.
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tab = section.selected;
    // In place of the tabs: Messages or SMS.
    final chip = section.choosable
        ? WatchSectionChip(
            section: section,
            buttonKey: conversationsWatchListKey,
            identifier: conversationsWatchListId,
            label: (tab) => tab.l10n(l10n),
            icon: (tab) => switch (tab) {
              ConversationsTab.chat => Icons.chat_bubble_outline,
              ConversationsTab.sms => Icons.sms_outlined,
            },
            // What the pill is as well as what it shows, as the contacts' source pill.
            semanticsLabel: (label) => '${l10n.messaging_Watch_list}: $label',
          )
        : null;
    // A short word on the face; the pill's full name for a screen reader.
    final (newLabel, newName) = switch (tab) {
      ConversationsTab.chat => (l10n.messaging_Watch_newChat, l10n.messaging_SemanticsLabel_newChat),
      ConversationsTab.sms => (l10n.messaging_Watch_newSms, l10n.messaging_SemanticsLabel_newSms),
    };
    final searchLabel = switch (tab) {
      ConversationsTab.chat => l10n.messaging_Watch_search,
      ConversationsTab.sms => l10n.messaging_Watch_searchSms,
    };
    // The search is the list's other action, a button under the pill.
    final header = [
      ?chip,
      WatchSearchRow(
        initialQuery: query,
        onChanged: onSearch,
        searchLabel: searchLabel,
        clearLabel: l10n.contacts_SemanticsLabel_clearSearch,
        fieldKey: conversationsSearchInputKey,
        searchIdentifier: conversationsSearchInputId,
        clearKey: conversationsSearchInputClearKey,
        clearIdentifier: conversationsSearchInputClearId,
      ),
      const WatchSeparator(),
    ];

    // Whether there is any conversation is asked of the whole list, not of
    // the rows the search left: the lists narrow a moment after the query
    // changes, so the letter that clears the query would otherwise find no
    // rows yet, show the empty page and close the keyboard with its field.
    final search = context.watch<ConversationsSearchCubit>().state;
    final (loading, none, count, IndexedWidgetBuilder tile) = switch (tab) {
      ConversationsTab.chat => switch (context.watch<ChatConversationsCubit>().state) {
        // Derived by the state for the query: taken once, not per row.
        final state => switch (state.conversationsMatching(search)) {
          final shown => (
            state.initialising,
            state.conversations.isEmpty,
            shown.length,
            (context, index) {
              final item = shown[index];
              return ChatConversationsWatchTile(key: ValueKey(item.chat.id), chat: item.chat, message: item.message);
            },
          ),
        },
      },
      ConversationsTab.sms => switch (context.watch<SmsConversationsCubit>().state) {
        // Derived by the state on each read: taken once, not per row.
        final state => switch (state.conversationsMatching(search)) {
          final shown => (
            state.initialising,
            state.conversations.isEmpty,
            shown.length,
            (context, index) {
              final item = shown[index];
              return SmsConversationsWatchTile(
                key: ValueKey(item.conversation.id),
                conversation: item.conversation,
                message: item.lastMessage,
              );
            },
          ),
        },
      },
    };
    final status = context.select((MessagingBloc bloc) => bloc.state.status);
    // One action, on the empty page and on the list: the short word on the
    // face, the full name for a screen reader.
    final newConversation = WatchAction(
      label: newLabel,
      semanticsLabel: newName,
      identifier: conversationsNewId,
      onPressed: onNew,
    );

    if (loading) {
      return WatchStatePage.loading(
        title: section.title,
        header: [?chip],
        hint: status.l10n(l10n),
        progressLabel: l10n.common_SemanticsLabel_loading,
      );
    }

    if (none) {
      return WatchStatePage(
        title: section.title,
        header: [?chip],
        icon: const Icon(Icons.chat_bubble_outline),
        message: l10n.messaging_ConversationsScreen_empty,
        hint: status.l10n(l10n),
        action: newConversation,
      );
    }

    return WatchScrollList.builder(
      title: section.title,
      header: header,
      // New chat is the list's action: the edge button, there on opening the
      // list and at its end, away while the chats are scrolled through.
      edgeScrollsAway: true,
      edge: (context, overlay) => newConversation.buildButton(overlay),
      spacing: context.adaptiveMetrics.gap,
      // A search that finds nothing stays the list, a line saying so.
      itemCount: count == 0 ? 1 : count,
      itemBuilder: (context, index) => count == 0 ? WatchListNote(l10n.messaging_Watch_notFound) : tile(context, index),
    );
  }
}

/// One chat in a list on a watch: the avatar, the name (or the group's), the
/// last message, and the unread count at the end. A tap opens the chat.
class ChatConversationsWatchTile extends StatelessWidget {
  const ChatConversationsWatchTile({super.key, required this.chat, required this.message});

  final Chat chat;
  final ChatMessage? message;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final userId = context.select((MessagingBloc bloc) => bloc.state.userId);
    final count = context.select((UnreadCountCubit cubit) => cubit.state.unreadCountForChatConversation(chat.id));
    final preview = switch (message) {
      null => l10n.messaging_Conversations_tile_empty,
      final message when message.deletedAt != null => l10n.messaging_MessageView_deleted,
      final message => message.content,
    };

    if (chat.type == ChatType.group) {
      final title = chat.title(l10n);
      return _ConversationWatchTile(
        title: title,
        preview: preview,
        count: count,
        leading: GroupAvatar(name: title, size: 12),
        onTap: () => context.router.navigate(ChatConversationScreenPageRoute(chatId: chat.id)),
      );
    }

    final participant = chat.members.firstWhereOrNull((member) => member.userId != userId);
    return ContactInfoBuilder(
      source: ContactSourceId(ContactSourceType.external, participant?.userId ?? ''),
      builder: (context, contact) {
        final name = contact?.displayTitle ?? l10n.messaging_ParticipantName_unknown;
        return _ConversationWatchTile(
          title: name,
          preview: preview,
          count: count,
          leading: WatchContactAvatar(contact: contact),
          onTap: participant == null
              ? null
              : () => context.router.navigate(ChatConversationScreenPageRoute(participantId: participant.userId)),
        );
      },
    );
  }
}

/// One SMS conversation in a list on a watch: the other number, the last
/// message, and the unread count at the end. A tap opens the conversation.
class SmsConversationsWatchTile extends StatelessWidget {
  const SmsConversationsWatchTile({super.key, required this.conversation, required this.message});

  final SmsConversation conversation;
  final SmsMessage? message;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final count = context.select(
      (UnreadCountCubit cubit) => cubit.state.unreadCountForSmsConversation(conversation.id),
    );
    final first = conversation.firstPhoneNumber;
    final second = conversation.secondPhoneNumber;

    return UserSmsNumbersBuilder(
      builder: (context, numbers, {required loading}) {
        // The number that is not one of the user's own is the other side;
        // until the user's own are known, neither is named, as on the phone.
        final recipient = switch (numbers) {
          _ when numbers.contains(first) => second,
          _ when numbers.contains(second) => first,
          _ => '',
        };
        return _ConversationWatchTile(
          title: recipient,
          preview: message?.content ?? l10n.messaging_Conversations_tile_empty,
          count: count,
          // The last two digits, as on the phone's row; a shorter number whole.
          leading: LeadingAvatar(username: recipient.substring(math.max(0, recipient.length - 2)), radius: 12),
          onTap: () =>
              context.router.navigate(SmsConversationScreenPageRoute(firstNumber: first, secondNumber: second)),
        );
      },
    );
  }
}

/// The row both kinds of conversation share: a list tile with the unread
/// count as its trailing mark and in its name for a screen reader.
class _ConversationWatchTile extends StatelessWidget {
  const _ConversationWatchTile({
    required this.title,
    required this.preview,
    required this.count,
    required this.leading,
    required this.onTap,
  });

  final String title;
  final String preview;
  final int count;
  final Widget leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return WatchListTile(
      title: title,
      subtitle: preview,
      semanticsLabel: count == 0 ? null : '$title, $preview, ${context.l10n.common_SemanticsValue_unreadCount(count)}',
      leading: leading,
      trailing: count == 0 ? null : CountBadge(count: count),
      onTap: onTap,
    );
  }
}

extension on ConnectionStatus {
  /// What the face says of the chat connection while it is not up: a line
  /// of its own, not the phone's capitalised state bar.
  String? l10n(AppLocalizations l10n) => switch (this) {
    ConnectionStatus.initial => l10n.messaging_Watch_statusInitializing,
    ConnectionStatus.connecting => l10n.messaging_Watch_statusConnecting,
    ConnectionStatus.error => l10n.messaging_Watch_statusDisconnected,
    _ => null,
  };
}
