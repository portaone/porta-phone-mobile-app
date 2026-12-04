// The call screen on a phone: the call screen's routes, the default screen
// with the call's controls (CallControls) first, the room in full screen and
// one participant of it over it. Used by CallActiveScaffold in its handset
// layout; the watch's counterpart is CallScreenWatch, on the same routes.
//
// The room is this client's own, or one somebody else holds and this client
// takes part in through the focused call (CallScreenParams.invitedRoom).
//
// Steps: the room opens in full screen by itself once a picture - a camera
// or a shared screen - shows up in it while the screen is up, and by hand
// through openConferenceFullScreen; a screen that comes up over a room with a
// picture already starts on the default screen. The stack is declared from
// what is open and what still applies - a call ringing, the focus moving out
// of the room or the room ending bring back the default screen, and the room
// comes back by itself once they are gone, a participant who leaves takes his
// page with him; back pops the top page (_onPopRoute), and the user leaving
// the tiles keeps that room on the default screen until it ends or is opened
// again by hand.
//
// The first page shows what this widget hands over in CallScreenHomeScope,
// the room's pages read CallScreenHandsetScope (conference_full_screen_pages
// .dart); the routes are callScreenRoutes of the app router. They cover the
// whole screen and each page keeps off the system's areas itself, so the
// menus the controls open in them are placed and dimmed against the screen,
// and close with it.
import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/app/router/app_router_observer.dart';
import 'package:webtrit_phone/models/models.dart';

import '../models/models.dart';
import '../utils/compact_auto_reset_controller.dart';
import '../widgets/call_controls.dart';
import '../widgets/call_screen_home_scope.dart';

class CallScreenHandset extends StatefulWidget {
  const CallScreenHandset({
    super.key,
    required this.compact,
    required this.callStatus,
    required this.popupMenuItems,
    required this.params,
  });

  /// Whether the controls are put away; the menus they left open in the
  /// routes are closed when they are.
  final CompactAutoResetController compact;

  final CallStatus callStatus;
  final List<PopupMenuEntry<void>> popupMenuItems;
  final CallScreenParams params;

  @override
  State<CallScreenHandset> createState() => CallScreenHandsetState();
}

class CallScreenHandsetState extends State<CallScreenHandset> {
  /// Whether the room is open in full screen, and which participant of it.
  bool _room = false;
  String? _participant;

  /// The room the user closed the full screen of (see [_roomKey]); it does not
  /// open by itself again for that room. `null` while the user has closed none.
  Object? _closedByUser;

  @override
  void initState() {
    super.initState();
    // The tiles open by themselves on a change the user sees: a picture showing
    // up in the room while this screen is up. A screen that comes up over a
    // room that already has one - the call brought back from minimized - starts
    // on the default screen and leaves that room's tiles to the user, whatever
    // was open when the screen went away: nothing keeps it while the screen is
    // gone, and coming back to the call's own screen is what the user expects.
    // The picture is the room's whether or not the room shows now: a screen
    // that comes up for a call ringing or a call outside the room - while the
    // call is minimized, or through Add - does not open the tiles once the
    // focus is back in the room either.
    if (_roomHasPicture(widget.params)) _closedByUser = _roomKey(widget.params);
  }

  /// Opens the room in full screen over the default screen. Opened by hand,
  /// the room is the user's to keep again: it comes back by itself after a
  /// call that took its place.
  void openConferenceFullScreen() {
    if (!_roomApplies(widget.params)) return;
    setState(() {
      _room = true;
      _closedByUser = null;
    });
  }

  /// Names the room the screen is about, so closing its full screen by hand
  /// holds for that room only: this client's own room by the room the server
  /// gave it, somebody else's by the line of the call this client takes part
  /// through. `null` while there is no room.
  static Object? _roomKey(CallScreenParams params) {
    if (params.conference.isPresent) return ('hosted', params.conference.room);
    final invited = params.invitedVideo;
    return invited == null ? null : ('invited', invited.line);
  }

