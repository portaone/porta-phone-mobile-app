import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/services/background_isolate_callbacks.dart';

/// What the background handler reported to the platform.
class _ReportingPlatform extends WebtritCallkeepPlatform {
  final reports = <(String, DateTime?)>[];
  final offerIds = <(String, int?)>[];

  /// While set for a call id, the registration of that call does not complete: Telecom has
  /// not confirmed it yet.
  final gates = <String, Completer<void>>{};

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
    await gates[callId]?.future;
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

  // The plugin hands the events over without waiting for the one before, and callkeep serves a
  // registration and an end report on different threads: an event of a call must not be
  // handled before the earlier one of the same call is through.
  test('an event of a call waits for the event of the same call before it', () async {
    final previous = WebtritCallkeepPlatform.instance;
    final platform = _ReportingPlatform();
    WebtritCallkeepPlatform.instance = platform;
    addTearDown(() => WebtritCallkeepPlatform.instance = previous);
    final confirmed = platform.gates['call'] = Completer<void>();
    const incoming = IncomingCallEvent(line: 0, callId: 'call', caller: '100', callee: '200');

    final first = onSignalingBackgroundCallEvent(incoming);
    final second = onSignalingBackgroundCallEvent(incoming);
    await pumpEventQueue();

    expect(platform.reports, hasLength(1), reason: 'the first registration is not confirmed yet');

    confirmed.complete();
    await Future.wait([first, second]);
    expect(platform.reports, hasLength(2));
  });

  // The report of an end is made on Android only, so a test on the host cannot see it; what it
  // can see is when the handling of the hangup is over, which off Android is at once unless it
  // waits its turn.
  test('the end of a call waits for the registration of that call', () async {
    final previous = WebtritCallkeepPlatform.instance;
    final platform = _ReportingPlatform();
    WebtritCallkeepPlatform.instance = platform;
    addTearDown(() => WebtritCallkeepPlatform.instance = previous);
    final confirmed = platform.gates['call'] = Completer<void>();

    final registered = onSignalingBackgroundCallEvent(
      const IncomingCallEvent(line: 0, callId: 'call', caller: '100', callee: '200'),
    );
    var hangupHandled = false;
    final ended = onSignalingBackgroundCallEvent(
      const HangupEvent(line: 0, callId: 'call', code: 487, reason: 'Request Terminated'),
    ).then((_) => hangupHandled = true);
    await pumpEventQueue();

    expect(hangupHandled, isFalse, reason: 'the registration of its call is not confirmed yet');

    confirmed.complete();
    await Future.wait([registered, ended]);
    expect(hangupHandled, isTrue);
  });

  // The same line on purpose: what keeps the events apart is the call, not the line.
  test('an event of another call does not wait for a call whose registration is not confirmed', () async {
    final previous = WebtritCallkeepPlatform.instance;
    final platform = _ReportingPlatform();
    WebtritCallkeepPlatform.instance = platform;
    addTearDown(() => WebtritCallkeepPlatform.instance = previous);
    final confirmed = platform.gates['slow'] = Completer<void>();

    final slow = onSignalingBackgroundCallEvent(
      const IncomingCallEvent(line: 0, callId: 'slow', caller: '100', callee: '200'),
    );
    final other = onSignalingBackgroundCallEvent(
      const IncomingCallEvent(line: 0, callId: 'other', caller: '300', callee: '200'),
    );
    // Not awaited before the check: one queue for every call would also get to it, once the
    // slow registration gave up.
    await pumpEventQueue();

    expect(platform.reports.map((report) => report.$1), ['slow', 'other']);

    confirmed.complete();
    await Future.wait([slow, other]);
  });
}
