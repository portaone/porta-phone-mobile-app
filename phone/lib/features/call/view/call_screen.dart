import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../call.dart';
import 'call_active_scaffold.dart';
import 'call_init_scaffold.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.contactResolver,
    this.localePlaceholderBuilder,
    this.remotePlaceholderBuilder,
    this.callConfig = const CallCapabilitiesConfig(),
    this.crmButton,
  });

  final CallCapabilitiesConfig callConfig;

  /// The CRM button the deployment configured; null where it has none.
  final CrmButtonConfig? crmButton;

  /// Resolves the remote party to a contact for its name and avatar.
  final ContactResolver contactResolver;

  final WidgetBuilder? localePlaceholderBuilder;
  final WidgetBuilder? remotePlaceholderBuilder;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with AutoRouteAwareStateMixin {
  @override
  void didPush() {
    // A message left from an earlier call waits to be answered and would sit over this
    // call's accept and decline buttons; it belongs to the call that is over.
    context.hideCurrentSnackBar();
    context.read<CallBloc>().add(const CallScreenEvent.didPush());
  }

  @override
  void didPop() {
    context.read<CallBloc>().add(const CallScreenEvent.didPop());
  }

  @override
  Widget build(BuildContext context) {
    final callBloc = context.read<CallBloc>();

    final style = Theme.of(context).extension<CallScreenStyles>()?.primary?.systemUiOverlayStyle;

    final scaffold = BlocConsumer<CallBloc, CallState>(
      bloc: callBloc,
      listener: (context, state) {
        if (!context.mounted) return;
        if (state.isActive) {
          final activeCall = state.activeCalls.current;
          final activeCallFailure = activeCall.failure;
          if (activeCallFailure != null) {
            context.read<CallBloc>().add(CallControlEvent.failureApproved(activeCall.callId));
            AcknowledgeDialog.show(
              context,
              title: context.l10n.call_FailureAcknowledgeDialog_title,
              content: activeCallFailure.toString(),
            );
          }
        }
      },
      builder: (context, state) {
        if (state.isActive) {
          return ScreenReaderBuilder(
            builder: (context, screenReaderOn) => CallActiveScaffold(
              callStatus: state.status,
              activeCalls: state.activeCalls,
              // isActive guarantees at least one call, so focusedCall is non-null.
              focusedCall: state.focusedCall!,
              audioDevice: state.shownAudioDevice,
              availableAudioDevices: state.availableAudioDevices,
              callConfig: widget.callConfig,
              canMerge: state.canMerge(isConferenceEnabled: widget.callConfig.isConferenceEnabled),
              conferenceParked: state.conferenceMustPark,
              canAdd: state.canAdd(isConferenceEnabled: widget.callConfig.isConferenceEnabled),
              linkedCall: state.linkedCall,
              handOver: state.handOverFor(state.focusedCall!.callId),
              canStartAttendedTransfer: state.canLinkCallTo(
                state.focusedCall!.callId,
                purpose: LinkedCallPurpose.attendedTransfer,
                isConferenceEnabled: widget.callConfig.isConferenceEnabled,
              ),
              addParticipantAvailability: state.addParticipantAvailability(
                isConferenceEnabled: widget.callConfig.isConferenceEnabled,
                anchorCallId: state.focusedCall?.callId,
              ),
              conference: state.conference,
              invitedVideo: state.invitedVideo,
              canShareScreen: state.canShareScreen(state.focusedCall!.callId),
              screenShare: state.screenShareOf(state.focusedCall!.callId),
              roomScreenShare: state.roomScreenShare,
              screenShareHoldsCamera: state.screenShare?.target == CallScreenShareTarget(state.focusedCall!.callId),
              inConferenceWithoutVideo: state.conferenceWithoutVideo.contains(state.focusedCall!.callId),
              screenShareSupported: state.screenShareSupported,
              voiceNoiseReductionFailed: state.voiceNoiseReductionFailed,
              localePlaceholderBuilder: widget.localePlaceholderBuilder,
              remotePlaceholderBuilder: widget.remotePlaceholderBuilder,
              // The controls have to stay while a screen reader is in use:
              // hidden ones are gone from the accessibility tree, and five
              // seconds is far less than it takes to step through them one
              // swipe at a time.
              keepControlsVisible: screenReaderOn,
              contactResolver: widget.contactResolver,
              crmButton: widget.crmButton,
            ),
          );
        } else {
          return const CallInitScaffold();
        }
      },
    );

    // Not SystemUiOverlayStyle.light: that constant hardcodes an opaque black
    // navigation bar, which the app no longer uses. The call screen is always dark,
    // hence the fixed brightness.
    final overlayStyle = style ?? systemOverlayStyleOf(Brightness.dark);

    return AnnotatedRegion<SystemUiOverlayStyle>(value: overlayStyle, child: scaffold);
  }
}
