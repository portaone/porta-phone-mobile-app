import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../view/call_active_scaffold_harness.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );
  }

  Widget buildArea({
    required List<ActiveCall> activeCalls,
    required ActiveCall focusedCall,
    CallCapabilitiesConfig callConfig = const CallCapabilitiesConfig(),
    bool interactionsEnabled = true,
    VoidCallback? onHangup,
    VoidCallback? onAccept,
    ConferenceState conference = const ConferenceState(),
    LinkedCall? linkedCall,
    bool? canStartAttendedTransfer,
  }) {
    // As the screen reads it: from the state, unless a test says otherwise.
    final state = CallState(linesCount: 3, activeCalls: activeCalls, conference: conference, linkedCall: linkedCall);
    final canStart =
        canStartAttendedTransfer ??
        state.canLinkCallTo(focusedCall.callId, purpose: LinkedCallPurpose.attendedTransfer, isConferenceEnabled: true);
    return CallActionArea(
      params: CallScreenParams(
        activeCalls: activeCalls,
        focusedCall: focusedCall,
        availableAudioDevices: const [],
        callConfig: callConfig,
        interactionsEnabled: interactionsEnabled,
        remotePictureShown: false,
        dtmfInput: ValueNotifier(''),
        onCallSelected: (_) {},
        onKeypadToggle: (_) {},
        onCameraChanged: (_) {},
        onCameraPermissionDeniedPressed: () {},
        onMutedChanged: (_) {},
        onAudioDeviceChanged: (_) {},
        onBlindTransferInitiated: () {},
        onAttendedTransferInitiated: () {},
        onAttendedTransferSubmitted: (_, _) {},
        onHeldChanged: (_) {},
        onKeyPressed: (_) {},
        onHangup: onHangup ?? () {},
        onAccept: onAccept ?? () {},
        conference: conference,
        linkedCall: linkedCall,
        handOver: state.handOverFor(focusedCall.callId),
        canStartAttendedTransfer: canStart,
      ),
    );
  }

  final active = makeCall(callId: 'active', acceptedTime: DateTime(2024), displayName: 'Boris Klein');
  final ringing = makeCall(
    callId: 'ringing',
    processingStatus: CallProcessingStatus.incomingFromOffer,
    displayName: 'Anna Marchenko',
  );
  final outgoingRinging = makeCall(
    callId: 'outgoing',
    direction: CallDirection.outgoing,
    processingStatus: CallProcessingStatus.outgoingCreated,
    displayName: 'Dana Weber',
  );

  group('CallActionArea - which actions are offered', () {
    testWidgets('a live focus gets the control grid, and its hangup fires the callback', (tester) async {
      var hangups = 0;
      await tester.pumpWidget(wrap(buildArea(activeCalls: [active], focusedCall: active, onHangup: () => hangups++)));

      expect(find.byType(ActiveCallActions), findsOneWidget);
      expect(find.byType(IncomingCallActions), findsNothing);

      await tester.tap(find.byIcon(Icons.call_end));
      expect(hangups, 1);
    });

    testWidgets('a ringing focus gets Decline/Answer only, with no hint while it is the only call', (tester) async {
      var accepts = 0;
      await tester.pumpWidget(wrap(buildArea(activeCalls: [ringing], focusedCall: ringing, onAccept: () => accepts++)));

      expect(find.byType(IncomingCallActions), findsOneWidget);
      expect(find.byType(ActiveCallActions), findsNothing);
      expect(find.byType(FocusedActionHint), findsNothing);

      await tester.tap(find.byIcon(Icons.call));
      expect(accepts, 1);
    });
  });

  group('CallActionArea - the hint spells the side effect of answering', () {
    testWidgets('an answered other call will be held', (tester) async {
      await tester.pumpWidget(wrap(buildArea(activeCalls: [active, ringing], focusedCall: ringing)));
      final context = tester.element(find.byType(CallActionArea));

      expect(
        find.text(context.l10n.call_FocusedActionHint_actingOn('Anna Marchenko'), findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(context.l10n.call_FocusedActionHint_willBeHeld('Boris Klein'), findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('an other call that cannot be held will be ended', (tester) async {
      // The only other call is still ringing itself - nothing to hold, so
      // answering ends it, and the hint has to say so.
      await tester.pumpWidget(wrap(buildArea(activeCalls: [outgoingRinging, ringing], focusedCall: ringing)));
      final context = tester.element(find.byType(CallActionArea));

      expect(
        find.text(context.l10n.call_FocusedActionHint_willBeEnded('Dana Weber'), findRichText: true),
        findsOneWidget,
      );
      expect(find.text(context.l10n.call_FocusedActionHint_willBeHeld('Dana Weber'), findRichText: true), findsNothing);
    });
  });

  group('CallActionArea - gating', () {
    testWidgets('a call next to the room is not offered the legs as transfer targets', (tester) async {
      // Focus on a call outside the room still listed the legs as calls to
      // hand it to, and the server refuses each of them.
      final legA = makeCall(callId: 'a', acceptedTime: DateTime(2024), displayName: 'Anna Leg');
      final legB = makeCall(callId: 'b', acceptedTime: DateTime(2024), displayName: 'Boris Leg');
      final outside = makeCall(callId: 'c', acceptedTime: DateTime(2024), displayName: 'Clara Outside');
      await tester.pumpWidget(
        wrap(
          buildArea(
            activeCalls: [legA, legB, outside],
            focusedCall: outside,
            callConfig: const CallCapabilitiesConfig(isAttendedTransferEnabled: true, isBlindTransferEnabled: true),
            conference: const ConferenceState(phase: ConferencePhase.active, legs: {'a': 0, 'b': 1}),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.phone_forwarded));
      await tester.pumpAndSettle();

      expect(find.text('Anna Leg'), findsNothing);
      expect(find.text('Boris Leg'), findsNothing);
    });

    testWidgets(
      'a call to connect leaves the attended transfer to somebody else offered, and leaves it out when none can start',
      (tester) async {
        // With a held call listed the menu used to drop the attended transfer,
        // so the live call could not be handed to a third person after asking.
        final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
        for (final canStart in [null, false]) {
          await tester.pumpWidget(
            wrap(
              buildArea(
                activeCalls: [held, active],
                focusedCall: active,
                callConfig: const CallCapabilitiesConfig(isAttendedTransferEnabled: true, isBlindTransferEnabled: true),
                canStartAttendedTransfer: canStart,
              ),
            ),
          );

          await tester.tap(find.byIcon(Icons.phone_forwarded));
          await tester.pumpAndSettle();

          expect(find.byKey(callActionsTransferMenuHandOverKey), findsOneWidget, reason: 'canStart: $canStart');
          expect(
            find.byKey(callActionsTransferMenuAttendedInitKey),
            canStart == false ? findsNothing : findsOneWidget,
            reason: 'canStart: $canStart',
          );

          // Close the menu before the next case.
          await tester.tapAt(Offset.zero);
          await tester.pumpAndSettle();
        }
      },
    );
  });
}
