import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/features/messaging/features/conversations/view/conversations_screen_styles.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// A group MMS conversation: its messages with their senders' numbers, the
/// reply field (or the notice that the group is too big to reply to), and the
/// group's info behind the title.
class GroupMmsConversationScreen extends StatelessWidget {
  const GroupMmsConversationScreen({super.key});

  void _onState(BuildContext context, GroupMmsConversationState state) {
    if (state.status == GroupMmsConversationStatus.left) {
      context.router.navigate(const MainScreenPageRoute(children: [ConversationsScreenPageRoute()]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final messagingState = context.read<MessagingBloc>().state;
    final userId = messagingState.userId;
    final senderRules = messagingState.messagingConfig.senderRules;

    return BlocConsumer<GroupMmsConversationCubit, GroupMmsConversationState>(
      listenWhen: (previous, current) => previous.status != current.status,
      listener: _onState,
      builder: (context, state) {
        return UserSmsNumbersBuilder(
          builder: (context, List<String> userNumbers, {required loading}) {
            if (loading) return const SizedBox();

            final title = GroupMmsConversation.numbersTitle(state.numbers, userNumbers);
            // The reply goes from the first of the user's numbers in the group
            // that may send group messages, not merely the first of them.
            final userNumber = GroupMmsConversation.senderNumber(
              state.numbers,
              userNumbers,
              canSend: senderRules.canSendGroupMms,
            );

            return Scaffold(
              extendBodyBehindAppBar: true,
              appBar: AppBar(
                centerTitle: true,
                flexibleSpace: BlurredSurface.fromStyle(
                  Theme.of(context).extension<ConversationsScreenStyles>()?.primary?.appBarBlurredSurface,
                ),
                backgroundColor: Theme.of(context).appBarTheme.backgroundColor ?? Colors.transparent,
                title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                actions: [
                  // Nothing to show until the group exists on the core.
                  if (state.conversation != null)
                    GroupMmsInfoButton(onPressed: () => _openInfo(context, userNumbers, senderRules)),
                ],
              ),
              // Anchor of the screen: a group looks like a one-to-one thread.
              body: SemanticId(
                identifier: groupMmsConversationScreenId,
                child: _Body(
                  state: state,
                  userId: userId,
                  userNumbers: userNumbers,
                  userNumber: userNumber,
                  senderAllowed: userNumber == null || senderRules.canSendGroupMms(userNumber),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openInfo(BuildContext context, List<String> userNumbers, SmsSenderRules senderRules) {
    final cubit = context.read<GroupMmsConversationCubit>();
    final userSettingsCubit = context.read<ConversationUserSettingsCubit?>();
    final muteAvailable = context.read<FeatureAccess>().conversationMuteAvailable;
    final mediaAvailable = context.read<MessagingBloc>().state.messagingConfig.groupMmsAttachments != null;
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);

    // The sheet is a route of its own, so what it reads from this screen's
    // scope goes with it, as for the chat info.
    Widget provide(Widget child) {
      final withConversation = BlocProvider.value(value: cubit, child: child);
      if (userSettingsCubit == null) return withConversation;
      return BlocProvider.value(value: userSettingsCubit, child: withConversation);
    }

    context.showModalBottomSheet(
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => provide(
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: BlocBuilder<GroupMmsConversationCubit, GroupMmsConversationState>(
            builder: (sheetContext, state) {
              final conversation = state.conversation;
              if (conversation == null) return const SizedBox();

              final userSettings = sheetContext.watch<ConversationUserSettingsCubit?>()?.state;
              final mute = userSettings?.activeGroupMmsConversationMute(conversation.id) ?? NotificationMute.none;
              return GroupMmsInfoView(
                otherNumbers: conversation.otherNumbers(userNumbers),
                // The number a reply goes from, as the screen chooses it.
                userNumber: conversation.userNumber(userNumbers, canSend: senderRules.canSendGroupMms),
                timeFormat: appTime.hourMinuteFormat(locale),
                dateFormat: appTime.dayMonthFormat(locale),
                mute: muteAvailable ? mute : null,
                onMuteChoice: (choice) => choice.dispatch(mute: cubit.muteFor, unmute: cubit.unmute),
                onDelete: () => _deleteFromSheet(sheetContext, cubit),
                onOpenMedia: mediaAvailable
                    ? () => openConversationMedia(sheetContext, ConversationKind.groupMms, conversation.id)
                    : null,
              );
            },
          ),
        ),
      ),
    );
  }

  void _deleteFromSheet(BuildContext sheetContext, GroupMmsConversationCubit cubit) {
    Navigator.of(sheetContext).pop();
    cubit.deleteForMe();
  }
}

/// The app bar button that opens the group's info.
class GroupMmsInfoButton extends StatelessWidget {
  const GroupMmsInfoButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      label: context.l10n.messaging_GroupInfo_title,
      identifier: groupMmsInfoOpenId,
      child: IconButton(icon: const Icon(Icons.info_outline), onPressed: onPressed),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.userId,
    required this.userNumbers,
    required this.userNumber,
    required this.senderAllowed,
  });

  final GroupMmsConversationState state;
  final String userId;
  final List<String> userNumbers;
  final String? userNumber;
  final bool senderAllowed;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GroupMmsConversationCubit>();

    switch (state.status) {
      case GroupMmsConversationStatus.ready:
        return GroupMmsMessageListView(
          tenantId: context.read<SessionRepository>().getCurrent().tenantId,
          userId: userId,
          userNumbers: userNumbers,
          userNumber: userNumber,
          readOnly: state.readOnly,
          senderAllowed: senderAllowed,
          messages: state.messages,
          outboxMessages: state.outboxMessages,
          readCursors: state.readCursors,
          fetchingHistory: state.fetchingHistory,
          historyEndReached: state.historyEndReached,
          onSendMessage: (content, fromNumber, files) => cubit.sendMessage(
            content,
            fromNumber,
            files: files,
            limits: context.read<MessagingBloc>().state.messagingConfig.groupMmsAttachments?.forSender(fromNumber),
          ),
          userReadUntilUpdate: cubit.userReadUntilUpdate,
          onFetchHistory: cubit.fetchHistory,
          onRetry: cubit.retryFailed,
          onDiscard: cubit.discardFailed,
          onResendChanged: (entry, content, files) => cubit.resendChanged(
            entry,
            content,
            files: files,
            limits: context.read<MessagingBloc>().state.messagingConfig.groupMmsAttachments?.forSender(
              entry.fromPhoneNumber,
            ),
          ),
          attachments: context.read<MessagingBloc>().state.messagingConfig.groupMmsAttachments?.forSender(userNumber),
          onNotify: (notification) => context.read<NotificationsBloc>().add(NotificationsSubmitted(notification)),
        );
      case GroupMmsConversationStatus.error:
        return NoDataPlaceholder(
          content: Text(context.l10n.messaging_Conversation_failure),
          actions: [
            SemanticAction(
              identifier: groupMmsConversationRetryId,
              child: TextButton(onPressed: cubit.restart, child: Text(context.l10n.messaging_ActionBtn_retry)),
            ),
          ],
        );
      case GroupMmsConversationStatus.loading:
      case GroupMmsConversationStatus.left:
        return const Center(child: CircularProgressIndicator());
    }
  }
}
