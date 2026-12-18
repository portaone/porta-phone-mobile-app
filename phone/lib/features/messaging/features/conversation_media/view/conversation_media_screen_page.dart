import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/services.dart';

/// All pictures, videos and files of one conversation of any [kind], read
/// from the core.
@RoutePage()
class ConversationMediaScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const ConversationMediaScreenPage({required this.kind, required this.conversationId});

  final ConversationKind kind;
  final int conversationId;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      key: ValueKey((kind, conversationId)),
      providers: [
        BlocProvider(
          create: (context) => ConversationMediaCubit(
            context.read<MessagingBloc>().state.client,
            kind: kind,
            conversationId: conversationId,
          ),
        ),
        // The player of the audio files of the list, as on a conversation's
        // page: one sound at a time, and it goes with the screen.
        ChangeNotifierProvider(
          create: (context) => AudioPlaybackController(appLifecycle: context.read<AppLifecycle>()),
        ),
      ],
      // A call takes the sound: what plays stops when one starts.
      child: BlocListener<CallBloc, CallState>(
        listenWhen: (previous, current) => !previous.isActive && current.isActive,
        listener: (context, _) => context.read<AudioPlaybackController>().stop(),
        child: const ConversationMediaScreen(),
      ),
    );
  }
}

/// Opens the media of the conversation [conversationId] of [kind].
void openConversationMedia(BuildContext context, ConversationKind kind, int conversationId) {
  context.router.push(ConversationMediaScreenPageRoute(kind: kind, conversationId: conversationId));
}
