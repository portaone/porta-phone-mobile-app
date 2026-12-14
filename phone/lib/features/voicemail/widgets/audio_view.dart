import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/services/services.dart';

import '../models/models.dart';

/// The player of one voicemail message in its row: an [AudioClipView] that
/// plays the message's audio from the mailbox, cached on the phone.
class AudioView extends StatelessWidget {
  const AudioView({
    required this.path,
    super.key,
    this.cacheKey,
    this.length,
    this.onPlaybackStarted,
    this.caption,
    this.leadingWidth = AudioPlayButton.defaultSide,
    this.trackGap = AudioClip.defaultTrackGap,
  });

  final String path;
  final String? cacheKey;

  /// How long the message is, as the mailbox listed it; null when it did not
  /// say.
  final Duration? length;

  final VoidCallback? onPlaybackStarted;

  /// What a view away from the row says about this message: its title and
  /// subtitle.
  final AudioClipCaption? caption;

  /// See [AudioClip.leadingWidth]: the row's avatar column.
  final double leadingWidth;

  /// See [AudioClip.trackGap]: from the avatar column to the row's text.
  final double trackGap;

  String get _id => cacheKey ?? path;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final vmContext = context.read<VoicemailScreenContext>();
    return AudioClipView(
      id: _id,
      length: length,
      labels: AudioClipLabels(
        play: l10n.audioClip_SemanticsLabel_play,
        pause: l10n.audioClip_SemanticsLabel_pause,
        playAgain: l10n.audioClip_SemanticsLabel_playAgain,
        retry: l10n.voicemail_Label_retry,
        loading: l10n.voicemail_SemanticsLabel_loading,
        error: l10n.voicemail_Label_playbackError,
      ),
      positionValue: l10n.audioClip_SemanticsValue_position,
      onLoadPeaks: (service) => service.loadPeaks(
        id: _id,
        uri: Uri.parse(path),
        cacheBasePath: vmContext.mediaCacheBasePath,
        cacheKey: cacheKey,
      ),
      onPlay: (service) => _play(service, vmContext),
      buttonIdentifier: voicemailPlaybackId,
      retryIdentifier: voicemailRetryId,
      leadingWidth: leadingWidth,
      trackGap: trackGap,
    );
  }

  void _play(AudioPlaybackService service, VoicemailScreenContext vmContext) {
    onPlaybackStarted?.call();
    unawaited(
      service.play(
        id: _id,
        uri: Uri.parse(path),
        headers: vmContext.mediaHeaders,
        cacheBasePath: vmContext.mediaCacheBasePath,
        cacheKey: cacheKey,
        isLocal: path.isLocalPath,
        caption: caption,
      ),
    );
  }
}
