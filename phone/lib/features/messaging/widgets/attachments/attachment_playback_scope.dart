import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'attachment_playback_controller.dart';

/// The player of the sounds of one screen of the messaging feature - a
/// conversation, the media of a conversation - for everything below it.
///
/// One player per screen plays one sound at a time and goes with the screen:
/// the controller is built here and disposed when this widget leaves the tree.
/// A call takes the sound: the scope tells the player so
/// (`AttachmentPlaybackController.soundTaken`), for a call that begins while
/// the screen is open and for one already under way when it opens, so what
/// plays stops and nothing is started until the call is over.
class AttachmentPlaybackScope extends StatelessWidget {
  const AttachmentPlaybackScope({super.key, required this.child, this.create});

  final Widget child;

  /// Builds the player; by default one over the device's audio. Tests give
  /// one over a fake player.
  final AttachmentPlaybackController Function(BuildContext context)? create;

  AttachmentPlaybackController _create(BuildContext context) {
    final controller =
        create?.call(context) ??
        AttachmentPlaybackController(
          appLifecycle: context.read<AppLifecycle>(),
          attachmentsRepository: context.read<AttachmentsRepository>(),
        );
    return controller..soundTaken = context.read<CallBloc>().state.isActive;
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: _create,
      child: BlocListener<CallBloc, CallState>(
        listenWhen: (previous, current) => previous.isActive != current.isActive,
        listener: (context, state) => context.read<AttachmentPlaybackController>().soundTaken = state.isActive,
        child: child,
      ),
    );
  }
}
