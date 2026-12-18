import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

/// A group MMS conversation, opened by its [conversationId] (the list, a push)
/// or by its [numbers] when the user starts one: the group of that set is
/// shown if it is stored already, and made by the first message otherwise.
@RoutePage()
class GroupMmsConversationScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const GroupMmsConversationScreenPage({this.conversationId, this.numbers = const []});

  final int? conversationId;

  /// Every number of a new group, the user's sender number included.
  final List<String> numbers;

  @override
  Widget build(BuildContext context) {
    final notificationsBloc = context.read<NotificationsBloc>();

    return MultiProvider(
      key: ValueKey((conversationId, numbers.join(','))),
      providers: [
        BlocProvider(
          create: (context) => GroupMmsConversationCubit(
            context.read<MessagingBloc>().state.client,
            context.read<GroupMmsRepository>(),
            context.read<GroupMmsOutboxRepository>(),
            context.read<ConversationOutboxRepository>(),
            conversationId: conversationId,
            numbers: numbers,
            attachmentsOutboxRepository: context.read<AttachmentsOutboxRepository>(),
            submitNotification: (n) => notificationsBloc.add(NotificationsSubmitted(n)),
          ),
        ),
        // The one player of the conversation's voice messages and audio
        // files, as on a chat's page: one sound at a time, and it goes with
        // the screen.
        ChangeNotifierProvider(
          create: (context) => AudioPlaybackController(appLifecycle: context.read<AppLifecycle>()),
        ),
      ],
      // A call takes the sound: what plays stops when one starts.
      child: BlocListener<CallBloc, CallState>(
        listenWhen: (previous, current) => !previous.isActive && current.isActive,
        listener: (context, _) => context.read<AudioPlaybackController>().stop(),
        child: const GroupMmsConversationScreen(),
      ),
    );
  }
}
