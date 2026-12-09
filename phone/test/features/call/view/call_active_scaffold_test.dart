import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call/view/call_active_scaffold.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/keypad_key_button.dart';

import '../../../helpers/semantics.dart';
import '../call_screen_router.dart';
import 'call_active_scaffold_harness.dart';

/// [find.byTooltip] matches only flutter/material's Tooltip, and the app's
/// tooltips are material_ui's.
Finder _findTooltip(String message) =>
    find.byWidgetPredicate((widget) => widget is Tooltip && widget.message == message);

void main() {
  late MockCallBloc callBloc;

  setUp(() {
    callBloc = newCallBloc();
    // This suite pins the PORTRAIT arrangement; landscape lives next door in
    // call_active_scaffold_landscape_test.dart.
    pinPortraitSurface();
  });

  final ringing = makeCall(
    callId: 'ringing',
    processingStatus: CallProcessingStatus.incomingFromOffer,
    displayName: 'Anna Marchenko',
  );
  final active = makeCall(callId: 'active', acceptedTime: DateTime(2024), displayName: 'Boris Klein');

  group('CallActiveScaffold - single call (list of 1)', () {
    testWidgets('1 incoming: Decline/Answer only, no list, no hint', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [ringing], focusedCall: ringing));

      expect(find.byType(IncomingCallActions), findsOneWidget);
      expect(find.byType(ActiveCallActions), findsNothing);
      expect(find.byType(CallList), findsNothing);
      expect(find.byType(FocusedActionHint), findsNothing);
      expect(find.byType(CallInfo), findsOneWidget);
      await teardownCallScaffold(tester);
    });

    testWidgets('1 active: control grid, no incoming actions, no list', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));

      expect(find.byType(ActiveCallActions), findsOneWidget);
      expect(find.byType(IncomingCallActions), findsNothing);
      expect(find.byType(CallList), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('1 on hold: control grid as well', (tester) async {
      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held], focusedCall: held));

      expect(find.byType(ActiveCallActions), findsOneWidget);
      expect(find.byType(IncomingCallActions), findsNothing);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - active + incoming', () {
    testWidgets('ringing focus: list + hint with hold side effect + two buttons', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active, ringing], focusedCall: ringing));
      final context = tester.element(find.byType(CallActiveScaffold));

      expect(find.byType(CallList), findsOneWidget);
      expect(find.byType(CallRow), findsNWidgets(2));
      expect(find.byType(IncomingCallActions), findsOneWidget);
      expect(find.byType(ActiveCallActions), findsNothing);
      // With multiple calls the rows carry the info; no central block.
      expect(find.byType(CallInfo), findsNothing);

      // The hint names the focused call and the answered call to be held.
      expect(
        find.text(context.l10n.call_FocusedActionHint_actingOn('Anna Marchenko'), findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(context.l10n.call_FocusedActionHint_willBeHeld('Boris Klein'), findRichText: true),
        findsOneWidget,
      );
      await teardownCallScaffold(tester);
    });

    testWidgets('answer dispatches the holding intent for the focused call', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active, ringing], focusedCall: ringing));

      await tester.tap(find.byIcon(Icons.call));
      verify(() => callBloc.add(const CallControlEvent.answeredHoldingOthers('ringing'))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('tapping the active row focuses it', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active, ringing], focusedCall: ringing));

      await tester.tap(find.byKey(const ValueKey('CallRow-active')));
      verify(() => callBloc.add(const CallControlEvent.callSelected('active'))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('active focus: control grid instead of incoming actions', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active, ringing], focusedCall: active));

      expect(find.byType(ActiveCallActions), findsOneWidget);
      expect(find.byType(IncomingCallActions), findsNothing);
      expect(find.byType(CallList), findsOneWidget);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - hold and resume on the focused call', () {
    testWidgets('Hold on an active focus holds just that call', (tester) async {
      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, active], focusedCall: active));

      await tester.tap(find.byIcon(Icons.pause));
      verify(() => callBloc.add(const CallControlEvent.setHeld('active', true))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('Resume on a held focus holds the live call and resumes the focused one', (tester) async {
      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, active], focusedCall: held));

      // The slot is a Resume affordance for a held focus - no swap button.
      expect(find.byIcon(Icons.swap_calls), findsNothing);
      await tester.tap(find.byIcon(Icons.play_arrow));
      verify(() => callBloc.add(const CallControlEvent.resumedHoldingOthers('held'))).called(1);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - calling somebody in', () {
    late DestinationPickingCubit picking;
    setUp(() => picking = DestinationPickingCubit());
    tearDown(() => picking.close());

    // Add participant is an entry of the transfer menu: open it, then press it.
    Future<void> pressInMenu(WidgetTester tester, String identifier) async {
      await tester.tap(find.bySemanticsIdentifier(callActionsTransferMenuId));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier(identifier));
      await tester.pumpAndSettle();
    }

    testWidgets('Add participant sends the person to the lists for the focused call', (tester) async {
      when(() => callBloc.state).thenReturn(CallState(activeCalls: [active]));
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [active],
          focusedCall: active,
          addParticipantAvailability: AddParticipantAvailability.available,
          picking: picking,
        ),
      );

      await pressInMenu(tester, callActionsTransferMenuAddParticipantId);

      final purpose = picking.state.purpose;
      expect(purpose, isA<AddParticipantPurpose>());
      expect((purpose! as AddParticipantPurpose).anchorCallId, 'active');
      verify(() => callBloc.add(const CallControlEvent.linkedCallPickingStarted())).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('with a room up, the call is placed through the focused leg', (tester) async {
      final other = makeCall(callId: 'other', acceptedTime: DateTime(2024), displayName: 'Clara Diaz');
      const room = ConferenceState(phase: ConferencePhase.active, legs: {'active': 0, 'other': 1});
      when(() => callBloc.state).thenReturn(CallState(activeCalls: [active, other], conference: room));
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [active, other],
          focusedCall: active,
          conference: room,
          callConfig: const CallCapabilitiesConfig(isConferenceEnabled: true),
          addParticipantAvailability: AddParticipantAvailability.available,
          picking: picking,
        ),
      );

      await pressInMenu(tester, callActionsTransferMenuAddParticipantId);

      expect((picking.state.purpose! as AddParticipantPurpose).anchorCallId, 'active');
      await teardownCallScaffold(tester);
    });

    testWidgets('nothing is asked where somebody is already choosing for a call', (tester) async {
      // A transfer looking for its target outranks nothing and is outranked by
      // nothing: the person stays on the call rather than being sent to lists
      // picking for something else.
      when(() => callBloc.state).thenReturn(CallState(activeCalls: [active]));
      picking.ask(
        BlindTransferPurpose(
          announcement: 'Performing blind transfer',
          pickLabel: (number) => number,
          controller: CallController(callBloc: callBloc),
        ),
      );
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [active],
          focusedCall: active,
          addParticipantAvailability: AddParticipantAvailability.available,
          picking: picking,
        ),
      );

      await pressInMenu(tester, callActionsTransferMenuAddParticipantId);

      expect(picking.state.purpose, isA<BlindTransferPurpose>());
      verifyNever(() => callBloc.add(const CallControlEvent.linkedCallPickingStarted()));
      await teardownCallScaffold(tester);
    });

    testWidgets('while the call rings, Cancel invite ends it', (tester) async {
      final ringing = makeCall(callId: 'c', processingStatus: CallProcessingStatus.outgoingRinging);
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [active, ringing],
          focusedCall: active,
          linkedCall: const LinkedCall(callId: 'c', anchorCallId: 'active', purpose: LinkedCallPurpose.join),
        ),
      );

      await pressInMenu(tester, callActionsTransferMenuCancelInviteId);

      verify(() => callBloc.add(const CallControlEvent.ended('c', endedBy: CallkeepEndedBy.user))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('once the call is answered there is nothing to cancel', (tester) async {
      // Answered while the room was on its way back, it waits to be added;
      // the person is talking, and only the hangup ends that call.
      final answered = makeCall(callId: 'c', acceptedTime: DateTime(2024), displayName: 'Clara Diaz');
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [active, answered],
          focusedCall: active,
          linkedCall: const LinkedCall(
            callId: 'c',
            anchorCallId: 'active',
            purpose: LinkedCallPurpose.join,
            intoRoom: true,
            awaitingRoom: true,
          ),
          addParticipantAvailability: AddParticipantAvailability.unavailable,
          callConfig: const CallCapabilitiesConfig(isConferenceEnabled: true),
        ),
      );
      await tester.tap(find.bySemanticsIdentifier(callActionsTransferMenuId));
      await tester.pumpAndSettle();

      expect(find.bySemanticsIdentifier(callActionsTransferMenuCancelInviteId), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('the control is absent where the deployment offers no conferences', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));
      await tester.tap(find.bySemanticsIdentifier(callActionsTransferMenuId));
      await tester.pumpAndSettle();

      expect(find.bySemanticsIdentifier(callActionsTransferMenuAddParticipantId), findsNothing);
      expect(find.byIcon(Icons.phone_forwarded), findsOneWidget);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - merging the calls', () {
    final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
    const conferencing = CallCapabilitiesConfig(isConferenceEnabled: true);

    testWidgets('Merge asks for a conference of the calls that can join one', (tester) async {
      // The set is the bloc's to name at the moment of the press, not the
      // screen's to capture when the frame was built - and it is the calls
      // that can join a room, not every call on the screen.
      final ringing = makeCall(callId: 'ringing', processingStatus: CallProcessingStatus.incomingFromOffer);
      when(() => callBloc.state).thenReturn(CallState(activeCalls: [held, active, ringing]));
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [held, active, ringing],
          focusedCall: active,
          callConfig: conferencing,
          canMerge: true,
        ),
      );

      await tester.tap(find.bySemanticsIdentifier(callMergeButtonId));
      verify(() => callBloc.add(const CallControlEvent.merged(['held', 'active']))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('the control is absent where the deployment offers no conferences', (tester) async {
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [held, active], focusedCall: active, canMerge: true),
      );

      expect(find.bySemanticsIdentifier(callMergeButtonId), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('a single call offers nothing to merge', (tester) async {
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active, callConfig: conferencing),
      );

      expect(find.bySemanticsIdentifier(callMergeButtonId), findsNothing);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - the room in place of the focused leg', () {
    final legA = makeCall(callId: 'a', acceptedTime: DateTime(2024), displayName: 'Anna Marchenko');
    final legB = makeCall(callId: 'b', acceptedTime: DateTime(2024), displayName: 'Boris Klein');
    const room = ConferenceState(
      room: 7,
      phase: ConferencePhase.active,
      legs: {'a': 0, 'b': 1},
      participants: [
        ConferenceParticipant(line: 0, callId: 'a'),
        ConferenceParticipant(line: 1, callId: 'b'),
      ],
    );

    testWidgets('the microphone mutes the room, not the leg', (tester) async {
      // The microphone track is one for every call, the room's included, so
      // muting it as a leg's would silence the whole conference.
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB], focusedCall: legA, conference: room),
      );

      // The panel carries a microphone per row, so the grid's own control is
      // addressed by its id rather than by its glyph. It sends the ordinary
      // mute of the focused call, which goes through the operating system and
      // comes back to the bloc, where a leg's mute becomes the room's.
      await tester.tap(find.byKey(const Key(callActionsMuteId)));
      verify(() => callBloc.add(const CallControlEvent.setMuted('a', true))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a leg is not held or transferred on its own', (tester) async {
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB], focusedCall: legA, conference: room),
      );

      // The server refuses a hold of a leg, and the plugin answers a hold of
      // a grouped call itself: the control is not offered in the first place.
      expect(tester.widget<CallActionButton>(find.byKey(const Key(callActionsHoldId))).onPressed, isNull);
      await teardownCallScaffold(tester);
    });

    testWidgets('the main hangup ends the room, not one of its participants', (tester) async {
      // The grid acts on the room whenever the focused call is a leg; a room
      // is not ended by silently picking one participant.
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB], focusedCall: legA, conference: room),
      );

      await tester.tap(find.byKey(const Key(callActionsHangupId)));
      verify(() => callBloc.add(const CallControlEvent.conferenceEnded(endedBy: CallkeepEndedBy.user))).called(1);
      verifyNever(() => callBloc.add(const CallControlEvent.ended('a', endedBy: CallkeepEndedBy.user)));
      await teardownCallScaffold(tester);
    });

    testWidgets('the main hangup still ends a call standing outside the room', (tester) async {
      final outside = makeCall(callId: 'outside', acceptedTime: DateTime(2024), displayName: 'Dana Ruiz');
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB, outside], focusedCall: outside, conference: room),
      );

      await tester.tap(find.byKey(const Key(callActionsHangupId)));
      verify(() => callBloc.add(const CallControlEvent.ended('outside', endedBy: CallkeepEndedBy.user))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('the hangup ends the room, and says that is what it ends', (tester) async {
      // It is the only control that ends the room - the panel carries none of
      // its own - so a screen reader must not hear it as an ordinary hangup.
      final semantics = tester.ensureSemantics();
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB], focusedCall: legA, conference: room),
      );

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(callActionsHangupId),
        label: 'End the conference and every call in it',
        identifier: callActionsHangupId,
        isButton: true,
      );
      await tester.tap(find.bySemanticsIdentifier(callActionsHangupId));
      verify(() => callBloc.add(const CallControlEvent.conferenceEnded(endedBy: CallkeepEndedBy.user))).called(1);
      await teardownCallScaffold(tester);
      semantics.dispose();
    });

    testWidgets('a participant is dropped by ending their call', (tester) async {
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB], focusedCall: legA, conference: room),
      );

      await tester.tap(find.bySemanticsIdentifier(numberedId(conferenceParticipantMenuId, 1)));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier(numberedId(conferenceParticipantHangupId, 1)));
      await tester.pumpAndSettle();
      verify(() => callBloc.add(const CallControlEvent.ended('b', endedBy: CallkeepEndedBy.user))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a call outside the room is brought into it, one request per call', (tester) async {
      final outside = makeCall(callId: 'outside', acceptedTime: DateTime(2024), displayName: 'Dana Ruiz');
      when(() => callBloc.state).thenReturn(CallState(activeCalls: [legA, legB, outside], conference: room));
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [legA, legB, outside],
          focusedCall: legA,
          conference: room,
          canAdd: true,
        ),
      );

      await tester.tap(find.bySemanticsIdentifier(callAddToConferenceButtonId));
      // The legs never qualify, so the set is exactly what stands outside.
      verify(() => callBloc.add(const CallControlEvent.callAddedToRoom('outside'))).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a participant is muted for everyone', (tester) async {
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [legA, legB], focusedCall: legA, conference: room),
      );

      await tester.tap(find.bySemanticsIdentifier(numberedId(conferenceParticipantMuteId, 1)));
      verify(() => callBloc.add(const CallControlEvent.conferenceParticipantMuted('b', true))).called(1);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - camera permission denied', () {
    testWidgets('camera button shows the permission-denied tooltip', (tester) async {
      final call = makeCall(callId: 'active', acceptedTime: DateTime(2024), videoPermissionDenied: true);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      final context = tester.element(find.byType(CallActiveScaffold));

      expect(_findTooltip(context.l10n.call_CallActionsTooltip_cameraPermissionDenied), findsOneWidget);
      expect(_findTooltip(context.l10n.call_CallActionsTooltip_enableCamera), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('tap enables the camera when permission is now granted', (tester) async {
      final appPermissions = MockAppPermissions();
      when(() => appPermissions.isPermissionGranted(Permission.camera)).thenAnswer((_) async => true);
      final call = makeCall(callId: 'active', acceptedTime: DateTime(2024), videoPermissionDenied: true);
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call, appPermissions: appPermissions),
      );

      await tester.tap(find.byIcon(Icons.videocam_off));
      await tester.pump();

      verify(() => callBloc.add(const CallControlEvent.cameraEnabled('active', true))).called(1);
      verifyNever(() => appPermissions.toAppSettings());
      await teardownCallScaffold(tester);
    });

    testWidgets('tap opens app settings when permission is still denied', (tester) async {
      final appPermissions = MockAppPermissions();
      when(() => appPermissions.isPermissionGranted(Permission.camera)).thenAnswer((_) async => false);
      when(() => appPermissions.toAppSettings()).thenAnswer((_) async {});
      final call = makeCall(callId: 'active', acceptedTime: DateTime(2024), videoPermissionDenied: true);
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call, appPermissions: appPermissions),
      );

      await tester.tap(find.byIcon(Icons.videocam_off));
      await tester.pump();

      verify(() => appPermissions.toAppSettings()).called(1);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - attended transfer', () {
    final original = makeCall(callId: 'original', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
    final consultation = makeCall(
      callId: 'consultation',
      direction: CallDirection.outgoing,
      acceptedTime: DateTime(2024),
      displayName: 'Boris Klein',
    );
    const link = LinkedCall(
      callId: 'consultation',
      anchorCallId: 'original',
      purpose: LinkedCallPurpose.attendedTransfer,
      anchorWasLive: true,
    );

    Future<void> openTransferMenu(WidgetTester tester) async {
      await tester.tap(find.byKey(callActionsTransferMenuKey));
      await tester.pumpAndSettle();
    }

    testWidgets('starting one sends the person to the lists for the focused call, and steps aside', (tester) async {
      final picking = DestinationPickingCubit();
      addTearDown(picking.close);
      when(() => callBloc.state).thenReturn(CallState(activeCalls: [active]));
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active, picking: picking),
      );

      await openTransferMenu(tester);
      await tester.tap(find.byKey(callActionsTransferMenuAttendedInitKey));
      await tester.pumpAndSettle();

      final purpose = picking.state.purpose;
      expect(purpose, isA<AttendedTransferPurpose>());
      expect((purpose! as AttendedTransferPurpose).anchorCallId, 'active');
      verify(() => callBloc.add(const CallControlEvent.linkedCallPickingStarted())).called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('nothing is asked where somebody is already choosing for a call', (tester) async {
      final picking = DestinationPickingCubit();
      addTearDown(picking.close);
      picking.ask(
        BlindTransferPurpose(
          announcement: 'Performing blind transfer',
          pickLabel: (number) => number,
          controller: CallController(callBloc: callBloc),
        ),
      );
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active, picking: picking),
      );

      await openTransferMenu(tester);
      await tester.tap(find.byKey(callActionsTransferMenuAttendedInitKey));
      await tester.pumpAndSettle();

      expect(picking.state.purpose, isA<BlindTransferPurpose>());
      verifyNever(() => callBloc.add(const CallControlEvent.linkedCallPickingStarted()));
      await teardownCallScaffold(tester);
    });

    // The call handed over and the call it is handed to both come from the
    // link, whichever row is focused: an incoming call grabs the selection at
    // ring time and keeps it, so the held original may stay focused through
    // the whole transfer.
    for (final focused in [consultation, original]) {
      testWidgets('submit hands the original to the linked call when ${focused.callId} is focused', (tester) async {
        await pumpCallScaffold(
          tester,
          buildCallScaffold(callBloc, activeCalls: [original, consultation], focusedCall: focused, linkedCall: link),
        );

        await openTransferMenu(tester);
        await tester.tap(find.byKey(callActionsTransferMenuHandOverKey));
        await tester.pumpAndSettle();

        verify(
          () => callBloc.add(
            CallControlEvent.attendedTransferSubmitted(referrerCall: original, replacedCall: consultation),
          ),
        ).called(1);
        await teardownCallScaffold(tester);
      });
    }

    testWidgets('a third call answered meanwhile is not offered as a target', (tester) async {
      // Every held call used to be listed, so a stranger who called in during
      // the consultation could be handed the original call.
      final stranger = makeCall(
        callId: 'stranger',
        acceptedTime: DateTime(2024),
        held: true,
        displayName: 'Dana Weber',
      );
      await pumpCallScaffold(
        tester,
        buildCallScaffold(
          callBloc,
          activeCalls: [original, stranger, consultation],
          focusedCall: consultation,
          linkedCall: link,
        ),
      );

      await openTransferMenu(tester);

      // Scoped to the menu: both names are in the roster behind it.
      Finder inMenu(String name) => find.descendant(of: find.byType(PopupMenuItem<dynamic>), matching: find.text(name));
      expect(inMenu('Clara Diaz'), findsOneWidget);
      expect(inMenu('Dana Weber'), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('the hand-over is absent while the linked call is not yet answered', (tester) async {
      final ringing = makeCall(callId: 'consultation', direction: CallDirection.outgoing, displayName: 'Boris Klein');
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [original, ringing], focusedCall: original, linkedCall: link),
      );

      await openTransferMenu(tester);

      expect(find.byKey(callActionsTransferMenuHandOverKey), findsNothing);
      await teardownCallScaffold(tester);
    });
  });

  // A second call dialled from the keypad or answered the ordinary way has
  // nothing linking it to the first, the way most phones transfer: hold, call
  // somebody else, then connect the two.
  group('CallActiveScaffold - transfer between two calls placed separately', () {
    final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
    final live = makeCall(
      callId: 'live',
      direction: CallDirection.outgoing,
      acceptedTime: DateTime(2024),
      displayName: 'Boris Klein',
    );

    Future<void> openTransferMenu(WidgetTester tester) async {
      await tester.tap(find.byKey(callActionsTransferMenuKey));
      await tester.pumpAndSettle();
    }

    Finder inMenu(String name) => find.descendant(of: find.byType(PopupMenuItem<dynamic>), matching: find.text(name));

    testWidgets('the held call is offered and handed over to the call on screen', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, live], focusedCall: live));

      await openTransferMenu(tester);
      expect(inMenu('Clara Diaz'), findsOneWidget);
      await tester.tap(inMenu('Clara Diaz'));
      await tester.pumpAndSettle();

      verify(() => callBloc.add(CallControlEvent.attendedTransferSubmitted(referrerCall: held, replacedCall: live)))
          .called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('with a third call each held call is an entry of its own', (tester) async {
      // The person picks which held call joins the one on screen, so nothing
      // is guessed from which call happens to be live.
      final other = makeCall(callId: 'other', acceptedTime: DateTime(2024), held: true, displayName: 'Dana Weber');
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, other, live], focusedCall: live));

      await openTransferMenu(tester);
      expect(inMenu('Clara Diaz'), findsOneWidget);
      await tester.tap(inMenu('Dana Weber'));
      await tester.pumpAndSettle();

      verify(() => callBloc.add(CallControlEvent.attendedTransferSubmitted(referrerCall: other, replacedCall: live)))
          .called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a held call on screen is offered the live call and handed over to it', (tester) async {
      // The entry names the other call of the pair; the held call on screen is
      // the one handed over, as in an attended transfer.
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, live], focusedCall: held));

      await openTransferMenu(tester);
      expect(inMenu('Boris Klein'), findsOneWidget);
      expect(inMenu('Clara Diaz'), findsNothing);
      await tester.tap(inMenu('Boris Klein'));
      await tester.pumpAndSettle();

      verify(() => callBloc.add(CallControlEvent.attendedTransferSubmitted(referrerCall: held, replacedCall: live)))
          .called(1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a call that was never answered is not offered', (tester) async {
      final dialling = makeCall(
        callId: 'dialling',
        direction: CallDirection.outgoing,
        held: true,
        displayName: 'Dana Weber',
      );
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [dialling, live], focusedCall: live));

      await openTransferMenu(tester);

      expect(find.byKey(callActionsTransferMenuHandOverKey), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('a call being placed for another one keeps the held calls out', (tester) async {
      // Calling somebody into a call links the new call to it; until it is
      // answered and has joined, the call it is for is not to be handed away.
      const join = LinkedCall(callId: 'live', anchorCallId: 'held', purpose: LinkedCallPurpose.join);
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [held, live], focusedCall: live, linkedCall: join),
      );

      await openTransferMenu(tester);

      expect(find.byKey(callActionsTransferMenuHandOverKey), findsNothing);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - avatar in the video area', () {
    testWidgets('audio-only call shows the remote avatar instead of the video overlay', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));

      expect(find.byType(CallRemoteAvatar), findsOneWidget);
      expect(find.byType(RemoteVideoViewOverlay), findsNothing);
      await teardownCallScaffold(tester);
    });

    testWidgets('falls back to the initials of the remote display name', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));
      await tester.pump();

      expect(find.descendant(of: find.byType(CallRemoteAvatar), matching: find.text('BK')), findsOneWidget);
      await teardownCallScaffold(tester);
    });

    testWidgets('several calls carry a picture each and none above them', (tester) async {
      // One large picture can only be of one person. With several calls the
      // rows say who each of them is with, and a large one of whichever row
      // happens to be focused would say less while taking the room they need.
      final live = VideoCall();
      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, live], focusedCall: held));
      await tester.pump(const Duration(milliseconds: 1));

      expect(find.descendant(of: find.byType(CallRow), matching: find.byType(CallRemoteAvatar)), findsNWidgets(2));
      expect(find.byType(CallRemoteAvatar), findsNWidgets(2), reason: 'the rows only, never one above them');
      expect(find.descendant(of: find.byType(CallRow), matching: find.text('CD')), findsOneWidget);

      // Focusing the other call changes nothing about that: the rows are the
      // pictures either way.
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, live], focusedCall: live));
      await tester.pump();
      expect(find.byType(CallRemoteAvatar), findsNWidgets(2));
      await teardownCallScaffold(tester);
    });

    testWidgets('a held video call shows its avatar even as the only call', (tester) async {
      // Every call held: the screen keeps the video of a held call off the
      // screen rather than freeze on its last frame, and a blank background
      // must not be left standing in for the person.
      final held = VideoCall(held: true);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held], focusedCall: held));
      await tester.pump(const Duration(milliseconds: 1));

      expect(find.byType(CallRemoteAvatar), findsOneWidget);
      await teardownCallScaffold(tester);
    });

    testWidgets('a far end that says its video is off shows its avatar, not its last frame', (tester) async {
      // A picture that stopped arriving - a screen share ended on a line that then sends nothing -
      // would freeze on its last frame: the far end's word that it sends no picture is taken.
      final stopped = VideoCall(remoteCameraEnabled: false);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [stopped], focusedCall: stopped));
      await tester.pump(const Duration(milliseconds: 1));

      expect(find.byType(CallRemoteAvatar), findsOneWidget);
      await teardownCallScaffold(tester);
    });

    testWidgets('with a held call focused, the avatar shows that call, not the live one', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, active], focusedCall: held));
      await tester.pump();

      // The roster highlights Clara and the actions act on her; her own row
      // carries her picture, and no large one shows anybody at all.
      expect(find.descendant(of: find.byType(CallRow), matching: find.text('CD')), findsOneWidget);
      expect(find.byType(CallRemoteAvatar), findsNWidgets(2), reason: 'one per row, none above them');
      await teardownCallScaffold(tester);
    });

    testWidgets('the open in-call keypad hides the avatar and keeps the keys full size', (tester) async {
      // The in-call keypad opens only in portrait orientation.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));
      expect(find.byType(CallRemoteAvatar), findsOneWidget);

      await tester.tap(find.byKey(callActionsKeypadKey));
      await tester.pumpAndSettle();

      // The avatar makes way for the keypad, and the keys render at their
      // natural size (screen shortest side / 5) - never scaled down.
      expect(find.byType(CallRemoteAvatar), findsNothing);
      final keySize = tester.getSize(find.byType(KeypadKeyButton).first);
      expect(keySize.width, greaterThanOrEqualTo(360 / 5));

      await tester.tap(find.byKey(callActionsHideKeypadKey));
      await tester.pumpAndSettle();
      expect(find.byType(KeypadKeyButton), findsNothing);
      expect(find.byType(CallRemoteAvatar), findsOneWidget);

      await teardownCallScaffold(tester);
    });

    testWidgets('typed digits are sent as DTMF, shown, and dropped when the keypad closes', (tester) async {
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));
      await tester.tap(find.byKey(callActionsKeypadKey));
      await tester.pumpAndSettle();

      await tester.tap(find.text('5'));
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();

      // Every key goes out as DTMF for the focused call, and the display
      // mirrors the screen-owned buffer.
      verify(() => callBloc.add(const CallControlEvent.sentDTMF('active', '5'))).called(1);
      verify(() => callBloc.add(const CallControlEvent.sentDTMF('active', '2'))).called(1);
      expect(find.text('52'), findsOneWidget);

      // Closing the keypad drops the collected digits: reopening starts clean.
      await tester.tap(find.byKey(callActionsHideKeypadKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(callActionsKeypadKey));
      await tester.pumpAndSettle();
      expect(find.text('52'), findsNothing);

      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - legacy landscape fallback', () {
    testWidgets('a turned screen still renders the whole arrangement', (tester) async {
      tester.view.physicalSize = const Size(2622, 1206);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(ActiveCallActions), findsOneWidget);
      expect(find.byType(CallRemoteAvatar), findsOneWidget);

      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - 3 calls (held + active + incoming)', () {
    testWidgets('three rows, ringing focus keeps two buttons and the hint', (tester) async {
      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [held, active, ringing], focusedCall: ringing),
      );
      final context = tester.element(find.byType(CallActiveScaffold));

      expect(find.byType(CallRow), findsNWidgets(3));
      expect(find.byType(IncomingCallActions), findsOneWidget);
      // Only the still-active call is named in the hold side effect; the
      // already-held one does not change state.
      expect(
        find.text(context.l10n.call_FocusedActionHint_willBeHeld('Boris Klein'), findRichText: true),
        findsOneWidget,
      );
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - hiding the controls in a video call', () {
    // What hiding them costs a screen reader is checked next door, in
    // call_active_scaffold_semantics_test.dart.
    const idleDelay = Duration(seconds: 8);
    // The controls have nothing to hide behind until the far side's picture
    // is on the screen, and the screen only knows that after it has probed a
    // frame. The probe is a zero-delay timer, and a plain pump moves no
    // clock: let a moment pass so it fires.
    Future<void> pumpUntilPictureProbed(WidgetTester tester) => tester.pump(const Duration(milliseconds: 1));

    testWidgets('on their own they hide once the call is left alone', (tester) async {
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));

      expect(controlsOpacity(tester), 1);
      await tester.pump(idleDelay);
      expect(controlsOpacity(tester), 0);
      await teardownCallScaffold(tester);
    });

    testWidgets('a menu left open goes with them', (tester) async {
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await pumpUntilPictureProbed(tester);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.byType(CallPopupMenuItem<void>), findsWidgets);

      await tester.pump(idleDelay);
      await tester.pumpAndSettle();
      expect(controlsOpacity(tester), 0);
      expect(find.byType(CallPopupMenuItem<void>), findsNothing, reason: 'an open menu would come back with them');
      await teardownCallScaffold(tester);
    });

    testWidgets('a menu left open goes with the call screen', (tester) async {
      // The call ends with a menu open: the call screen's route is replaced
      // by the main screen, and the menu, whose items act on this screen,
      // must not outlive it.
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.byType(CallPopupMenuItem<void>), findsWidgets);

      final callScreen = tester.element(find.byType(CallActiveScaffold));
      final screenRoute = ModalRoute.of(tester.element(find.byType(CallScreenRouter)))!;
      Navigator.of(callScreen, rootNavigator: true).replace(
        oldRoute: screenRoute,
        newRoute: MaterialPageRoute<void>(builder: (_) => const SizedBox()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CallActiveScaffold), findsNothing);
      expect(find.byType(CallPopupMenuItem<void>), findsNothing);
    });

    testWidgets('a menu stays open when the controls stop hiding on their own', (tester) async {
      // Pinning the controls - a second call ringing, the focus on a held
      // call, or keepControlsVisible - takes the toggle off the screen; the
      // controls, their routes and the menu open in them stay as they are.
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      final routes = tester.state(find.byType(Navigator).last);

      await tester.pumpWidget(
        buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call, keepControlsVisible: true),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CallPopupMenuItem<void>), findsWidgets);
      expect(tester.state(find.byType(Navigator).last), same(routes));
      await tester.tap(find.byType(CallPopupMenuItem<void>).first);
      await tester.pumpAndSettle();
      await teardownCallScaffold(tester);
    });

    testWidgets('the system back closes an open menu and nothing else', (tester) async {
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.byType(CallPopupMenuItem<void>), findsWidgets);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(CallPopupMenuItem<void>), findsNothing);
      expect(find.byType(CallActiveScaffold), findsOneWidget, reason: 'the call screen stays');
      await teardownCallScaffold(tester);
    });

    testWidgets('a tap anywhere shows and hides them again', (tester) async {
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await pumpUntilPictureProbed(tester);

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 0);

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 1);
      await teardownCallScaffold(tester);
    });

    testWidgets('the bare toolbar counts as anywhere too', (tester) async {
      // The toolbar carries the status line and nothing else to press, so a tap
      // on it belongs to the same gesture as a tap on the picture.
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await pumpUntilPictureProbed(tester);

      await tester.tapAt(tester.getCenter(find.byType(AppBar)));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 0);
      await teardownCallScaffold(tester);
    });

    testWidgets('the own camera being off changes nothing - the picture is the other person', (tester) async {
      final call = VideoCall(cameraOn: false);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));

      await tester.pump(idleDelay);
      expect(controlsOpacity(tester), 0);

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 1);
      await teardownCallScaffold(tester);
    });

    testWidgets('in an audio call they stay, idle or tapped', (tester) async {
      // WT-1832: a stray tap during a voice call used to take away the avatar,
      // the name and every button, leaving a bare screen and no hint that a
      // second tap brings them back. There is no picture to uncover in an
      // audio call, so there is nothing for the tap to do.
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [active], focusedCall: active));

      await tester.pump(idleDelay);
      expect(controlsOpacity(tester), 1);

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a ringing call keeps its answer buttons through a tap', (tester) async {
      // The same screen takes the incoming call, and a tap there used to hide
      // the way to answer or decline it.
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [ringing], focusedCall: ringing));

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester, of: find.byType(IncomingCallActions)), 1);
      await teardownCallScaffold(tester);
    });

    testWidgets('a far side that announces video but sends nothing to show keeps them too', (tester) async {
      // Announced video with black or missing frames puts the avatar up in
      // place of the picture, and hiding the controls would take the avatar
      // with them.
      final call = VideoCall(framesArrive: false);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));

      await tester.pump(idleDelay);
      expect(controlsOpacity(tester), 1);

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 1);
      await teardownCallScaffold(tester);
    });

    testWidgets('with a held call focused over the live video, they stay as well', (tester) async {
      // The picture of the live call is kept off the screen while a held call
      // is focused (the controls describe the held one), so once more there
      // is nothing to uncover.
      final live = VideoCall();
      final held = makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true, displayName: 'Clara Diaz');
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [held, live], focusedCall: held));

      await tester.pump(idleDelay);
      expect(controlsOpacity(tester), 1);

      await tester.tapAt(const Offset(20, 400));
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 1);
      await teardownCallScaffold(tester);
    });

    testWidgets('the demand arriving over hidden controls brings them back', (tester) async {
      final call = VideoCall();
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await tester.pump(idleDelay);
      expect(controlsOpacity(tester), 0);

      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call, keepControlsVisible: true),
      );
      await tester.pump(kThemeAnimationDuration);
      expect(controlsOpacity(tester), 1);
      await teardownCallScaffold(tester);
    });
  });

  group('CallActiveScaffold - the picture belongs to the call it was probed on', () {
    // The screen stays put while the call it shows changes underneath it
    // (CallScreen rebuilds the same scaffold for the life of the call state),
    // and what it learnt about one call's picture must not carry over to the
    // next. From the review of the WT-1832 change.
    const idleDelay = Duration(seconds: 8);

    for (final kind in ['audio', 'held', 'ringing']) {
      testWidgets('controls hidden over the video come back when the call becomes $kind', (tester) async {
        final video = VideoCall();
        await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [video], focusedCall: video));
        await tester.pump(idleDelay);
        expect(controlsOpacity(tester), 0);
        final before = tester.state(find.byType(CallActiveScaffold));

        final next = makeCall(
          callId: 'next',
          held: kind == 'held',
          processingStatus: kind == 'ringing' ? CallProcessingStatus.incomingFromOffer : CallProcessingStatus.connected,
          acceptedTime: kind == 'ringing' ? null : DateTime(2024),
        );
        await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [next], focusedCall: next));
        expect(tester.state(find.byType(CallActiveScaffold)), same(before), reason: 'the same screen, another call');
        await tester.pump(kThemeAnimationDuration);
        expect(controlsOpacity(tester, of: kind == 'ringing' ? find.byType(IncomingCallActions) : null), 1);
        await teardownCallScaffold(tester);
      });
    }

    testWidgets('a replacement one-way video call waits for a frame of its own', (tester) async {
      // The previous call's picture was probed and found renderable; the next
      // call has a track but its first frame is still on its way. The
      // controls have nothing to hide behind yet.
      final previous = VideoCall(cameraOn: false);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [previous], focusedCall: previous));
      await tester.pump(const Duration(milliseconds: 1));
      final before = tester.state(find.byType(CallActiveScaffold));

      final track = _PendingFrameTrack();
      final next = _oneWayVideoCall('next', track);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [next], focusedCall: next));
      expect(tester.state(find.byType(CallActiveScaffold)), same(before));
      await tester.pump(const Duration(seconds: 6));
      expect(track.captures, greaterThan(0), reason: 'the new track is being probed');
      expect(track.frame.isCompleted, isFalse);
      final opacity = controlsOpacity(tester);

      track.frame.completeError(StateError('test finished'));
      await tester.pump();
      await teardownCallScaffold(tester);
      expect(opacity, 1, reason: 'the replacement call has delivered no frame to uncover');
    });

    testWidgets('a track replaced within the same call is probed afresh', (tester) async {
      // A renegotiation hands the same call another remote track. What the
      // old track showed says nothing about the new one.
      final oldTrack = _PendingFrameTrack();
      final call = _oneWayVideoCall('same', oldTrack);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await tester.pump(const Duration(milliseconds: 1));
      oldTrack.frame.completeError(StateError('capture failed, counts as a picture'));
      await tester.pump();
      final before = tester.state(find.byType(CallActiveScaffold));

      final newTrack = _PendingFrameTrack();
      final renegotiated = _oneWayVideoCall('same', newTrack);
      await pumpCallScaffold(
        tester,
        buildCallScaffold(callBloc, activeCalls: [renegotiated], focusedCall: renegotiated),
      );
      expect(tester.state(find.byType(CallActiveScaffold)), same(before));
      await tester.pump(const Duration(seconds: 6));
      expect(newTrack.captures, greaterThan(0));
      expect(newTrack.frame.isCompleted, isFalse);
      final opacity = controlsOpacity(tester);

      newTrack.frame.completeError(StateError('test finished'));
      await tester.pump();
      await teardownCallScaffold(tester);
      expect(opacity, 1, reason: 'the new track has delivered no frame to uncover');
    });

    testWidgets('a track swapped inside the stream, with no new call state, is caught by the next probe', (
      tester,
    ) async {
      // The stream object stays the same and only its track list changes, so
      // nothing rebuilds the screen; the periodic probe notices on its own.
      final oldTrack = _PendingFrameTrack();
      final stream = _RemoteStream(oldTrack);
      final call = _oneWayVideoCall('same', oldTrack, stream: stream);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call));
      await tester.pump(const Duration(milliseconds: 1));
      oldTrack.frame.completeError(StateError('capture failed, counts as a picture'));
      await tester.pump();

      final newTrack = _PendingFrameTrack();
      stream.track = newTrack;
      await tester.pump(const Duration(seconds: 6));
      expect(newTrack.captures, greaterThan(0));
      expect(newTrack.frame.isCompleted, isFalse);
      final opacity = controlsOpacity(tester);

      newTrack.frame.completeError(StateError('test finished'));
      await tester.pump();
      await teardownCallScaffold(tester);
      expect(opacity, 1, reason: 'the swapped-in track has delivered no frame to uncover');
    });

    testWidgets('a capture still pending from the previous call cannot authorise hiding on the next', (tester) async {
      // The old stream closes once the call is gone and its capture fails; a
      // failed capture counts as a renderable frame - for the call it was
      // taken on, which is no longer the one on screen.
      final oldTrack = _PendingFrameTrack();
      final previous = _oneWayVideoCall('previous', oldTrack);
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [previous], focusedCall: previous));
      await tester.pump(const Duration(milliseconds: 1));
      expect(oldTrack.captures, 1);

      final nextTrack = _PendingFrameTrack();
      final next = _oneWayVideoCall('next', nextTrack);
      final before = tester.state(find.byType(CallActiveScaffold));
      await pumpCallScaffold(tester, buildCallScaffold(callBloc, activeCalls: [next], focusedCall: next));
      expect(tester.state(find.byType(CallActiveScaffold)), same(before));
      oldTrack.frame.completeError(StateError('previous stream is closed'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(nextTrack.captures, greaterThan(0));
      expect(nextTrack.frame.isCompleted, isFalse);
      final opacity = controlsOpacity(tester);

      nextTrack.frame.completeError(StateError('test finished'));
      await tester.pump();
      await teardownCallScaffold(tester);
      expect(opacity, 1, reason: 'the old capture must not activate the new call\'s auto-hide');
    });
  });
}

/// A remote video track whose frame capture stays pending until the test
/// completes it, counting how often it was asked.
class _PendingFrameTrack extends Fake implements MediaStreamTrack {
  final frame = Completer<ByteBuffer>();
  int captures = 0;

  @override
  Future<ByteBuffer> captureFrame() {
    captures++;
    return frame.future;
  }
}

/// A remote stream whose single video track can be swapped, the way a
/// renegotiation replaces a track inside the stream that stays.
class _RemoteStream extends Fake implements MediaStream {
  _RemoteStream(this.track);

  MediaStreamTrack track;

  @override
  List<MediaStreamTrack> getVideoTracks() => [track];
}

/// A connected call with the own camera off and the far side's video track
/// present - a real ActiveCall, so remoteVideo and isCameraActive are the
/// production getters over these streams.
ActiveCall _oneWayVideoCall(String id, MediaStreamTrack track, {MediaStream? stream}) => ActiveCall(
  callId: id,
  direction: CallDirection.incoming,
  line: 0,
  handle: kHandle,
  createdTime: DateTime(2024),
  video: false,
  remoteStream: stream ?? _RemoteStream(track),
  processingStatus: CallProcessingStatus.connected,
  acceptedTime: DateTime(2024),
  displayName: id,
);
