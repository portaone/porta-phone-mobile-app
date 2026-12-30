import 'dart:ui';

/// Where the pictures and videos of one message stand in its bubble: aligned
/// rows. A row holds one to three tiles of one height, each as wide as its
/// proportions ask, the row stretched to the full width; every tile stays in
/// sight, so each can show its own progress and its own failure.
///
/// [ratios] are width over height of each item as it is shown, in the order
/// of the message; an item that does not say its size is taken as a square.
/// Answers one rectangle per item, in that order, within [width].
List<Rect> albumLayout(List<double?> ratios, double width, {double spacing = 2}) {
  if (ratios.isEmpty || width <= 0) return const [];

  // A panorama or a strip would leave its neighbours a sliver, or take the
  // whole bubble: each item is laid out as no more extreme than this, and
  // shown cropped to the tile.
  final bounded = [for (final ratio in ratios) (ratio == null || ratio <= 0 ? 1.0 : ratio).clamp(_minRatio, _maxRatio)];

  // The height of a lone item follows its proportions within bounds.
  if (bounded.length == 1) {
    final height = (width / bounded.single).clamp(width * _minLoneHeight, width * _maxLoneHeight);
    return [Rect.fromLTWH(0, 0, width, height)];
  }

  final rows = _rowsOf(bounded, width, spacing);
  final rects = <Rect>[];
  var top = 0.0;
  var index = 0;
  for (final count in rows) {
    final row = bounded.sublist(index, index + count);
    final free = width - spacing * (count - 1);
    final sum = row.reduce((a, b) => a + b);
    final height = (free / sum).clamp(width * _minRowHeight, width * _maxRowHeight);
    var left = 0.0;
    for (var i = 0; i < count; i++) {
      // The last tile takes what is left, so the row ends at the edge
      // whatever the rounding.
      final tileWidth = i == count - 1 ? width - left : free * row[i] / sum;
      rects.add(Rect.fromLTWH(left, top, tileWidth, height));
      left += tileWidth + spacing;
    }
    top += height + spacing;
    index += count;
  }
  return rects;
}

/// The height of the whole album laid out by [albumLayout].
double albumHeight(List<Rect> rects) => rects.isEmpty ? 0 : rects.last.bottom;

const _minRatio = 0.5;
const _maxRatio = 2.5;
const _minLoneHeight = 0.5;
const _maxLoneHeight = 1.25;
const _minRowHeight = 0.25;
const _maxRowHeight = 0.9;
const _maxPerRow = 3;

/// The height a row is best at, as a share of the width.
const _idealRowHeight = 0.5;

/// How many items each row holds: of all ways to cut the items into rows of
/// one to three, the one whose rows come nearest the best height.
List<int> _rowsOf(List<double> ratios, double width, double spacing) {
  final count = ratios.length;
  // best[i]: the least cost of laying out the items from i on; take[i]: how
  // many of them the first row then holds.
  final best = List<double>.filled(count + 1, 0);
  final take = List<int>.filled(count + 1, 0);

  for (var from = count - 1; from >= 0; from--) {
    best[from] = double.infinity;
    var sum = 0.0;
    for (var n = 1; n <= _maxPerRow && from + n <= count; n++) {
      sum += ratios[from + n - 1];
      final height = (width - spacing * (n - 1)) / sum / width;
      final off = height - _idealRowHeight;
      final cost = off * off + best[from + n];
      if (cost < best[from]) {
        best[from] = cost;
        take[from] = n;
      }
    }
  }

  return [for (var from = 0; from < count; from += take[from]) take[from]];
}
