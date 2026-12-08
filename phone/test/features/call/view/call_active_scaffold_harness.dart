/// Everything needed to put [CallActiveScaffold] on a test screen, kept out of
/// the test files so more than one of them can use it - the behaviour tests and
/// the accessibility tests look at the same screen from different angles.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call/view/call_active_scaffold.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';

import '../call_screen_router.dart';

class MockCallBloc extends MockBloc<CallEvent, CallState> implements CallBloc {}

/// Pins the test surface to a phone held upright (360x800 logical).
///
/// The default 800x600 test surface is LANDSCAPE, and since the screen picks
/// its arrangement by orientation, a suite written to pin the portrait
/// behaviour must say so explicitly or it silently tests the other layout.
/// Call from `setUp`; the surface resets itself after each test.
void pinPortraitSurface() {
  final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.single;
  view.physicalSize = const Size(1080, 2400);
  view.devicePixelRatio = 3;
  addTearDown(view.reset);
}

class MockAppPermissions extends Mock implements AppPermissions {}

/// A call bloc that answers with an empty state and records what it is sent.
MockCallBloc newCallBloc() {
  final callBloc = MockCallBloc();
  when(() => callBloc.state).thenReturn(const CallState());
  return callBloc;
}

const kHandle = CallkeepHandle.number('+380991234567');

ActiveCall makeCall({
  String callId = 'call-1',
  CallDirection direction = CallDirection.incoming,
  CallProcessingStatus processingStatus = CallProcessingStatus.connected,
  bool held = false,
  DateTime? acceptedTime,
  String? displayName,
  bool videoPermissionDenied = false,
}) {
  return ActiveCall(
    callId: callId,
    direction: direction,
    line: 0,
    handle: kHandle,
    createdTime: DateTime(2024),
    video: false,
    processingStatus: processingStatus,
    held: held,
    acceptedTime: acceptedTime,
    displayName: displayName,
    videoPermissionDenied: videoPermissionDenied,
  );
}

/// A connected video call with the other person's picture on the screen - the
/// only kind whose controls hide themselves after a few idle seconds.
///
/// The video flags are getters over live media streams, so they are answered
/// here instead of being assembled out of fake tracks. The picture is another
/// matter: the screen probes a frame of the remote video track before it
/// treats the picture as there, so the call carries one track to probe. Its
/// capture fails, and a failed capture counts as a renderable frame - the
/// screen would rather show a picture it could not check than hide one.
///
/// [cameraOn] is the own camera; the picture of the other person is there
/// either way. [framesArrive] false is a far side that announces video but
/// never delivers a frame worth showing: no track, so no probe ever succeeds.
class VideoCall extends ActiveCall {
  VideoCall({this.cameraOn = true, this.framesArrive = true, super.held, super.remoteCameraEnabled})
    : _remoteStream = framesArrive ? _UnprobableRemoteStream() : null,
      super(
        callId: 'video',
        direction: CallDirection.incoming,
        line: 0,
        handle: kHandle,
        createdTime: DateTime(2024),
        video: true,
        processingStatus: CallProcessingStatus.connected,
        acceptedTime: DateTime(2024),
        displayName: 'Anna Marchenko',
      );

  final bool cameraOn;
  final bool framesArrive;

  // One stream with one track for the life of the call, as a real call has:
  // the screen tells a probe of the current track from a stale one by
  // identity, and a fresh fake per read would make every answer stale.
  final MediaStream? _remoteStream;

  @override
  bool get isCameraActive => cameraOn;

  @override
  bool get remoteVideo => true;

  @override
  MediaStream? get remoteStream => _remoteStream;
}

/// A remote stream with one video track whose frames cannot be captured.
class _UnprobableRemoteStream extends Fake implements MediaStream {
  final _track = _UnprobableVideoTrack();

  @override
  List<MediaStreamTrack> getVideoTracks() => [_track];
}

class _UnprobableVideoTrack extends Fake implements MediaStreamTrack {
  @override
  Future<ByteBuffer> captureFrame() => throw StateError('no frames to capture in a test');
}

/// How visible the block that holds every call control currently is: 1 while it
/// is on screen, 0 once it has hidden itself.
///
/// Pass [of] to measure the block around something other than the action grid -
/// a ringing call has no grid, its buttons are the incoming ones.
double controlsOpacity(WidgetTester tester, {Finder? of}) {
  final within = of ?? find.byType(ActiveCallActions);
  final opacity = find.ancestor(of: within, matching: find.byType(AnimatedOpacity));
  return tester.widget<AnimatedOpacity>(opacity.first).opacity;
}

/// The hangup control stands for the whole block below - they hide and come
/// back together.
final hangupControl = find.bySemanticsIdentifier(callActionsHangupId);

