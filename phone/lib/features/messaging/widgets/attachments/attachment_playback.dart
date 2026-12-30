import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/models/models.dart';

import 'attachment_playback_button.dart';
import 'attachment_playback_controller.dart';

/// What a voice message and an audio file of a bubble share: the one press
/// that plays and pauses. The sound goes to the conversation's player, which
/// plays one sound at a time, from the device when it is there and from its
/// link otherwise, kept as it is played.
mixin AttachmentPlayback<T extends StatefulWidget> on State<T> {
  /// The sound this widget plays.
  MessageAttachment get attachment;

  /// Whether the player holds this sound, playing or paused.
  bool isActive(AttachmentPlaybackController controller) => controller.activeId == attachment.id;

  bool isPlaying(AttachmentPlaybackController controller) => isActive(controller) && controller.isPlaying;

  /// What a press of the control does: [togglePlayback], or nothing - the
  /// control is off - while a call has the sound.
  VoidCallback? onPlaybackPressed(AttachmentPlaybackController controller) =>
      controller.soundTaken ? null : togglePlayback;

  /// The sound is on its way into the player.
  bool isLoading(AttachmentPlaybackController controller) => isActive(controller) && controller.isLoading;

  /// The last press ended in nothing: the player could not read the sound.
  /// The next press tries again.
  bool hasFailed(AttachmentPlaybackController controller) => isActive(controller) && controller.error != null;

  void togglePlayback() {
    final controller = context.read<AttachmentPlaybackController>();
    // While a call has the sound nothing is started.
    if (controller.soundTaken) return;
    if (isActive(controller) && controller.error == null) {
      // A sound played to its end is still held, and plays again from its start.
      unawaited(controller.isPlaying ? controller.pause() : controller.resume());
      return;
    }
    // Not awaited: the player tells of the sound from here on.
    unawaited(controller.play(attachment));
  }
}

/// The play and pause control of a sound of a bubble, or the mark of one on
/// its way: what [AttachmentPlayback] says of its sound.
class AttachmentPlaybackControl extends StatelessWidget {
  const AttachmentPlaybackControl({super.key, required this.loading, required this.playing, required this.onPressed});

  final bool loading;
  final bool playing;

  /// Null turns the control off.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const SizedBox.square(
        dimension: 40,
        child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 3)),
      );
    }
    return AttachmentPlaybackButton(playing: playing, onPressed: onPressed);
  }
}
