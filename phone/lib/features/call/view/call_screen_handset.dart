// The call screen on a phone: the call screen's routes, the default screen
// with the call's controls (CallControls) first, the room in full screen and
// one participant of it over it, and the CRM page of the call on top. Used by
// CallActiveScaffold in its handset layout; the watch's counterpart is
// CallScreenWatch, on the same routes.
//
// The room is this client's own, or one somebody else holds and this client
// takes part in through the focused call (CallScreenParams.invitedRoom).
//
// Steps: the routes are declared from ConferenceFullScreenOpenState, which
// the screen hands the room (CallScreenParams.conferenceOnScreen) on every
// change of the calls: the room opens in full screen by itself once, on its
// first video, and by hand through openConferenceFullScreen; the CRM page is
// opened through openCrmPage and closes as a watch's pages do, when the focus
// leaves its call or a call rings, and with the call screen when the call
// ends; back pops the top page (_onPopRoute).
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
import 'conference_full_screen_open_state.dart';
import '../widgets/call_controls.dart';
import '../widgets/call_screen_home_scope.dart';

class CallScreenHandset extends StatefulWidget {
  const CallScreenHandset({
    super.key,
    required this.compact,
    required this.callStatus,
    required this.popupMenuItems,
    required this.params,
    this.onPageOpenChanged,
  });

  /// Whether the controls are put away; the menus they left open in the
  /// routes are closed when they are.
  final CompactAutoResetController compact;

  final CallStatus callStatus;
  final List<PopupMenuEntry<void>> popupMenuItems;
  final CallScreenParams params;

  /// Whether a page the person reads - the CRM page - is over the call, so
  /// the screen keeps the controls from hiding while it is.
  final ValueChanged<bool>? onPageOpenChanged;

  @override
  State<CallScreenHandset> createState() => CallScreenHandsetState();
}

class CallScreenHandsetState extends State<CallScreenHandset> {
  /// Which of the room's pages are open; [ConferenceFullScreenOpenState] holds the rules.
  late final ConferenceFullScreenOpenState _fullScreen;

  @override
  void initState() {
    super.initState();
    _fullScreen = ConferenceFullScreenOpenState(widget.params.conferenceOnScreen);
  }

  /// Opens the room in full screen over the default screen.
  void openConferenceFullScreen() => setState(() => _fullScreen.openByUser(widget.params.conferenceOnScreen));

  /// The CRM page over the call screen's pages and the call it was opened
  /// for; `null` while none is open.
  ({String callId, EmbeddedData page})? _crmPage;

  /// Opens the CRM [page] of the call [callId] on top of the call screen's
  /// pages; the call goes on under it.
  void openCrmPage(String callId, EmbeddedData page) {
    setState(() => _crmPage = (callId: callId, page: page));
    widget.onPageOpenChanged?.call(true);
  }

  void _closeCrmPage() {
    if (_crmPage == null) return;
    setState(() => _crmPage = null);
    widget.onPageOpenChanged?.call(false);
  }

  @override
  void didUpdateWidget(covariant CallScreenHandset oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The CRM page is about the call it was opened for, as a watch's pages
    // are (CallScreenWatch): when the focus leaves that call or the call is
    // hung up, the screen shows the calls. So it does when a call starts
    // ringing, also one that does not take the focus from a call the person
    // picked: the screen under the page is where it is answered. After the
    // frame: the screen this build is part of hears that the page closed.
    final focused = widget.params.focusedCall;
    bool rangBefore(ActiveCall call) =>
        oldWidget.params.activeCalls.any((before) => before.callId == call.callId && before.isIncomingRinging);
    final startedRinging = widget.params.activeCalls.any((call) => call.isIncomingRinging && !rangBefore(call));
    if (_crmPage case final crm? when crm.callId != focused.callId || focused.wasHungUp || startedRinging) {
      _crmPage = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onPageOpenChanged?.call(false);
      });
    }
    if (!_fullScreen.update(widget.params.conferenceOnScreen)) return;
    // The tiles bring their own control bar; controls the default screen had
    // put away would come back hidden over them. After the frame: the
    // controller's listeners rebuild the screen this build is part of.
    final compact = widget.compact;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The call may have ended in that frame, and the controller with it.
      if (mounted) compact.setCompact(false, reason: 'conference full screen opened by itself');
    });
  }

  void _openParticipant(String callId) => setState(() => _fullScreen.openParticipant(callId));

  void _closeParticipant() => setState(_fullScreen.closeParticipant);

  void _closeRoom() => setState(_fullScreen.close);

  /// Back pops the top page: the CRM page to the page under it, a participant
  /// to the tiles, the tiles to the default screen.
  void _onPopRoute(RouteMatch route, Page<Object?> page) {
    if (route.name == EmbeddedScreenPageRoute.name) {
      _closeCrmPage();
    } else if (route.name == ConferenceParticipantPageRoute.name) {
      _closeParticipant();
    } else if (route.name == ConferenceFullScreenPageRoute.name) {
      _closeRoom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final participant = _fullScreen.participant;
    return CallScreenHandsetScope(
      params: widget.params,
      participant: participant,
      onParticipantOpened: _openParticipant,
      onParticipantClosed: _closeParticipant,
      onRoomClosed: _closeRoom,
      child: _routes(
        routes: [
          const CallHomeScreenPageRoute(),
          if (_fullScreen.isOpen) const ConferenceFullScreenPageRoute(),
          if (participant != null) ConferenceParticipantPageRoute(callId: participant),
          if (_crmPage case final crm?) EmbeddedScreenPageRoute(data: crm.page),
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
