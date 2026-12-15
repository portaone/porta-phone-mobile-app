import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/leading_avatar.dart';

import 'call_active_scaffold_harness.dart';

/// A participant of a room somebody else holds sees it as its host does: who
/// is in it as rows on the default screen, each with the picture the room
/// sends, and the same tiles one tap further - with nothing that acts on
/// anybody.
void main() {
  late MockCallBloc callBloc;

  setUp(() {
    callBloc = newCallBloc();
    pinPortraitSurface();
    var textures = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('FlutterWebRTC.Method'),
      (call) async => call.method == 'createVideoRenderer' ? {'textureId': ++textures} : null,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('FlutterWebRTC.Method'),
      null,
    );
  });

  final host = makeCall(callId: 'host', acceptedTime: DateTime(2024), displayName: 'Operator');
  final other = makeCall(
    callId: 'other',
    acceptedTime: DateTime(2024),
    displayName: 'Clara Diaz',
    held: true,
  ).copyWith(line: 1);
  const conferences = CallCapabilitiesConfig(isConferenceEnabled: true, isConferenceVideoEnabled: true);

  InvitedConferenceVideo room({bool video = true, Set<int> speaking = const {}}) => InvitedConferenceVideo(
    line: 0,
    participants: const [
      InvitedParticipant(feed: 1, name: 'Alice Host', host: true),
      InvitedParticipant(feed: 3, name: 'Carol Web'),
      InvitedParticipant(feed: 4, name: 'Dan Voice', muted: true),
    ],
    feeds: video
        ? {
            1: ParticipantCamera(stream: _Camera('alice'), trackId: 'alice-video'),
            3: ParticipantCamera(stream: _Camera('carol'), trackId: 'carol-video'),
          }
        : const {},
    speaking: speaking,
  );

  Widget screen({InvitedConferenceVideo? invited, List<ActiveCall>? calls, ActiveCall? focused}) {
    final activeCalls = calls ?? [host];
    final shown = invited ?? room();
    when(() => callBloc.state).thenReturn(CallState(activeCalls: activeCalls, invitedVideo: shown));
    return buildCallScaffold(
      callBloc,
      activeCalls: activeCalls,
      focusedCall: focused ?? host,
      callConfig: conferences,
      keepControlsVisible: true,
      invitedVideo: shown,
    );
  }

  Finder byId(String id) => find.bySemanticsIdentifier(id);

  bool fullScreenShown() => find.byType(ConferenceFullScreen).evaluate().isNotEmpty;

  testWidgets('the default screen lists who is in the room, as a host\'s panel does', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen(invited: room(speaking: {3, 4})));

    expect(find.byType(InvitedConferencePanel), findsOneWidget);
    expect(
      find.text('CONFERENCE - 4 PARTICIPANTS'),
      findsOneWidget,
      reason: 'three others and this client, as the tiles count',
    );
    for (final name in ['Alice Host', 'Carol Web', 'Dan Voice']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.textContaining('Host'), findsWidgets);
    expect(find.text('In the conference'), findsOneWidget);
    expect(find.text('Muted for everyone'), findsOneWidget, reason: 'what the host did to Dan is said');
    for (final index in ['', '2', '3']) {
      expect(byId('$conferenceParticipantRowId$index'), findsOneWidget);
    }
    expect(byId('${conferenceParticipantSpeakingId}2'), findsOneWidget, reason: 'the room says Carol speaks');
    expect(byId('${conferenceParticipantSpeakingId}3'), findsOneWidget, reason: 'and Dan with her, at once');
    expect(byId(conferenceParticipantSpeakingId), findsNothing);

    // Nothing acts on anybody from a participant's screen.
    expect(byId(conferenceParticipantMuteId), findsNothing);
    expect(byId(conferenceParticipantMenuId), findsNothing);
    expect(find.byType(CallRemoteAvatar), findsNWidgets(1), reason: 'the host\'s row has his picture; no large one');
    // The call's own video is not what the participant looks at.
    expect(find.byType(RTCVideoView), findsNothing, reason: 'no picture before a first frame, none of the call');

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('a participant is named as an ordinary call names him: the contact, then the room', (tester) async {
    final carol = Contact(id: 3, sourceType: ContactSourceType.local, kind: ContactKind.visible, firstName: 'Carol');
    final named = InvitedConferenceVideo(
      line: 0,
      participants: [
        const InvitedParticipant(feed: 1, name: 'Alice Host', number: '1001', host: true),
        InvitedParticipant(feed: 3, name: '1003', number: '1003', contact: carol),
        const InvitedParticipant(feed: 4, number: '1004'),
        const InvitedParticipant(feed: 100, name: 'Guest'),
      ],
      feeds: {3: ParticipantCamera(stream: _Camera('carol'), trackId: 'carol-video')},
    );
    await pumpCallScaffold(tester, screen(invited: named));

    for (final name in ['Alice Host', 'Carol', '1004', 'Guest']) {
      expect(find.text(name), findsOneWidget, reason: '$name on its row');
    }
    expect(find.text('1003'), findsNothing, reason: 'the contact stands in for the number the room gives as a name');
    expect(
      tester.widgetList<LeadingAvatar>(find.byType(LeadingAvatar)).map((avatar) => avatar.username),
      containsAll(['Carol', '1004', 'Guest']),
      reason: 'the pictures are made of the same names',
    );

    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();
    expect(find.text('Carol'), findsWidgets, reason: 'the tile names her the same way');
    expect(find.text('1003'), findsNothing);

    await teardownCallScaffold(tester);
  });

  testWidgets('the tiles open from the header and from a row, a participant by a tap on his tile', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen());

    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isTrue);
    expect(find.text('Conference · 4 participants'), findsOneWidget, reason: 'three others and this client');
    for (final index in ['', '2', '3']) {
      expect(byId('$conferenceTileId$index'), findsOneWidget);
    }
    // No menu of a participant: nobody is muted or dropped from here.
    expect(byId(conferenceTileMoreId), findsNothing);
    expect(byId(conferenceFullScreenAddId), findsNothing);

    // The tile's identified node keeps its role whether he can be tapped or not (on the web a node
    // that changes its role loses its identifier): his name and the tap are one node under it.
    String said(String id) {
      final node = tester.getSemantics(byId(id));
      final parts = <String>['"${node.label}" button=${node.getSemanticsData().flagsCollection.isButton}'];
      node.visitChildren((child) {
        parts.add('"${child.label}" button=${child.getSemanticsData().flagsCollection.isButton}');
        return true;
      });
      return parts.join(' > ');
    }

    expect(said('${conferenceTileId}2'), '"" button=false > "Carol Web" button=true');

    await tester.tap(byId('${conferenceTileId}2'));
    await tester.pumpAndSettle();
    expect(byId(conferenceParticipantPageId), findsOneWidget);
    expect(said('${conferenceTileId}2'), '"" button=false > "Carol Web" button=false', reason: 'large, no tap');
    expect(byId(conferenceTileOpenId), findsNothing, reason: 'the tap shows him large at once');
    expect(find.text('Carol Web'), findsWidgets);

    await tester.tap(byId(conferenceFullScreenBackId));
    await tester.pumpAndSettle();
    expect(byId(conferenceParticipantPageId), findsNothing);
    await tester.tap(byId(conferenceFullScreenBackId));
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isFalse);

    await tester.tap(byId('${conferenceParticipantRowId}3'));
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isTrue, reason: 'a row is the big way into the tiles');

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('a participant whose video this phone cannot decode has a notice on his tile', (tester) async {
    final semantics = tester.ensureSemantics();
    final base = room();
    // The session leaves a declined stream out of the feeds: Carol has none left.
    final undecodable = InvitedConferenceVideo(
      line: base.line,
      participants: base.participants,
      feeds: {1: base.feeds[1]!},
      undecodable: const {3},
    );
    await pumpCallScaffold(tester, screen(invited: undecodable));

    expect(byId(numberedId(conferenceParticipantVideoUndecodableId, 1)), findsOneWidget, reason: 'Carol\'s row');
    expect(byId(numberedId(conferenceParticipantVideoUndecodableId, 0)), findsNothing);
    expect(byId(numberedId(conferenceParticipantVideoUndecodableId, 2)), findsNothing);

    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();

    expect(find.byType(VideoNotSupportedBadge), findsOneWidget, reason: 'the same badge on Carol\'s tile');
    expect(byId(numberedId(conferenceTileVideoUndecodableId, 1)), findsOneWidget, reason: 'Carol is the second tile');
    expect(byId(numberedId(conferenceTileVideoUndecodableId, 0)), findsNothing, reason: 'Alice\'s video is decoded');
    expect(byId(numberedId(conferenceTileVideoUndecodableId, 2)), findsNothing, reason: 'Dan sends no video');
    expect(find.text('Video not supported'), findsOneWidget);
    final labels = <String>[];
    final node = tester.getSemantics(byId(numberedId(conferenceTileVideoUndecodableId, 1)));
    labels.add(node.label);
    node.visitChildren((child) {
      labels.add(child.label);
      return true;
    });
    expect(labels, contains('Video not supported'), reason: 'the notice is said under its own id');

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets(
    'a participant with a camera the phone shows has no notice, though another of his streams is not decoded',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final base = room();
      await pumpCallScaffold(
        tester,
        screen(
          invited: InvitedConferenceVideo(
            line: base.line,
            participants: base.participants,
            feeds: base.feeds,
            undecodable: const {3},
          ),
        ),
      );
      await tester.tap(byId(conferenceFullScreenId));
      await tester.pumpAndSettle();

      expect(find.text('Video not supported'), findsNothing, reason: 'Carol\'s camera is shown');
      expect(byId(numberedId(conferenceTileVideoUndecodableId, 1)), findsNothing);

      semantics.dispose();
      await teardownCallScaffold(tester);
    },
  );

  testWidgets('no tile has the notice while every video is decoded', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen());
    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();

    expect(find.text('Video not supported'), findsNothing);
    for (final index in [0, 1, 2]) {
      expect(byId(numberedId(conferenceTileVideoUndecodableId, index)), findsNothing);
    }

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('the bar of the tiles acts on the call and on this client\'s camera in the room', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen());
    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();

    await tester.tap(byId(conferenceFullScreenMicId));
    await tester.tap(byId(conferenceFullScreenCameraId));
    await tester.tap(byId(conferenceFullScreenEndId));
    await tester.pump();

    verify(() => callBloc.add(const CallControlEvent.setMuted('host', true))).called(1);
    verify(() => callBloc.add(const CallControlEvent.conferenceCameraEnabled(true))).called(1);
    verify(() => callBloc.add(const CallControlEvent.ended('host', endedBy: CallkeepEndedBy.user))).called(1);

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('a room without video has its rows and no way into tiles', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen(invited: room(video: false)));

    expect(find.byType(InvitedConferencePanel), findsOneWidget);
    expect(byId(conferenceFullScreenId), findsNothing);
    expect(byId(conferenceParticipantRowId), findsNothing, reason: 'a row with nothing to open is no button');
    expect(find.text('Carol Web'), findsOneWidget);

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('a camera turned on in a room of voices opens the tiles; a screen over video does not', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen(invited: room(video: false)));
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isFalse);

    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isTrue);
    await teardownCallScaffold(tester);

    // The call brought back from minimized over the same room.
    await pumpCallScaffold(tester, screen());
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isFalse);

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('the tiles close when the call is held, and another call focused shows no room', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen());
    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isTrue);

    final held = host.copyWith(held: true);
    await tester.pumpWidget(screen(calls: [held], focused: held));
    await tester.pumpAndSettle();
    expect(fullScreenShown(), isFalse, reason: 'a held call is not in the room\'s tiles');
    expect(find.byType(InvitedConferencePanel), findsOneWidget, reason: 'who is in the room is still said');

    await tester.pumpWidget(screen(calls: [held, other.copyWith(held: false)], focused: other));
    await tester.pumpAndSettle();
    expect(find.byType(InvitedConferencePanel), findsNothing, reason: 'the screen is about the other call');

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('another call beside the room keeps its row under the panel', (tester) async {
    await pumpCallScaffold(tester, screen(calls: [host, other]));

    expect(find.byType(InvitedConferencePanel), findsOneWidget);
    expect(find.text('Clara Diaz'), findsOneWidget);

    await teardownCallScaffold(tester);
  });

  testWidgets('what stands of the call itself is said under the header', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCallScaffold(tester, screen());
    expect(byId(conferenceCallNoteId), findsNothing, reason: 'a call that only lasts says nothing more');

    // The rows are about the others: the call's own block is not there to say these.
    final held = host.copyWith(held: true);
    await tester.pumpWidget(screen(calls: [held], focused: held));
    await tester.pump();
    expect(find.descendant(of: byId(conferenceCallNoteId), matching: find.text('On hold')), findsOneWidget);

    final muted = host.copyWith(peerReportedConferenceMute: true);
    await tester.pumpWidget(screen(calls: [muted], focused: muted));
    await tester.pump();
    expect(find.text('The other side says you are muted'), findsOneWidget);

    semantics.dispose();
    await teardownCallScaffold(tester);
  });

  testWidgets('a room of many at a large text keeps the controls on the screen', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final many = InvitedConferenceVideo(
      line: 0,
      participants: [
        for (var i = 0; i < 8; i++)
          InvitedParticipant(
            feed: i == 0 ? 1 : i + 2,
            name: 'Participant with a very long name number $i of the room',
            host: i == 0,
          ),
      ],
      feeds: {1: ParticipantCamera(stream: _Camera('alice'), trackId: 'alice-video')},
    );
    await pumpCallScaffold(tester, screen(invited: many));
    await tester.pump();

    expect(tester.takeException(), isNull, reason: 'the list scrolls in its slot, as a host\'s does');
    expect(find.byType(InvitedConferencePanel), findsOneWidget);

    await teardownCallScaffold(tester);
  });

  testWidgets('a share of this client to the room is marked and stopped from the tiles', (tester) async {
    final semantics = tester.ensureSemantics();
    const share = ScreenShareState(
      target: RoomScreenShareTarget(invitedCallId: 'host'),
      status: ScreenShareStatus.sharing,
    );
    when(() => callBloc.state).thenReturn(CallState(activeCalls: [host], invitedVideo: room(), screenShare: share));
    await pumpCallScaffold(
      tester,
      buildCallScaffold(
        callBloc,
        activeCalls: [host],
        focusedCall: host,
        callConfig: conferences,
        keepControlsVisible: true,
        invitedVideo: room(),
        screenShare: share,
      ),
    );
    await tester.tap(byId(conferenceFullScreenId));
    await tester.pumpAndSettle();

    expect(byId(callScreenShareConferenceBadgeId), findsOneWidget);
    await tester.tap(byId(conferenceFullScreenMoreId));
    await tester.pumpAndSettle();
    await tester.tap(byId(callScreenShareConferenceId));
    await tester.pumpAndSettle();
    verify(() => callBloc.add(const CallControlEvent.screenShareStopped('host'))).called(1);

    semantics.dispose();
    await teardownCallScaffold(tester);
  });
}

class _Camera extends Fake implements MediaStream {
  _Camera(this.id);

  @override
  final String id;

  @override
  String get ownerTag => 'room';

  @override
  List<MediaStreamTrack> getVideoTracks() => const [];
}
