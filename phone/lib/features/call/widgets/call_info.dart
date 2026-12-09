import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:clock/clock.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../extensions/extensions.dart';
import '../models/models.dart';
import '../view/call_screen_style.dart';

/// The focused call's central info block: name/number, the call description or
/// live duration, and the fine-grained processing status. Connection status,
/// network quality and ICE failures live on the toolbar status line
/// ([CallToolbarStatus]), not here.
class CallInfo extends StatefulWidget {
  const CallInfo({
    super.key,
    required this.transferring,
    required this.requestToAttendedTransfer,
    required this.inviteToAttendedTransfer,
    required this.isIncoming,
    required this.held,
    this.peerReportedConferenceMute,
    this.peerReportedConferenceHostAway,
    required this.number,
    this.displayName,
    this.acceptedTime,
    this.processingStatus,
    required this.style,
    this.textAlign = TextAlign.center,
  });

  final bool transferring;
  final bool requestToAttendedTransfer;
  final bool inviteToAttendedTransfer;
  final bool isIncoming;
  final bool held;

  /// What the other party says about a room-wide mute of this call, if they
  /// have said anything. A claim of theirs, shown as one.
  final bool? peerReportedConferenceMute;

  /// Whether the other party says they have stepped aside from the room they
  /// host; see [ActiveCall.peerReportedConferenceHostAway].
  final bool? peerReportedConferenceHostAway;
  final String number;
  final String? displayName;
  final DateTime? acceptedTime;
  final CallProcessingStatus? processingStatus;
  final CallInfoStyle? style;

  /// How the lines align. The portrait screen centers the block; the
  /// landscape info zone ranges it against the avatar on its left.
  final TextAlign textAlign;

  @override
  State<CallInfo> createState() => _CallInfoState();
}

class _CallInfoState extends State<CallInfo> {
  Timer? durationTimer;
  Duration? duration;

  @override
  void initState() {
    super.initState();
    final acceptedTime = widget.acceptedTime;
    if (acceptedTime != null) {
      _durationTimerInit(acceptedTime);
    }
  }

  @override
  void didUpdateWidget(CallInfo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.acceptedTime != oldWidget.acceptedTime) {
      _durationTimerCancel();
      final acceptedTime = widget.acceptedTime;
      if (acceptedTime != null) {
        _durationTimerInit(acceptedTime);
      }
    }
  }

  @override
  void dispose() {
    _durationTimerCancel();
    super.dispose();
  }

  void _durationTimerInit(DateTime acceptedTime) {
    durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _durationTic(acceptedTime);
    });
    _durationTic(acceptedTime);
  }

  void _durationTimerCancel() {
    durationTimer?.cancel();
    durationTimer = null;
    duration = null;
  }

  void _durationTic(DateTime acceptedTime) {
    setState(() {
      duration = clock.now().difference(acceptedTime);
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final textTheme = themeData.textTheme;

    final fallbackColor = themeData.colorScheme.surface;
    final fallbackFontFeatures = [const FontFeature.tabularFigures()];
    final style = widget.style;

    final userInfoTextStyle = _resolveStyle(style?.userInfo, textTheme.displaySmall, null, fallbackColor);
    final numberTextStyle = _resolveStyle(style?.number, textTheme.bodyLarge, null, fallbackColor);
    final statusTextStyle = _resolveStyle(style?.callStatus, textTheme.bodyMedium, fallbackFontFeatures, fallbackColor);
    final processingStatusTextStyle = _resolveStyle(style?.processingStatus, textTheme.labelLarge, null, fallbackColor);

    final statusMessage = _buildStatusMessage(context);
    final processingStatus = widget.processingStatus?.l10n(context).nullify;

    // The centered path keeps what the block always rendered: the name,
    // number and processing lines explicitly centered, the status line at
    // its default. A start-ranged layout ranges every line to the start.
    final centered = widget.textAlign == TextAlign.center;
    final textAlign = widget.textAlign;
    final statusTextAlign = centered ? null : widget.textAlign;

    final showsUsername =
        widget.displayName != null &&
        widget.displayName != widget.number &&
        (widget.number.contains(widget.displayName ?? '') == false);

    return Column(
      spacing: 8,
      // Its own height only: inside a bounded box (the landscape info zone)
      // a max-sized column would fill it and pin the lines to the top instead
      // of letting the zone center them beside the avatar.
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (showsUsername)
          Text(
            widget.displayName!,
            style: userInfoTextStyle,
            textAlign: textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        // Smaller under a name, in the name's place when there is none.
        SemanticId(
          identifier: callPeerNumberId,
          child: Text(
            widget.number,
            style: showsUsername ? numberTextStyle : userInfoTextStyle,
            textAlign: textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(statusMessage, style: statusTextStyle, textAlign: statusTextAlign),
        if (processingStatus != null) Text(processingStatus, style: processingStatusTextStyle, textAlign: textAlign),
      ],
    );
  }

  String _buildStatusMessage(BuildContext context) => callDescription(
    context,
    duration: duration,
    transferring: widget.transferring,
    requestToAttendedTransfer: widget.requestToAttendedTransfer,
    inviteToAttendedTransfer: widget.inviteToAttendedTransfer,
    isIncoming: widget.isIncoming,
    held: widget.held,
    peerReportedConferenceMute: widget.peerReportedConferenceMute ?? false,
    peerReportedConferenceHostAway: widget.peerReportedConferenceHostAway ?? false,
  );

  TextStyle? _resolveStyle(
    TextStyle? customStyle,
    TextStyle? fallback,
    List<FontFeature>? fallbackFontFeatures,
    Color fallbackColor,
  ) {
    return customStyle ?? fallback?.copyWith(color: fallbackColor, fontFeatures: fallbackFontFeatures);
  }
}

/// The line under a call's name: what the call is before it is answered,
/// and after it the first that holds of a transfer under way, a hold, what
/// the other side reports, and otherwise the [duration] it has lasted.
///
/// One owner for the phone's info block and the watch's call face, so the
/// two never say different things about the same call.
String callDescription(
  BuildContext context, {
  required Duration? duration,
  required bool transferring,
  required bool requestToAttendedTransfer,
  required bool inviteToAttendedTransfer,
  required bool isIncoming,
  required bool held,
  required bool peerReportedConferenceMute,
  required bool peerReportedConferenceHostAway,
}) {
  if (duration == null) {
    if (inviteToAttendedTransfer) return context.l10n.call_description_inviteToAttendedTransfer;
    if (requestToAttendedTransfer) return context.l10n.call_description_requestToAttendedTransfer;
    return isIncoming ? context.l10n.call_description_incoming : context.l10n.call_description_outgoing;
  }
  if (transferring) return context.l10n.call_description_transferProcessing;
  if (held) return context.l10n.call_description_held;
  // Above the duration, because a person who cannot be heard needs to know
  // that before they need to know how long they have been talking.
  if (peerReportedConferenceMute) return context.l10n.call_description_peerReportsMuted;
  // Below the mute, which is the stronger thing to know: a mute keeps them
  // from being heard by everyone and outlasts the host's return.
  if (peerReportedConferenceHostAway) return context.l10n.call_description_peerReportsHostAway;
  return duration.format();
}
