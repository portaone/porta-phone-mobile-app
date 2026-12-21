import 'package:equatable/equatable.dart';

/// The texts of the Android call notifications, in the language the app shows.
///
/// Android picks the plugin's own string resources by the phone's system language, not by the
/// language chosen inside the app, and has no translations for them. The app passes these texts
/// from its own translations instead, so the notifications speak the app's language. The plugin
/// keeps the last texts it was given and uses them also for a call that a push brings while the
/// app is not running; until the first texts arrive it shows its English resources.
///
/// The names of the notification channels in the system settings are not part of this set: they
/// stay the plugin's own.
class CallkeepNotificationTexts extends Equatable {
  const CallkeepNotificationTexts({
    required this.incomingCallTitle,
    required this.incomingCallDescription,
    required this.incomingVideoCallTitle,
    required this.incomingVideoCallDescription,
    required this.answerButton,
    required this.declineButton,
    required this.hangUpButton,
    required this.unknownCaller,
    required this.outgoingCallTitle,
    required this.activeCallTitle,
    required this.activeCallsTitle,
    required this.queuedCallTitle,
    required this.queuedCallDescription,
    required this.declineRingingButton,
    required this.screenShareTitle,
    required this.screenShareDescription,
    required this.screenShareStopButton,
  });

  /// The marker a description carries where the caller's name goes, for example
  /// `'Incoming call from {callerName}'`.
  static const callerNamePlaceholder = '{callerName}';

  /// Title of a ringing audio call.
  final String incomingCallTitle;

  /// Body of a ringing audio call, with [callerNamePlaceholder].
  final String incomingCallDescription;

  /// Title of a ringing video call.
  final String incomingVideoCallTitle;

  /// Body of a ringing video call, with [callerNamePlaceholder].
  final String incomingVideoCallDescription;

  /// Button that answers a ringing or a waiting call.
  final String answerButton;

  /// Button that declines a ringing call.
  final String declineButton;

  /// Button that ends a call in progress.
  final String hangUpButton;

  /// Shown in place of a caller without a name.
  final String unknownCaller;

  /// Title of an outgoing call the other side has not answered yet.
  final String outgoingCallTitle;

  /// Title of one call in progress.
  final String activeCallTitle;

  /// Title of several calls in progress.
  final String activeCallsTitle;

  /// Title of a call waiting while another incoming call rings.
  final String queuedCallTitle;

  /// Body of a waiting call, with [callerNamePlaceholder].
  final String queuedCallDescription;

  /// Button of a waiting call that declines the call ringing now, so the waiting one rings.
  final String declineRingingButton;

  /// Title shown while the screen is shared in a call.
  final String screenShareTitle;

  /// Body shown while the screen is shared in a call.
  final String screenShareDescription;

  /// Button that stops sharing the screen.
  final String screenShareStopButton;

  @override
  List<Object?> get props => [
    incomingCallTitle,
    incomingCallDescription,
    incomingVideoCallTitle,
    incomingVideoCallDescription,
    answerButton,
    declineButton,
    hangUpButton,
    unknownCaller,
    outgoingCallTitle,
    activeCallTitle,
    activeCallsTitle,
    queuedCallTitle,
    queuedCallDescription,
    declineRingingButton,
    screenShareTitle,
    screenShareDescription,
    screenShareStopButton,
  ];
}
