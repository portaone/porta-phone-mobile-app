import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The track of an audio clip drawn as its waveform: one bar per slice of the
/// recording, the part already played in [ColorScheme.primary], the rest
/// muted. A tap or a drag on it moves playback there.
///
/// Without [peaks] - the recording has not been loaded yet, so nobody knows
/// its shape - the bars are drawn as a dotted line of the same length, and
/// they grow into the waveform once the peaks are known, without the track
/// moving.
///
/// For a screen reader it is a slider: [semanticValueOf] says a position in
/// words, and increase and decrease move it by [semanticStep].
class AudioWaveform extends StatelessWidget {
  const AudioWaveform({
    super.key,
    required this.position,
    required this.duration,
    this.peaks,
    this.onSeek,
    this.height = 32,
    this.semanticLabel,
    this.semanticValueOf,
    this.semanticStep = const Duration(seconds: 5),
  });

  /// Where playback stands.
  final Duration position;

  /// How long the clip is; null while nobody knows. Seeking needs it, so the
  /// track does not respond without it.
  final Duration? duration;

  /// The loudness of the recording from its start to its end, each value from
  /// 0 to 1; resampled to the number of bars that fit. Null draws the dotted
  /// line.
  final List<double>? peaks;

  /// Null makes the track read-only: it shows progress and takes no input.
  final ValueChanged<Duration>? onSeek;

  final double height;

  final String? semanticLabel;

  /// A position in words - a drawn `0:12` read out is a time of day. Said for
  /// where playback stands and for where increase and decrease would move it.
  final String Function(Duration position)? semanticValueOf;

  final Duration semanticStep;

  static const barWidth = 3.0;
  static const _minGap = 2.0;
  static const _dotHeight = 3.0;

  double get _progress {
    final total = duration?.inMilliseconds ?? 0;
    if (total <= 0) return 0;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  void _seekTo(double dx, double width) {
    final total = duration;
    final onSeek = this.onSeek;
    if (total == null || onSeek == null || width <= 0) return;
    final fraction = (dx / width).clamp(0.0, 1.0);
    onSeek(Duration(milliseconds: (total.inMilliseconds * fraction).round()));
  }

  Duration _stepped(Duration total, int sign) {
    final next = position + semanticStep * sign;
    return next < Duration.zero ? Duration.zero : (next > total ? total : next);
  }

  void _step(int sign) {
    final total = duration;
    final onSeek = this.onSeek;
    if (total == null || onSeek == null) return;
    onSeek(_stepped(total, sign));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final interactive = onSeek != null && duration != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final paint = CustomPaint(
          size: Size(width, height),
          painter: _WaveformPainter(
            bars: _bars(width),
            progress: _progress,
            played: colorScheme.primary,
            rest: peaks == null ? colorScheme.outlineVariant : colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
          ),
        );
        final valueOf = semanticValueOf;
        final total = duration;
        return Semantics(
          slider: interactive,
          label: semanticLabel,
          value: valueOf?.call(position),
          increasedValue: interactive && valueOf != null ? valueOf(_stepped(total!, 1)) : null,
          decreasedValue: interactive && valueOf != null ? valueOf(_stepped(total!, -1)) : null,
          onIncrease: interactive ? () => _step(1) : null,
          onDecrease: interactive ? () => _step(-1) : null,
          child: interactive
              ? GestureDetector(
                  // The slider's increase and decrease are what a screen
                  // reader uses; a bare tap on it would jump to its middle.
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) => _seekTo(details.localPosition.dx, width),
                  onHorizontalDragUpdate: (details) => _seekTo(details.localPosition.dx, width),
                  child: paint,
                )
              : paint,
        );
      },
    );
  }

  /// The height of every bar that fits into [width], from 0 to 1 of [height].
  List<double> _bars(double width) {
    final count = math.max(1, ((width + _minGap) / (barWidth + _minGap)).floor());
    final peaks = this.peaks;
    final dot = _dotHeight / height;
    if (peaks == null || peaks.isEmpty) return List.filled(count, dot);
    return List.generate(count, (i) {
      final from = (i * peaks.length / count).floor();
      final to = math.max(from + 1, ((i + 1) * peaks.length / count).floor());
      var loudest = 0.0;
      for (var k = from; k < to && k < peaks.length; k++) {
        loudest = math.max(loudest, peaks[k]);
      }
      return math.max(dot, loudest.clamp(0.0, 1.0));
    });
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({required this.bars, required this.progress, required this.played, required this.rest});

  final List<double> bars;
  final double progress;
  final Color played;
  final Color rest;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    const w = AudioWaveform.barWidth;
    final gap = bars.length > 1 ? (size.width - w * bars.length) / (bars.length - 1) : 0.0;
    final playedBars = (progress * bars.length).round();
    final paint = Paint();
    for (var i = 0; i < bars.length; i++) {
      final h = bars[i] * size.height;
      final left = i * (w + gap);
      paint.color = i < playedBars ? played : rest;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(left, (size.height - h) / 2, w, h), const Radius.circular(w / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress || old.played != played || old.rest != rest || !_sameBars(old.bars, bars);

  static bool _sameBars(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
