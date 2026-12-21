import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/services/attachment_playback_controller.dart';

/// The player of the sounds of one screen of the messaging feature - a
/// conversation, the media of a conversation - for everything below it.
///
/// One player per screen plays one sound at a time and goes with the screen:
/// the controller is built here and disposed when this widget leaves the tree.
/// A call takes the sound, so what plays stops the moment a call becomes
/// active.
class AttachmentPlaybackScope extends StatelessWidget {
  const AttachmentPlaybackScope({super.key, required this.child, this.create});

  final Widget child;

  /// Builds the player; by default one over the device's audio. Tests give
  /// one over a fake player.
  final AttachmentPlaybackController Function(BuildContext context)? create;

  AttachmentPlaybackController _create(BuildContext context) {
    return create?.call(context) ?? AttachmentPlaybackController(appLifecycle: context.read<AppLifecycle>());
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: _create,
      child: BlocListener<CallBloc, CallState>(
        listenWhen: (previous, current) => !previous.isActive && current.isActive,
        listener: (context, _) => context.read<AttachmentPlaybackController>().stop(),
        child: child,
      ),
    );
  }
}
