import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

/// The player of a recorded call, in its opened row: an [AudioClipView] whose
/// recording is fetched on its first play; the player keeps it where it can.
class CallRecordingClip extends StatelessWidget {
  const CallRecordingClip({
    required this.recordingId,
    required this.length,
    required this.caption,
    super.key,
    this.leadingWidth = AudioPlayButton.defaultSide,
    this.trackGap = AudioClip.defaultTrackGap,
  });

  final String recordingId;

  /// How long the call lasted, which the recording is until it is loaded.
  final Duration length;

  /// What the mini player says about the recording while its row is not in
  /// view.
  final AudioClipCaption caption;

  /// See [AudioClip.leadingWidth]: the row's avatar column.
  final double leadingWidth;

  /// See [AudioClip.trackGap]: from the avatar column to the row's text.
  final double trackGap;

  /// The id of the recording [recordingId] in the session's player, apart
  /// from the ids of voicemail messages.
  static String clipIdOf(String recordingId) => 'recording:$recordingId';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final recordings = context.read<CallRecordingsRepository>();
    final key = '$recordingId.mp3';
    final id = clipIdOf(recordingId);
    return AudioClipView(
      id: id,
      length: length,
      labels: AudioClipLabels(
        play: l10n.audioClip_SemanticsLabel_play,
        pause: l10n.audioClip_SemanticsLabel_pause,
        playAgain: l10n.audioClip_SemanticsLabel_playAgain,
        retry: l10n.audioClip_Label_retry,
        loading: l10n.audioClip_SemanticsLabel_loading,
        error: l10n.audioClip_Label_playbackError,
      ),
      positionValue: l10n.audioClip_SemanticsValue_position,
      onLoadPeaks: (service) => service.loadPeaks(id: id, shelf: AudioClipShelf.callRecordings, cacheKey: key),
      onPlay: (service) => unawaited(
        service.playFetched(
          id: id,
          fetch: () => recordings.recording(recordingId),
          shelf: AudioClipShelf.callRecordings,
          cacheKey: key,
          caption: caption,
        ),
      ),
      buttonIdentifier: callRecordingPlaybackId,
      retryIdentifier: callRecordingRetryId,
      leadingWidth: leadingWidth,
      trackGap: trackGap,
    );
  }
}
