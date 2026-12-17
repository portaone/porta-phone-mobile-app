import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/models/models.dart';

void main() {
  test('CallNetworkQualitySeverity.fromSlowlink: mild, moderate on repeated hits or moderate loss, severe on frequent hits or heavy loss', () {
    const cases = <(int, int, CallNetworkQualitySeverity)>[
      (1, 0, CallNetworkQualitySeverity.mild),
      (1, 9, CallNetworkQualitySeverity.mild),
      (2, 0, CallNetworkQualitySeverity.moderate),
      (1, 10, CallNetworkQualitySeverity.moderate),
      (4, 29, CallNetworkQualitySeverity.moderate),
      (5, 0, CallNetworkQualitySeverity.severe),
      (1, 30, CallNetworkQualitySeverity.severe),
      (9, 100, CallNetworkQualitySeverity.severe),
    ];
    for (final (hits, lost, severity) in cases) {
      expect(
        CallNetworkQualitySeverity.fromSlowlink(hits: hits, lost: lost),
        severity,
        reason: 'hits $hits lost $lost',
      );
    }
  });
}