  /// Whether the room the screen is about has a picture - a camera or a shared
  /// screen, this client's own included - whether or not it applies now.
  static bool _roomHasPicture(CallScreenParams params) {
    if (params.conference.isPresent) return params.conference.hasVideo || params.roomScreenShare != null;
    return params.invitedVideo?.hasVideo ?? false;
  }

  /// Whether the room opens in full screen by itself now: it has a picture to
  /// show - a camera or a shared screen, this client's own included - and the
  /// user has not closed it for this room. A room of voices only stays on the
  /// default screen, where its list says more about who is in it than the
  /// tiles' avatars would; a picture showing up later, a camera turned on in
  /// the room, opens it then.
  ///
  /// The picture is what makes the control that opens the room by hand
  /// available ([CallScreenParams.onConferenceFullScreen]), and the room must
  /// apply as for that control: a ringing call or the focus outside the room
  /// keeps the default screen, and the room comes back by itself once they
  /// are gone.
  bool _opensByItself(CallScreenParams params) =>
      params.onConferenceFullScreen != null && _roomApplies(params) && _closedByUser != _roomKey(params);

  /// Whether the room may be in full screen: the focused call is one of its
  /// legs and nothing rings.
  static bool roomApplies(ConferenceState conference, ActiveCall focusedCall) =>
      conference.isPresent && !focusedCall.isIncomingRinging && conference.isLeg(focusedCall.callId);

  /// Whether a room somebody else holds may be in full screen: the focused
  /// call is this client's part in it, answered and not held.
  static bool invitedRoomApplies(InvitedConferenceVideo? invited, ActiveCall focusedCall) =>
      invited != null && !focusedCall.isIncomingRinging && !focusedCall.held;

  static bool _roomApplies(CallScreenParams params) =>
      roomApplies(params.conference, params.focusedCall) || invitedRoomApplies(params.invitedRoom, params.focusedCall);

  /// Whether [id] names somebody of the room in full screen: a leg of this
  /// client's own, or a participant somebody else's room lists.
  static bool _inRoom(CallScreenParams params, String id) =>
      params.conference.isLeg(id) ||
      (params.invitedRoom?.participants.any((participant) => InvitedConferenceVideo.idOf(participant.feed) == id) ??
          false);

  @override
  void didUpdateWidget(covariant CallScreenHandset oldWidget) {
    super.didUpdateWidget(oldWidget);
    final params = widget.params;
    // Calling somebody in through Add moves the focus out of the room: the
    // default screen shows that call, as it shows a ringing one and the end
    // of the room. The focus moving from one leg to another - the first leg
    // leaving a room that goes on - keeps the room open.
    if (!_roomApplies(params)) {
      _room = false;
      _participant = null;
    } else if (_participant != null && !_inRoom(params, _participant!)) {
      _participant = null;
    }
    // A room that has ended takes the user's choice with it: the next room
    // opens by itself again.
    if (_closedByUser != null && _closedByUser != _roomKey(params)) _closedByUser = null;
    if (!_room && _opensByItself(params)) {
      _room = true;
      // The tiles bring their own control bar; controls the default screen had
      // put away would come back hidden over them. After the frame: the
      // controller's listeners rebuild the screen this build is part of.
      final compact = widget.compact;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // The call may have ended in that frame, and the controller with it.
        if (mounted) compact.setCompact(false, reason: 'conference full screen opened by itself');
      });
    }
  }

  void _openParticipant(String callId) => setState(() => _participant = callId);

  void _closeParticipant() => setState(() => _participant = null);

  /// The user leaves the tiles - their back arrow, the system Back or the
  /// keypad of More: the room stays on the default screen until it ends or the
  /// user opens it again.
  void _closeRoom() => setState(() {
    _room = false;
    _participant = null;
    _closedByUser = _roomKey(widget.params);
  });

  /// Back pops the top page: a participant to the tiles, the tiles to the
  /// default screen.
  void _onPopRoute(RouteMatch route, Page<Object?> page) {
    if (route.name == ConferenceParticipantPageRoute.name) {
      _closeParticipant();
    } else if (route.name == ConferenceFullScreenPageRoute.name) {
      _closeRoom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final participant = _participant;
    return CallScreenHandsetScope(
      params: widget.params,
      participant: _room ? participant : null,
      onParticipantOpened: _openParticipant,
      onParticipantClosed: _closeParticipant,
      onRoomClosed: _closeRoom,
      child: _routes(
        routes: [
          const CallHomeScreenPageRoute(),
          if (_room) const ConferenceFullScreenPageRoute(),
          if (_room && participant != null) ConferenceParticipantPageRoute(callId: participant),
        ],
      ),
    );
  }

  Widget _routes({required List<PageRouteInfo> routes}) {
    return CallScreenHomeScope(
      builder: (context) => _ClosingMenusWhenPutAway(
        compact: widget.compact,
        child: Padding(
          padding: MediaQuery.paddingOf(context),
          child: CallControls(
            callStatus: widget.callStatus,
            popupMenuItems: widget.popupMenuItems,
            params: widget.params,
          ),
        ),
      ),
      // A container of its own: each page's route puts a barrier that blocks
      // the semantics painted before it in its container, and without one the
      // screen's own nodes under the controls - the gesture that hides them -
      // would drop out of what a screen reader can reach.
      //
      // The stack is declared, not pushed to: a phone shows its own pages
      // only, so a link or a restored stack naming a watch page never builds
      // one here. Analytics stays with the app's routes, the default screen
      // being the call screen they already report; the router's log and
      // route awareness come along.
      child: Semantics(
        container: true,
        child: AutoRouter.declarative(
          inheritNavigatorObservers: false,
          navigatorObservers: () => [AppRouterObserver(), AutoRouteObserver()],
          routes: (_) => routes,
          onPopRoute: _onPopRoute,
        ),
      ),
    );
  }
}

