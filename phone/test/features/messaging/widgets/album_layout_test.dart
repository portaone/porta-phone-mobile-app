import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/album_layout.dart';

void main() {
  const width = 280.0;

  /// The rows of a layout: the tiles that share a top.
  List<List<Rect>> rowsOf(List<Rect> rects) {
    final rows = <List<Rect>>[];
    for (final rect in rects) {
      if (rows.isNotEmpty && rows.last.first.top == rect.top) {
        rows.last.add(rect);
      } else {
        rows.add([rect]);
      }
    }
    return rows;
  }

  test('nothing gives nothing', () {
    expect(albumLayout(const [], width), isEmpty);
    expect(albumHeight(const []), 0);
  });

  test('a lone picture keeps its proportions within bounds', () {
    expect(albumLayout(const [4 / 3], width).single, const Rect.fromLTWH(0, 0, width, width * 3 / 4));
    // A tall screenshot does not take the whole screen, a panorama is not a line.
    expect(albumLayout(const [0.3], width).single.height, width * 1.25);
    expect(albumLayout(const [10], width).single.height, width * 0.5);
  });

  test('an item that does not say its size is a square', () {
    expect(albumLayout(const [null], width).single, const Rect.fromLTWH(0, 0, width, width));
  });

  test('every row is one to three tiles of one height and fills the width', () {
    for (var count = 2; count <= 12; count++) {
      final ratios = [
        for (var i = 0; i < count; i++) const [1.5, 0.75, 1.0, 1.78, 0.56][i % 5],
      ];
      final rects = albumLayout(ratios, width);

      expect(rects, hasLength(count));
      for (final row in rowsOf(rects)) {
        expect(row.length, inInclusiveRange(1, 3), reason: '$count items');
        expect(row.first.left, 0);
        expect(row.last.right, closeTo(width, 0.001));
        expect(row.map((r) => r.height).toSet(), hasLength(1));
        for (var i = 1; i < row.length; i++) {
          expect(row[i].left, closeTo(row[i - 1].right + 2, 0.001));
        }
        expect(row.first.height, inInclusiveRange(width * 0.25, width * 0.9));
      }
      expect(albumHeight(rects), rects.last.bottom);
    }
  });

  test('tiles of a row are as wide as their proportions ask', () {
    final rects = albumLayout(const [2.0, 1.0], width);

    expect(rowsOf(rects), hasLength(1));
    expect(rects[0].width, closeTo(rects[1].width * 2, 0.001));
  });

  test('two wide pictures stand one over the other, two tall ones side by side', () {
    expect(rowsOf(albumLayout(const [1.9, 1.9], width)), hasLength(2));
    expect(rowsOf(albumLayout(const [0.6, 0.6], width)), hasLength(1));
  });

  test('the order of the message is kept, left to right and top to bottom', () {
    final rects = albumLayout(const [1.0, 1.0, 1.0, 1.0, 1.0], width);

    for (var i = 1; i < rects.length; i++) {
      final before = rects[i - 1];
      expect(rects[i].top > before.top || rects[i].left > before.left, isTrue);
    }
  });
}
