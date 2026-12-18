import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

@RoutePage()
class ChatConversationScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const ChatConversationScreenPage({this.participantId, this.chatId});

  final String? participantId;
  final int? chatId;

  @override
  Widget build(BuildContext context) {
    final creds = (chatId: chatId, participantId: participantId);

    final screen = MultiProvider(
      key: ValueKey(creds),
      providers: [
        BlocProvider(
          create: (context) => ConversationCubit(
            creds,
            context.read<MessagingBloc>().state.client,
            context.read<ChatsRepository>(),
            context.read<ChatsOutboxRepository>(),
            context.read<ConversationOutboxRepository>(),
            attachmentsOutboxRepository: context.read<AttachmentsOutboxRepository>(),
            submitNotification: (n) => context.read<NotificationsBloc>().add(NotificationsSubmitted(n)),
          )..init(),
        ),
        // The one player of the conversation's voice messages and audio
        // files: one sound at a time, and it goes with the screen.
        ChangeNotifierProvider(
          create: (context) => AudioPlaybackController(appLifecycle: context.read<AppLifecycle>()),
        ),
      ],
      // A call takes the sound: what plays stops when one starts.
      child: BlocListener<CallBloc, CallState>(
        listenWhen: (previous, current) => !previous.isActive && current.isActive,
        listener: (context, _) => context.read<AudioPlaybackController>().stop(),
        child: const ChatConversationScreen(),
      ),
    );

    return screen;
  }
}
