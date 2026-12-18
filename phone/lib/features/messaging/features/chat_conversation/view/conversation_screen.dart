import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/features/messaging/features/conversations/view/conversations_screen_styles.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class ChatConversationScreen extends StatefulWidget {
  const ChatConversationScreen({super.key});

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen> {
  late final messagingBloc = context.read<MessagingBloc>();
  late final conversationCubit = context.read<ConversationCubit>();
  late final userId = messagingBloc.state.userId;

  /// Whether there is anything behind the menu yet.
  ///
  /// A group chat only knows it is one after it has loaded, and until then the
  /// menu had nothing to open - it was a button that did nothing when pressed.
  bool canOpenInfo(ConversationState state) =>
      state.credentials.participantId != null || (state is CVSReady && state.chat?.type == ChatType.group);

  void onMenuTap() {
    final state = conversationCubit.state;
    final isDialog = state.credentials.participantId != null;
    final isGroup = state is CVSReady && state.chat?.type == ChatType.group;
    // The sheet sits on its own route, so what it needs from this screen's
    // scope goes with it: the conversation, the user's settings on it, and
    // whether the core can answer a mute at all.
    final isMuteEnabled = context.read<FeatureAccess>().conversationMuteAvailable;
    final isMediaEnabled = messagingBloc.state.messagingConfig.chatAttachments != null;
    final userSettingsCubit = context.read<ConversationUserSettingsCubit?>();

    Widget provide(Widget info) {
      final withConversation = BlocProvider.value(value: conversationCubit, child: info);
      if (userSettingsCubit == null) return withConversation;
      return BlocProvider.value(value: userSettingsCubit, child: withConversation);
    }

    if (isDialog) {
      context.showModalBottomSheet(
        useSafeArea: true,
        isScrollControlled: true,
        builder: (context) => provide(
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: DialogChatInfo(
              userId,
              state.credentials.participantId!,
              isAudioCallEnabled: true,
              isVideoCallEnabled: messagingBloc.state.messagingConfig.contactInfoVideoCallSupport,
              isMuteEnabled: isMuteEnabled,
              isMediaEnabled: isMediaEnabled,
            ),
          ),
        ),
      );
    }

    if (isGroup) {
      context.showModalBottomSheet(
        useSafeArea: true,
        isScrollControlled: true,
        builder: (context) => provide(
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: GroupChatInfo(userId, isMuteEnabled: isMuteEnabled, isMediaEnabled: isMediaEnabled),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => ChatTypingCubit(messagingBloc.state.client),
      child: BlocConsumer<ConversationCubit, ConversationState>(
        listener: (context, state) {
          if (state is CVSReady && state.chat != null) {
            context.read<ChatTypingCubit>().init(state.chat!.id);
          }
          if (state is CVSLeft) {
            context.router.navigate(const MainScreenPageRoute(children: [ConversationsScreenPageRoute()]));
          }
        },
        builder: (context, state) => AdaptiveLayout(
          handset: (context) => _handset(context, state),
          watch: (_) => ChatConversationScreenWatch(state: state, userId: userId),
        ),
      ),
    );
  }

  Widget _handset(BuildContext context, ConversationState state) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        // A thread is part of the conversations section, so its bar is
        // frosted the way the conversations list is.
        flexibleSpace: BlurredSurface.fromStyle(
          Theme.of(context).extension<ConversationsScreenStyles>()?.primary?.appBarBlurredSurface,
        ),
        // Themes that configure no bar color keep a translucent bar instead
        // of the opaque framework default.
        backgroundColor: Theme.of(context).appBarTheme.backgroundColor ?? Colors.transparent,
        centerTitle: true,
        title: FadeIn(
          child: Builder(
            builder: (context) {
              if (state is CVSReady) {
                final chatName = state.chat?.name;
                if (chatName != null) return textTitle(chatName);

                final (:chatId, :participantId) = state.credentials;
                if (participantId != null) return dialogTitle(participantId);

                // A group with no name of its own: the same title it
                // carries in the list and in Group info, never the bare
                // number.
                final id = state.chat?.id ?? chatId;
                return textTitle(id == null ? '' : context.l10n.messaging_GroupInfo_titlePrefix(id));
              }

              return const SizedBox();
            },
          ),
        ),
        actions: [
          SemanticAction(
            label: context.l10n.messaging_SemanticsLabel_conversationDetails,
            identifier: conversationMenuId,
            child: IconButton(onPressed: canOpenInfo(state) ? onMenuTap : null, icon: const Icon(Icons.menu)),
          ),
        ],
      ),
      // Anchor of the screen: a flow can tell it is inside a chat before
      // it touches anything, whichever conversation is open.
      body: SemanticId(
        identifier: chatConversationScreenId,
        child: Builder(
          builder: (context) {
            if (state is CVSReady) {
              return ChatMessageListView(
                userId: userId,
                isGroup: state.chat?.type == ChatType.group,
                messages: state.messages,
                outboxMessages: state.outboxMessages,
                outboxMessageEdits: state.outboxMessageEdits,
                outboxMessageDeletes: state.outboxMessageDeletes,
                readCursors: state.readCursors,
                fetchingHistory: state.fetchingHistory,
                historyEndReached: state.historyEndReached,
                onSendMessage: (content, files) => conversationCubit.sendMessage(
                  content,
                  files: files,
                  limits: messagingBloc.state.messagingConfig.chatAttachments,
                ),
                onSendReply: (content, refMessage, files) => conversationCubit.sendReply(
                  content,
                  refMessage,
                  files: files,
                  limits: messagingBloc.state.messagingConfig.chatAttachments,
                ),
                onResendChanged: (entry, content, files) => conversationCubit.resendChanged(
                  entry,
                  content,
                  files: files,
                  limits: messagingBloc.state.messagingConfig.chatAttachments,
                ),
                onSendForward: (content, refMessage) => conversationCubit.sendForward(refMessage),
                onSendEdit: (content, refMessage) => conversationCubit.sendEdit(content, refMessage),
                onDelete: (refMessage) => conversationCubit.deleteMessage(refMessage),
                onRetryFailed: conversationCubit.retryFailed,
                onDiscardFailed: conversationCubit.discardFailed,
                userReadedUntilUpdate: (until) => conversationCubit.userReadedUntilUpdate(until),
                onFetchHistory: conversationCubit.fetchHistory,
                onDiscardUnsent: conversationCubit.discardMessage,
                attachments: messagingBloc.state.messagingConfig.chatAttachments,
                onNotify: (notification) => context.read<NotificationsBloc>().add(NotificationsSubmitted(notification)),
              );
            }

            if (state is CVSError) {
              return NoDataPlaceholder(
                content: Text(context.l10n.messaging_Conversation_failure),
                actions: [
                  TextButton(onPressed: conversationCubit.restart, child: Text(context.l10n.messaging_ActionBtn_retry)),
                ],
              );
            }

            return const Center(child: CircularProgressIndicator());
          },
        ),
      ),
    );
  }

  Widget dialogTitle(String participant) {
    return ContactInfoBuilder(
      source: ContactSourceId(ContactSourceType.external, participant),
      builder: (context, contact) {
        final colorScheme = Theme.of(context).colorScheme;
        final hybridPresenceSupport = PresenceViewParams.of(context).hybridPresenceSupport;
        const nameTextStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.bold);
        const noteTextStyle = TextStyle(fontSize: 10);

        return switch ((hybridPresenceSupport, contact)) {
          (_, null) => Text(
            context.l10n.messaging_ParticipantName_unknown,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: nameTextStyle,
          ),
          (false, Contact contact) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (contact.thumbnail != null || contact.thumbnailUrl != null) ...[
                LeadingAvatar(
                  username: contact.displayTitle,
                  thumbnail: contact.thumbnail,
                  thumbnailUrl: contact.thumbnailUrl,
                  style: LeadingAvatarStyle(
                    backgroundColor: colorScheme.primaryFixedDim,
                    initialsTextStyle: TextStyle(color: colorScheme.onPrimary),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Column(
                  children: [
                    Text(contact.displayTitle, maxLines: 1, overflow: TextOverflow.fade, style: nameTextStyle),
                    if (contact.registered == true)
                      Text(
                        context.l10n.messaging_ConversationScreen_titleAvailable,
                        style: const TextStyle(fontSize: 12),
                      ),
                  ],
                ),
              ),
            ],
          ),
          (true, Contact contact) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LeadingAvatar(
                username: contact.displayTitle,
                thumbnail: contact.thumbnail,
                thumbnailUrl: contact.thumbnailUrl,
                badge: AvatarStatusBadge.ofContact(contact),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  children: [
                    Text(
                      '${contact.displayTitle} ${contact.presenceInfo.primaryStatusIcon ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      style: nameTextStyle,
                    ),
                    if (contact.presenceInfo.primaryNote?.isNotEmpty ?? false)
                      Text(
                        '${contact.presenceInfo.primaryNote}',
                        style: noteTextStyle,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                      ),
                  ],
                ),
              ),
            ],
          ),
        };
      },
    );
  }

  Widget textTitle(String name) {
    return Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    );
  }
}