/// Closes the menus the controls opened in the routes once the controls are
/// put away: they hide with them, and one left open would come back with
/// them, or take the first Back unseen.
class _ClosingMenusWhenPutAway extends StatefulWidget {
  const _ClosingMenusWhenPutAway({required this.compact, required this.child});

  final CompactAutoResetController compact;
  final Widget child;

  @override
  State<_ClosingMenusWhenPutAway> createState() => _ClosingMenusWhenPutAwayState();
}

class _ClosingMenusWhenPutAwayState extends State<_ClosingMenusWhenPutAway> {
  @override
  void initState() {
    super.initState();
    widget.compact.addListener(_onCompactChanged);
  }

  @override
  void didUpdateWidget(covariant _ClosingMenusWhenPutAway oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.compact != widget.compact) {
      oldWidget.compact.removeListener(_onCompactChanged);
      widget.compact.addListener(_onCompactChanged);
    }
  }

  @override
  void dispose() {
    widget.compact.removeListener(_onCompactChanged);
    super.dispose();
  }

  void _onCompactChanged() {
    if (widget.compact.compact && mounted) Navigator.of(context).popUntil((route) => route is! PopupRoute);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What the room's pages on a phone read: the controls the screen hands over
/// and the steps between the pages, rebuilt with every change of the calls.
class CallScreenHandsetScope extends InheritedWidget {
  const CallScreenHandsetScope({
    super.key,
    required this.params,
    required this.participant,
    required this.onParticipantOpened,
    required this.onParticipantClosed,
    required this.onRoomClosed,
    required super.child,
  });

  final CallScreenParams params;

  /// The participant whose page is over the tiles, by call id; `null` while
  /// the tiles are on top.
  final String? participant;

  /// Opens one participant of the room over the tiles.
  final ValueChanged<String> onParticipantOpened;

  /// Brings back the tiles from one participant.
  final VoidCallback onParticipantClosed;

  /// Brings back the default screen.
  final VoidCallback onRoomClosed;

  /// The scope of the phone's call screen; `null` under any other host of the
  /// call screen's routes - a watch, which never opens the room's pages.
  static CallScreenHandsetScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CallScreenHandsetScope>();

  // The screen hands over new params with every build of its own.
  @override
  bool updateShouldNotify(CallScreenHandsetScope oldWidget) => true;
}
