import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

/// The kit's [AudioMiniBar] over the session's [AudioPlaybackService]: the
/// clip that plays or is paused, on every screen.
///
/// Shown while a clip is playing, paused or on its way, on the screen it was
/// started on too - the bar is where its speed and loudspeaker are; gone once
/// the clip plays out, fails or is stopped. A clip that takes a download
/// keeps the bar up, so switching clips never closes and reopens it. Its
/// close stops the clip.
///
/// Once the bar is gone its strip still closes for a moment: the bar keeps
/// drawing what it last showed there, out of reach of a tap and of a screen
/// reader, rather than leave an empty band to shrink.
class NowPlayingBar extends StatefulWidget {
  const NowPlayingBar({super.key});

  /// Whether the bar is up for the state of [service].
  static bool shows(AudioPlaybackService service) =>
      service.activeId != null && service.error == null && !service.hasPlayedOut;

  @override
  State<NowPlayingBar> createState() => _NowPlayingBarState();
}

class _NowPlayingBarState extends State<NowPlayingBar> {
  /// What the bar showed last, drawn while its strip closes.
  AudioMiniBar? _last;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<AudioPlaybackService>();
    if (!NowPlayingBar.shows(service)) {
      final last = _last;
      return last == null ? const SizedBox.shrink() : IgnorePointer(child: ExcludeSemantics(child: last));
    }
    final caption = service.activeCaption;
    final l10n = context.l10n;

    return StreamBuilder<Duration>(
      stream: service.player.positionStream,
      builder: (context, snapshot) => _last = AudioMiniBar(
        title: caption?.title ?? '',
        subtitle: caption?.subtitle,
        playing: service.isPlaying,
        position: snapshot.data ?? Duration.zero,
        duration: service.player.duration,
        spokenTimes: _spokenTimes(l10n, snapshot.data ?? Duration.zero, service.player.duration),
        labels: AudioMiniBarLabels(
          region: l10n.audioClip_SemanticsLabel_nowPlaying,
          play: l10n.audioClip_SemanticsLabel_play,
          pause: l10n.audioClip_SemanticsLabel_pause,
          close: l10n.audioClip_SemanticsLabel_stopAndClose,
          speed: l10n.audioClip_SemanticsLabel_speed,
          loudspeaker: l10n.audioClip_Label_speaker,
        ),
        // Both are the session's, so a choice made for one clip holds for
        // the next.
        speed: l10n.audioClip_Label_speed(
          NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(service.speed),
        ),
        onSpeed: () => unawaited(service.cycleSpeed()),
        speedIdentifier: audioClipSpeedId,
        loudspeaker: service.route == AudioPlaybackRoute.loudspeaker,
        onLoudspeaker: !service.hasEarpiece
            ? null
            : () => unawaited(
                service.setRoute(
                  service.route == AudioPlaybackRoute.loudspeaker
                      ? AudioPlaybackRoute.earpiece
                      : AudioPlaybackRoute.loudspeaker,
                ),
              ),
        loudspeakerIdentifier: audioClipSpeakerId,
        onPlayPause: () => unawaited(service.isPlaying ? service.pause() : service.resume()),
        playPauseIdentifier: nowPlayingPlayPauseId,
        onClose: () => unawaited(service.stop()),
        closeIdentifier: nowPlayingCloseId,
        identifier: nowPlayingBarId,
        loading: service.isLoading,
      ),
    );
  }

  /// How far the clip has got, as the rows say it.
  static String _spokenTimes(AppLocalizations l10n, Duration position, Duration? duration) => duration == null
      ? spokenDuration(l10n, position)
      : l10n.audioClip_SemanticsValue_position(spokenDuration(l10n, position), spokenDuration(l10n, duration));
}
