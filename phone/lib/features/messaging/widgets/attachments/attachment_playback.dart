import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'attachment_playback_button.dart';
import 'attachment_playback_controller.dart';

/// What a voice message and an audio file of a bubble share: the one press
/// that plays and pauses. A sound is small and is played from the device: the
/// first press downloads it, then hands it to the conversation's player, which
/// plays one sound at a time.
mixin AttachmentPlayback<T extends StatefulWidget> on State<T> {
  late final _attachmentsRepository = context.read<AttachmentsRepository>();

  /// The sound this widget plays.
  MessageAttachment get attachment;

  bool _fetching = false;
  bool _fetchFailed = false;

  /// Whether the player holds this sound, playing or paused.
  bool isActive(AttachmentPlaybackController controller) => controller.activeId == attachment.id;

  bool isPlaying(AttachmentPlaybackController controller) => isActive(controller) && controller.isPlaying;

  /// What a press of the control does: [togglePlayback], or nothing - the
  /// control is off - while a call has the sound.
  VoidCallback? onPlaybackPressed(AttachmentPlaybackController controller) =>
      controller.soundTaken ? null : togglePlayback;

  /// The sound is on its way to the device or into the player.
  bool isLoading(AttachmentPlaybackController controller) =>
      _fetching || (isActive(controller) && controller.isLoading);

  /// The last press ended in nothing: the sound was not downloaded or the
  /// player could not read it. The next press tries again.
  bool hasFailed(AttachmentPlaybackController controller) =>
      _fetchFailed || (isActive(controller) && controller.error != null);

  Future<void> togglePlayback() async {
    final controller = context.read<AttachmentPlaybackController>();
    // While a call has the sound nothing is started, nor downloaded to be.
    if (_fetching || controller.soundTaken) return;

    if (isActive(controller) && controller.error == null) {
      // A sound played to its end is still held, and plays again from its start.
      unawaited(controller.isPlaying ? controller.pause() : controller.resume());
      return;
    }

    setState(() {
      _fetching = true;
      _fetchFailed = false;
    });
    try {
      if (_attachmentsRepository.file(attachment.id) == null) await _attachmentsRepository.fetchFile(attachment.id);
      // Under a name the platform's player can tell the format by.
      final file = await _attachmentsRepository.playable(attachment);
      if (!mounted) return;
      if (file == null) throw StateError('The file of the attachment is gone');
      // Not awaited: it ends when the sound does.
      unawaited(controller.play(id: attachment.id, uri: Uri.file(file.path), isLocal: true));
    } catch (_) {
      _fetchFailed = true;
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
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
