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
class SmsConversationScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const SmsConversationScreenPage({required this.firstNumber, required this.secondNumber, this.recipientId});

  final String firstNumber;
  final String secondNumber;
  final String? recipientId;

  @override
  Widget build(BuildContext context) {
    final creds = (firstNumber: firstNumber, secondNumber: secondNumber, recipientId: recipientId);

    final screen = MultiProvider(
      key: ValueKey(creds),
      providers: [
        BlocProvider(
          create: (context) => SmsConversationCubit(
            creds,
            context.read<MessagingBloc>().state.client,
            context.read<SmsRepository>(),
            context.read<SmsOutboxRepository>(),
            context.read<ConversationOutboxRepository>(),
            attachmentsOutboxRepository: context.read<AttachmentsOutboxRepository>(),
            submitNotification: (n) => context.read<NotificationsBloc>().add(NotificationsSubmitted(n)),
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
        child: const SmsConversationScreen(),
      ),
    );

    return screen;
  }
}
