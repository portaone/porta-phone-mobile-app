import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  /// Pumps one localized app and hands back a context of it, so every case reads
  /// its strings from the same tree.
  Future<(BuildContext, AppLocalizations)> localized(WidgetTester tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    return (captured, AppLocalizations.of(captured)!);
  }

  testWidgets('the caption names the reason a session is not ready', (tester) async {
    final (context, l10n) = await localized(tester);
    const unregistered = SessionStatus(signalingStatus: CallStatus.appUnregistered);

    for (final (status, registered, updating, expected, why) in [
      (unregistered, false, false, l10n.sessionStatus_subtitle_registrationOff, 'turned off by the user'),
      (unregistered, true, false, l10n.sessionStatus_subtitle_diagnostic, 'unregistered unasked: diagnostics'),
      (unregistered, true, true, l10n.sessionStatus_subtitle_inProgress, 're-registering reads as progress'),
      (
        const SessionStatus(signalingStatus: CallStatus.connectivityNone),
        true,
        false,
        l10n.sessionStatus_subtitle_connectivityNone,
        'a missing network names the network, not the account',
      ),
      (
        const SessionStatus(signalingStatus: CallStatus.ready, pushTokenError: 'boom'),
        true,
        false,
        l10n.sessionStatus_subtitle_diagnostic,
        'a push token problem outranks the signaling status',
      ),
    ]) {
      expect(
        status.subtitleL10n(context, registered: registered, updating: updating),
        expected,
        reason: why,
      );
    }
  });

  testWidgets('a phone system that refuses to serve the account is named as the service being down', (tester) async {
    final (context, l10n) = await localized(tester);

    // The refusal is remembered on the state, so it must not leak into a state
    // that describes something else entirely.
    for (final (signalingStatus, rejection, title, appBar, caption, why) in [
      (
        CallStatus.connectIssue,
        RegistrationRejection.platformUnavailable,
        l10n.callStatus_serviceUnavailable,
        l10n.sessionStatus_AppBar_serviceUnavailable,
        l10n.sessionStatus_subtitle_serviceUnavailable,
        'the service down, the own connection not at fault',
      ),
      (
        CallStatus.connectIssue,
        RegistrationRejection.unspecified,
        l10n.callStatus_connectIssue,
        l10n.sessionStatus_AppBar_waitingForConnection,
        l10n.sessionStatus_subtitle_diagnostic,
        'an unrecognised refusal keeps the generic wording',
      ),
      (
        CallStatus.connectivityNone,
        RegistrationRejection.platformUnavailable,
        l10n.callStatus_connectivityNone,
        l10n.sessionStatus_AppBar_waitingForNetwork,
        null,
        'a lost network still names the network',
      ),
      (
        CallStatus.connectError,
        RegistrationRejection.platformUnavailable,
        l10n.callStatus_connectError,
        l10n.sessionStatus_AppBar_waitingForConnection,
        null,
        'a transport failure still reads as a connection error',
      ),
    ]) {
      final status = SessionStatus(signalingStatus: signalingStatus, registrationRejection: rejection);

      expect(status.l10n(context), title, reason: why);
      expect(status.appBarl10n(context), appBar, reason: why);
      if (caption != null) expect(status.subtitleL10n(context, registered: true), caption, reason: why);
    }
  });

  test('the semantics identifier of the session state', () {
    for (final (status, id, why) in [
      (const SessionStatus(signalingStatus: CallStatus.ready), mainAppBarConnectionStatusConnectedId, 'ready'),
      (
        const SessionStatus(
          signalingStatus: CallStatus.connectIssue,
          registrationRejection: RegistrationRejection.platformUnavailable,
        ),
        mainAppBarConnectionStatusServiceUnavailableId,
        'a phone service that cannot serve the account has an identifier of its own',
      ),
      (
        const SessionStatus(signalingStatus: CallStatus.connectIssue),
        mainAppBarConnectionStatusConnectingId,
        'any other state on the way to a connection is connecting',
      ),
      (
        const SessionStatus(
          signalingStatus: CallStatus.connectivityNone,
          registrationRejection: RegistrationRejection.platformUnavailable,
        ),
        mainAppBarConnectionStatusConnectingId,
        'no network, with a refusal remembered, is connecting',
      ),
    ]) {
      expect(status.connectionStatusId, id, reason: why);
    }
  });

  test('only a missing network or a session still connecting rule out a server request', () {
    expect(const SessionStatus(signalingStatus: CallStatus.ready).mayReachServer, isTrue);
    expect(const SessionStatus(signalingStatus: CallStatus.appUnregistered).mayReachServer, isTrue);
    // Signaling-channel problems do not: the settings travel over HTTP
    // independently of the signaling socket.
    expect(const SessionStatus(signalingStatus: CallStatus.connectError).mayReachServer, isTrue);
    expect(const SessionStatus(signalingStatus: CallStatus.connectIssue).mayReachServer, isTrue);
    expect(const SessionStatus(signalingStatus: CallStatus.connectivityNone).mayReachServer, isFalse);
    expect(const SessionStatus(signalingStatus: CallStatus.inProgress).mayReachServer, isFalse);
  });
}
