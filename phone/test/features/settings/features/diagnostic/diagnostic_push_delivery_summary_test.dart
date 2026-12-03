import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/features/settings/features/diagnostic/widgets/widgets.dart';
import 'package:webtrit_phone/models/models.dart';

/// What the row of the Diagnostic screen and its sheet both read the check into.
void main() {
  PushDeliverySummary of(PushDeliveryState state) => PushDeliverySummary.of(state);

  test('a running check and a check with no server outrank the verdict kept for the network', () {
    const kept = PushDeliveryState(supported: true, verdict: PushDeliveryVerdict.notDelivered);

    expect(of(kept.copyWith(running: true)).level, PushDeliveryLevel.running);
    expect(of(kept.copyWith(offline: true)).level, PushDeliveryLevel.offline);
    expect(of(kept.copyWith(running: true, offline: true)).level, PushDeliveryLevel.running);
  });

  test('each verdict is its own level, named as its identifier ends', () {
    expect(of(const PushDeliveryState()).name, 'unknown');
    expect(of(const PushDeliveryState(verdict: PushDeliveryVerdict.delivered)).name, 'delivered');
    expect(of(const PushDeliveryState(verdict: PushDeliveryVerdict.notDelivered)).name, 'notDelivered');
  });

  test('pushes that do not arrive are a warning only while calls arrive by push', () {
    const blocked = PushDeliveryState(supported: true, verdict: PushDeliveryVerdict.notDelivered);

    expect(of(blocked).warns, isTrue);
    expect(of(blocked.copyWith(pushMode: false)).warns, isFalse);
    expect(of(blocked.copyWith(pushMode: false)).level, PushDeliveryLevel.notDelivered);
  });

  test('nothing but pushes not arriving warns', () {
    expect(of(const PushDeliveryState(verdict: PushDeliveryVerdict.delivered)).warns, isFalse);
    expect(of(const PushDeliveryState()).warns, isFalse);
    expect(of(const PushDeliveryState(verdict: PushDeliveryVerdict.notDelivered, running: true)).warns, isFalse);
  });
}