/// The controls a screen reader can reach, in the order it would step through
/// them.
///
/// Hiding the block draws it at zero opacity, and that drops the whole subtree
/// out of this list while every widget stays where it was - so a widget finder
/// proves nothing about it, and these tests read the traversal instead.
Iterable<String> reachableControls(WidgetTester tester) =>
    tester.semantics.simulatedAccessibilityTraversal().map((node) => node.getSemanticsData().identifier);

Widget buildCallScaffold(
  CallBloc callBloc, {
  required List<ActiveCall> activeCalls,
  required ActiveCall focusedCall,
  AppPermissions? appPermissions,
  bool keepControlsVisible = false,
  CallCapabilitiesConfig callConfig = const CallCapabilitiesConfig(),
  bool canMerge = false,
  bool canAdd = false,
  ConferenceState conference = const ConferenceState(),
  bool conferenceParked = false,
  LinkedCall? linkedCall,
  HandOver? handOver,
  DestinationPickingCubit? picking,
  bool canStartAttendedTransfer = true,
  AddParticipantAvailability addParticipantAvailability = AddParticipantAvailability.hidden,
  bool canShareScreen = false,
  ScreenShareState? screenShare,
  InvitedConferenceVideo? invitedVideo,
  CrmButtonConfig? crmButton,
  bool inConferenceWithoutVideo = false,
  bool screenShareSupported = false,
}) {
  // The share as the screen reads it: from the state, as CallScreen does.
  final shareState = CallState(activeCalls: activeCalls, conference: conference, screenShare: screenShare);
  Widget scaffold = BlocProvider<CallBloc>.value(
    value: callBloc,
    child: CallActiveScaffold(
      callStatus: CallStatus.ready,
      activeCalls: activeCalls,
      focusedCall: focusedCall,
      audioDevice: null,
      availableAudioDevices: const [],
      callConfig: callConfig,
      canMerge: canMerge,
      canAdd: canAdd,
      conference: conference,
      conferenceParked: conferenceParked,
      invitedVideo: invitedVideo,
      localePlaceholderBuilder: null,
      remotePlaceholderBuilder: null,
      keepControlsVisible: keepControlsVisible,
      linkedCall: linkedCall,
      // As the screen reads it: from the state, unless a test says otherwise.
      handOver:
          handOver ??
          CallState(
            linesCount: 3,
            activeCalls: activeCalls,
            conference: conference,
            linkedCall: linkedCall,
          ).handOverFor(focusedCall.callId),
      canStartAttendedTransfer: canStartAttendedTransfer,
      addParticipantAvailability: addParticipantAvailability,
      canShareScreen: canShareScreen,
      // As the screen reads it: the room's for a leg, else the call's own.
      screenShare: shareState.screenShareOf(focusedCall.callId),
      roomScreenShare: shareState.roomScreenShare,
      screenShareHoldsCamera: screenShare?.target == CallScreenShareTarget(focusedCall.callId),
      crmButton: crmButton,
      inConferenceWithoutVideo: inConferenceWithoutVideo,
      screenShareSupported: screenShareSupported,
    ),
  );
  // Only a transfer or a call to join that asks the lists for a choice needs
  // them; provide them on demand, with the controller the choice is submitted
  // through.
  if (picking != null) {
    scaffold = BlocProvider<DestinationPickingCubit>.value(
      value: picking,
      child: CallControllerScope(
        controller: CallController(callBloc: callBloc),
        child: scaffold,
      ),
    );
  }
  // Only the camera permission-denied tap reads AppPermissions; provide it on demand.
  if (appPermissions != null) {
    scaffold = Provider<AppPermissions>.value(value: appPermissions, child: scaffold);
  }
  return ThemeProvider(
    settings: const ThemeSettings(),
    lightDynamic: null,
    darkDynamic: null,
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // No router in the harness: hide the AutoRouter-backed back button.
      theme: ThemeData(
        extensions: [CallScreenStyles(primary: CallScreenStyle(appBar: const AppBarStyle(showBackButton: false)))],
      ),
      // Under a route with the call screen's pages as children, as in the
      // app: the handset's controls are the first of them.
      home: CallScreenRouter(child: scaffold),
    ),
  );
}

/// Pumps [scaffold] from [buildCallScaffold] until the controls are on it:
/// the harness's router and the call screen's own each bring up their first
/// page a frame later.
Future<void> pumpCallScaffold(WidgetTester tester, Widget scaffold) async {
  await tester.pumpWidget(scaffold);
  for (var frame = 0; frame < 4 && find.byType(CallHomeScreenPage).evaluate().isEmpty; frame++) {
    await tester.pump();
  }
  expect(find.byType(CallHomeScreenPage), findsOneWidget, reason: 'the call screen brings up its first page');
}

/// Disposes the scaffold (cancelling its periodic probe timer) and flushes the
/// one-shot interaction-debounce timer so the test ends with no pending timers.
Future<void> teardownCallScaffold(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}
