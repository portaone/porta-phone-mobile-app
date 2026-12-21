import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:logging/logging.dart';
import 'package:signaling_service/signaling_service.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/l10n/l10n.dart';

final _logger = Logger('CallNotificationTextsDelegate');

/// Gives the Android call notifications the texts of the language the app shows.
///
/// The notifications of a ringing, ongoing, waiting or screen-sharing call are built by the
/// callkeep plugin in native code, and the one of the persistent incoming-call connection by the
/// signaling service; there Android would pick texts by the phone's system language rather than
/// the one chosen in the app. So the texts come from the app's translations.
///
/// A localizations delegate rather than a widget: [Localizations] calls [load] with the locale it
/// resolved - the one chosen in the app, or the phone's for "System" - when the app starts and
/// again whenever that locale changes, which is exactly when the plugins need new texts. Sending
/// them is a side effect of loading; nothing in the tree reads the value it returns. Both plugins
/// keep the texts, so a call a push brings, or a connection restarted while the app is not
/// running, shows the last language too. The names of the notification channels stay the
/// plugins' own. Off Android these notifications are not the app's and nothing is sent.
class CallNotificationTextsDelegate extends LocalizationsDelegate<CallkeepNotificationTexts> {
  const CallNotificationTextsDelegate();

  /// The texts sent last, so a reload of the same locale (a second [Localizations]) sends nothing.
  static CallkeepNotificationTexts? _sent;

  @override
  bool isSupported(Locale locale) => AppLocalizations.delegate.isSupported(locale);

  @override
  Future<CallkeepNotificationTexts> load(Locale locale) {
    final l10n = lookupAppLocalizations(locale);
    final texts = callNotificationTexts(l10n);
    if (texts != _sent) {
      _sent = texts;
      _send(texts, l10n);
    }
    return SynchronousFuture(texts);
  }

  @override
  bool shouldReload(CallNotificationTextsDelegate old) => false;

  static void _send(CallkeepNotificationTexts texts, AppLocalizations l10n) {
    AndroidCallkeepUtils.notifications.setTexts(texts).catchError((Object e, StackTrace st) {
      _logger.warning('Failed to pass the call notification texts', e, st);
    });
    // Only Android runs the persistent connection service; elsewhere the platform of the
    // signaling service may not even be registered.
    if (kIsWeb || !Platform.isAndroid) return;
    WebtritSignalingService.setNotificationTexts(
      title: l10n.notifications_signaling_title,
      description: l10n.notifications_signaling_description,
    ).catchError((Object e, StackTrace st) {
      _logger.warning('Failed to pass the signaling notification texts', e, st);
    });
  }
}

/// The call notification texts in the language of [l10n].
CallkeepNotificationTexts callNotificationTexts(AppLocalizations l10n) {
  const callerName = CallkeepNotificationTexts.callerNamePlaceholder;
  return CallkeepNotificationTexts(
    incomingCallTitle: l10n.call_description_incoming,
    incomingCallDescription: l10n.notifications_call_incomingDescription(callerName),
    incomingVideoCallTitle: l10n.notifications_call_incomingVideoTitle,
    incomingVideoCallDescription: l10n.notifications_call_incomingVideoDescription(callerName),
    answerButton: l10n.notifications_call_answerButton,
    declineButton: l10n.notifications_call_declineButton,
    hangUpButton: l10n.notifications_call_hangUpButton,
    unknownCaller: l10n.notifications_call_unknownCaller,
    outgoingCallTitle: l10n.notifications_call_outgoingTitle,
    activeCallTitle: l10n.notifications_call_activeTitle,
    activeCallsTitle: l10n.notifications_call_activeSeveralTitle,
    queuedCallTitle: l10n.notifications_call_queuedTitle,
    queuedCallDescription: l10n.notifications_call_queuedDescription(callerName),
    declineRingingButton: l10n.notifications_call_declineRingingButton,
    screenShareTitle: l10n.notifications_call_screenShareTitle,
    screenShareDescription: l10n.notifications_call_screenShareDescription,
    screenShareStopButton: l10n.call_screenShare_actionLabel_stop,
  );
}
