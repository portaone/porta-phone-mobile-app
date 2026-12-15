import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class ConversationsList extends StatefulWidget {
  const ConversationsList({required this.selectedTab, super.key});

  final ConversationsTab selectedTab;

  @override
  State<ConversationsList> createState() => _ConversationsListState();
}

class _ConversationsListState extends State<ConversationsList> {
  late final messagingBloc = context.read<MessagingBloc>();

  @override
  Widget build(BuildContext context) {
    final timeOrDateFormat = context.read<AppTime>().timeOrDateFormat(Localizations.localeOf(context));
    late final chats = BlocBuilder<ChatConversationsCubit, ChatConversationsState>(
      builder: (context, state) {
        if (state.initialising) return const Center(child: CircularProgressIndicator());

        final search = context.watch<ConversationsSearchCubit>().state;
        final drafts = state.draftsMatching(search);
        final conversationsToShow = state.conversationsMatching(search);
        if (drafts.isEmpty && conversationsToShow.isEmpty) {
          return Center(child: Text(context.l10n.messaging_ConversationsScreen_empty));
        }

        final userId = messagingBloc.state.userId;
        return ListView(
          children: [
            for (final draft in drafts) ChatDraftTile(draft: draft, key: ValueKey(draft)),
            for (final e in conversationsToShow)
              FadeIn(
                child: ChatConversationsTile(
                  conversation: e.chat,
                  lastMessage: e.message,
                  userId: userId,
                  timeOrDateFormat: timeOrDateFormat,
                  key: ValueKey(e),
                ),
              ),
          ],
        );
      },
    );

    late final smses = BlocBuilder<SmsConversationsCubit, SmsConversationsState>(
      builder: (context, state) {
        if (state.initialising) return const Center(child: CircularProgressIndicator());

        final search = context.watch<ConversationsSearchCubit>().state;
        final drafts = state.draftsMatching(search);
        final items = state.itemsMatching(search);
        if (drafts.isEmpty && items.isEmpty) {
          return Center(child: Text(context.l10n.messaging_ConversationsScreen_empty));
        }

        final userId = messagingBloc.state.userId;
        return ListView(
          children: [
            for (final draft in drafts) SmsDraftTile(draft: draft, key: ValueKey(draft)),
            for (final item in items)
              FadeIn(
                child: switch (item) {
                  SmsListConversation(:final conversation, :final lastMessage) => SmsConversationsTile(
                    conversation: conversation,
                    lastMessage: lastMessage,
                    userId: userId,
                    timeOrDateFormat: timeOrDateFormat,
                    key: ValueKey(item),
                  ),
                  SmsListGroup(:final conversation, :final lastMessage) => GroupMmsConversationsTile(
                    conversation: conversation,
                    lastMessage: lastMessage,
                    timeOrDateFormat: timeOrDateFormat,
                    key: ValueKey(item),
                  ),
                },
              ),
          ],
        );
      },
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 0),
      switchInCurve: Curves.easeOutExpo,
      switchOutCurve: Curves.easeInExpo,
      child: switch (widget.selectedTab) {
        ConversationsTab.chat => chats,
        ConversationsTab.sms => smses,
      },
      transitionBuilder: (child, animation) {
        final reverse = widget.selectedTab == ConversationsTab.sms;

        final begin = Offset(reverse ? 1.0 : -1.0, 0);
        const end = Offset(0, 0);

        return SlideTransition(
          position: animation.drive(Tween(begin: begin, end: end)),
          child: child,
        );
      },
    );
  }
}
