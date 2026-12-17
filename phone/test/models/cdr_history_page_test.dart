import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

CdrRecord _record(String callId) => CdrRecord(
  callId: callId,
  direction: CallDirection.incoming,
  status: CdrStatus.accepted,
  callee: '1000',
  calleeNumber: '1000',
  caller: '2000',
  callerNumber: '2000',
  connectTime: DateTime.utc(2026, 9, 21, 10),
  disconnectTime: DateTime.utc(2026, 9, 21, 10, 1),
  disconnectReason: 'normal',
  duration: const Duration(seconds: 60),
);

CdrHistoryPage _page(int records, {int? itemsTotal}) =>
    CdrHistoryPage(records: [for (var i = 0; i < records; i++) _record('$i')], itemsTotal: itemsTotal);

void main() {
  test('CdrHistoryPage.hasMoreAfter', () {
    final cases = <(String, CdrHistoryPage, int, bool)>[
      ('a reported total answers it outright: more left', _page(50, itemsTotal: 137), 50, true),
      ('a reported total answers it outright: all taken', _page(37, itemsTotal: 137), 137, false),
      // The archive can lose a record between two pages of the same walk.
      ('a total smaller than what was taken ends the range', _page(10, itemsTotal: 5), 10, false),
      // A backend may serve fewer per page than it was asked for, so a page
      // shorter than the request is not evidence that it was the last.
      ('without a total, a full page says ask again', _page(50), 50, true),
      ('without a total, a short page says ask again', _page(20), 20, true),
      ('without a total, only an empty page ends it', _page(0), 0, false),
      ('an empty page ends it', const CdrHistoryPage.empty(), 0, false),
      (
        'an empty page of a range that reports records goes on',
        const CdrHistoryPage(records: [], itemsTotal: 12),
        0,
        true,
      ),
    ];
    for (final (reason, page, taken, expected) in cases) {
      expect(page.hasMoreAfter(taken), expected, reason: reason);
    }
  });
}
