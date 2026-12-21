import 'package:material_ui/material_ui.dart';

/// A waveform as upright bars across the width it is given: of a voice
/// message in a bubble, with the part already played in another colour, and
/// of a recording as it runs.
class WaveformBars extends StatelessWidget {
  const WaveformBars({required this.bars, this.played = 0, this.height = 28, this.color, this.playedColor, super.key});

  /// The height of each bar, 0 to 1.
  final List<double> bars;

  /// The share of the bars drawn as played, 0 to 1.
  final double played;
  final double height;

  /// Of the bars not played yet; by default a faint tone of the text.
  final Color? color;

  /// Of the bars played; by default the primary colour.
  final Color? playedColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: height,
      child: CustomPaint(
        size: Size.infinite,
        painter: _WaveformPainter(
          bars: bars,
          played: played.clamp(0.0, 1.0),
          color: color ?? colorScheme.onSurface.withValues(alpha: 0.45),
          playedColor: playedColor ?? colorScheme.primary,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({required this.bars, required this.played, required this.color, required this.playedColor});

  final List<double> bars;
  final double played;
  final Color color;
  final Color playedColor;

  /// A silent moment is still a mark: the wave is a line, not a gap.
  static const _minBarHeight = 3.0;

  /// The bars are drawn against the loudest of them, not against the loudest
  /// a microphone can give: speech in a quiet room fills a small part of
  /// that, and drawn as it is the wave is a row of dots. A recording of
  /// silence is not blown up into a wave: its peak counts as this at least.
  static const _leastPeak = 0.25;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty || size.width <= 0) return;

    final step = size.width / bars.length;
    final barWidth = step * 0.6;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final playedBars = (played * bars.length).round();
    var peak = _leastPeak;
    for (final bar in bars) {
      if (bar > peak) peak = bar;
    }

    for (var i = 0; i < bars.length; i++) {
      final barHeight = ((bars[i] / peak).clamp(0.0, 1.0) * size.height).clamp(_minBarHeight, size.height);
      final left = i * step + (step - barWidth) / 2;
      paint.color = i < playedBars ? playedColor : color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, (size.height - barHeight) / 2, barWidth, barHeight),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.played != played ||
      oldDelegate.color != color ||
      oldDelegate.playedColor != playedColor;
}
