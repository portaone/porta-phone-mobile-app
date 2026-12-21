import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';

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
    return BlocProvider(
      key: ValueKey((kind, conversationId)),
      create: (context) => ConversationMediaCubit(
        context.read<MessagingBloc>().state.client,
        kind: kind,
        conversationId: conversationId,
      ),
      child: const AttachmentPlaybackScope(child: ConversationMediaScreen()),
    );
  }
}

/// Opens the media of the conversation [conversationId] of [kind].
void openConversationMedia(BuildContext context, ConversationKind kind, int conversationId) {
  context.router.push(ConversationMediaScreenPageRoute(kind: kind, conversationId: conversationId));
}
