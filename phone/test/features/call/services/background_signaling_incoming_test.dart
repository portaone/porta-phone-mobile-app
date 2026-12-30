import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/services/background_isolate_callbacks.dart';

/// What the background handler reported to the platform.
class _ReportingPlatform extends WebtritCallkeepPlatform {
  final reports = <(String, DateTime?)>[];
  final offerIds = <(String, int?)>[];

  @override
  Future<CallkeepIncomingCallError?> incomingCallPushNotificationService(
    String callId,
    CallkeepHandle handle,
    String? displayName,
    bool hasVideo, {
    DateTime? offeredAt,
    int? offerId,
  }) async {
    reports.add((callId, offeredAt));
    offerIds.add((callId, offerId));
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The persistent signaling socket delivers a call as the server offers it: a blind transfer
  // repeated after a decline offers the same id again, later than the end of the declined attempt.
  test('an incoming call from the background socket is offered at the clock of its arrival', () async {
    final previous = WebtritCallkeepPlatform.instance;
    final platform = _ReportingPlatform();
    WebtritCallkeepPlatform.instance = platform;
    addTearDown(() => WebtritCallkeepPlatform.instance = previous);
    final arrival = DateTime.utc(2026, 10, 29, 12, 30, 15, 123);

    await withClock(
      Clock.fixed(arrival),
      () => onSignalingBackgroundCallEvent(
        const IncomingCallEvent(line: 0, callId: 'call', caller: '100', callee: '200'),
      ),
    );

    expect(platform.reports, [('call', arrival)]);
  });

  // The push of the same offer may arrive after the socket has delivered the call and its end:
  // the platform tells it by the name the server gave the offer.
  test('an incoming call from the background socket is reported under the name the server gave the offer', () async {
    final previous = WebtritCallkeepPlatform.instance;
    final platform = _ReportingPlatform();
    WebtritCallkeepPlatform.instance = platform;
    addTearDown(() => WebtritCallkeepPlatform.instance = previous);

    await onSignalingBackgroundCallEvent(
      const IncomingCallEvent(line: 0, callId: 'named', offeredAt: 1795000000000, caller: '100', callee: '200'),
    );
    await onSignalingBackgroundCallEvent(
      const IncomingCallEvent(line: 0, callId: 'unnamed', caller: '100', callee: '200'),
    );

    expect(platform.offerIds, [('named', 1795000000000), ('unnamed', null)]);
  });
}
