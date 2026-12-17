import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

Widget _buildSubject({
  required CallStatus callStatus,
  CallNetworkQuality? networkQuality,
  IceConnectionIssue? iceConnectionIssue,
  bool voiceNoiseReductionFailed = false,
}) {
  return MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: CallToolbarStatus(
        callStatus: callStatus,
        networkQuality: networkQuality,
        iceConnectionIssue: iceConnectionIssue,
        voiceNoiseReductionFailed: voiceNoiseReductionFailed,
      ),
    ),
  );
}

const _quality = CallNetworkQuality(
  severity: CallNetworkQualitySeverity.severe,
  uplink: true,
  media: CallMediaKind.audio,
);

void main() {
  group('CallToolbarStatus', () {
    testWidgets('says so when the noise reduction did not start', (tester) async {
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.ready, voiceNoiseReductionFailed: true));
      final context = tester.element(find.byType(CallToolbarStatus));

      expect(find.text(context.l10n.call_ToolbarStatus_noiseReductionOff), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    });

    testWidgets('the line goes to the stronger trouble', (tester) async {
      // Connection problem > media failure > weak network quality > noise
      // reduction; each case names the line that wins and the one it beats.
      final cases = <String, (Widget, String Function(AppLocalizations), Finder Function(AppLocalizations))>{
        'a connection problem over the noise reduction': (
          _buildSubject(callStatus: CallStatus.connectivityNone, voiceNoiseReductionFailed: true),
          (l10n) => l10n.callStatus_connectivityNone,
          (l10n) => find.text(l10n.call_ToolbarStatus_noiseReductionOff),
        ),
        'a media failure over the noise reduction': (
          _buildSubject(
            callStatus: CallStatus.ready,
            iceConnectionIssue: IceConnectionIssue.iceFail,
            voiceNoiseReductionFailed: true,
          ),
          (l10n) => l10n.iceConnectionIssue_iceFail,
          (l10n) => find.text(l10n.call_ToolbarStatus_noiseReductionOff),
        ),
        'weak network quality over the noise reduction': (
          _buildSubject(callStatus: CallStatus.ready, networkQuality: _quality, voiceNoiseReductionFailed: true),
          (l10n) => l10n.callNetworkQuality_yourAudioWeak,
          (l10n) => find.text(l10n.call_ToolbarStatus_noiseReductionOff),
        ),
        'connectivity trouble over network quality': (
          _buildSubject(callStatus: CallStatus.connectivityNone, networkQuality: _quality),
          (l10n) => l10n.callStatus_connectivityNone,
          (_) => find.byType(CallNetworkQualityMeter),
        ),
        'a media failure over network quality': (
          _buildSubject(
            callStatus: CallStatus.ready,
            networkQuality: _quality,
            iceConnectionIssue: IceConnectionIssue.iceFail,
          ),
          (l10n) => l10n.iceConnectionIssue_iceFail,
          (_) => find.byType(CallNetworkQualityMeter),
        ),
      };
      for (final MapEntry(key: name, value: (subject, wins, loses)) in cases.entries) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(subject);
        final context = tester.element(find.byType(CallToolbarStatus));

        expect(find.text(wins(context.l10n)), findsOneWidget, reason: name);
        expect(loses(context.l10n), findsNothing, reason: name);
      }
    });

    testWidgets('a media failure and weak or recovered media are found by the quality status identifier', (
      tester,
    ) async {
      final cases = <(Widget, String Function(AppLocalizations))>[
        (
          _buildSubject(callStatus: CallStatus.ready, iceConnectionIssue: IceConnectionIssue.iceFail),
          (l10n) => l10n.iceConnectionIssue_iceFail,
        ),
        (
          _buildSubject(callStatus: CallStatus.ready, networkQuality: _quality),
          (l10n) => l10n.callNetworkQuality_yourAudioWeak,
        ),
      ];
      for (final (subject, text) in cases) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(subject);
        final context = tester.element(find.byType(CallToolbarStatus));

        expect(
          find.descendant(
            of: find.bySemanticsIdentifier(callScreenQualityStatusId),
            matching: find.text(text(context.l10n)),
          ),
          findsOneWidget,
        );
      }
    });

    testWidgets('one quality status identifier while a media failure gives way to weak media', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _buildSubject(callStatus: CallStatus.ready, iceConnectionIssue: IceConnectionIssue.iceFail),
      );
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.ready, networkQuality: _quality));
      await tester.pump(const Duration(milliseconds: 100));
      final context = tester.element(find.byType(CallToolbarStatus));

      expect(find.text(context.l10n.iceConnectionIssue_iceFail), findsOneWidget, reason: 'still fading out');
      // What a phone's accessibility tree holds, not what the widgets carry.
      final nodes = find.semantics.byPredicate((node) => node.identifier == callScreenQualityStatusId).evaluate();
      expect(nodes, hasLength(1));
      expect(
        nodes.single.getSemanticsData().label + nodes.single.getSemanticsData().value,
        contains(context.l10n.callNetworkQuality_yourAudioWeak),
      );
      semantics.dispose();
    });

    testWidgets('a connection state and a healthy call carry no quality status identifier; healthy renders nothing', (
      tester,
    ) async {
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.connectivityNone));
      expect(find.bySemanticsIdentifier(callScreenQualityStatusId), findsNothing);

      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.ready));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(callScreenQualityStatusId), findsNothing);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('no internet and unregistered are hard states with their own message only', (tester) async {
      final cases = <CallStatus, String Function(AppLocalizations)>{
        CallStatus.connectivityNone: (l10n) => l10n.callStatus_connectivityNone,
        CallStatus.appUnregistered: (l10n) => l10n.callStatus_appUnregistered,
      };
      for (final MapEntry(key: status, value: message) in cases.entries) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_buildSubject(callStatus: status));
        final context = tester.element(find.byType(CallToolbarStatus));

        expect(find.text(message(context.l10n)), findsOneWidget, reason: '$status');
        expect(find.text(context.l10n.call_ToolbarStatus_reconnecting), findsNothing, reason: '$status');
        expect(find.text(context.l10n.call_ToolbarStatus_connecting), findsNothing, reason: '$status');
      }
    });

    testWidgets('first connection shows Connecting', (tester) async {
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.inProgress));
      final context = tester.element(find.byType(CallToolbarStatus));

      expect(find.text(context.l10n.call_ToolbarStatus_connecting), findsOneWidget);
      expect(find.text(context.l10n.call_ToolbarStatus_reconnecting), findsNothing);
    });

    testWidgets('a drop after being connected shows Reconnecting (debounced)', (tester) async {
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.ready));
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.connectError));
      // Transient statuses are debounced to avoid reconnect-backoff flicker.
      await tester.pump(kSignalingStatusDebounce + const Duration(milliseconds: 50));
      final context = tester.element(find.byType(CallToolbarStatus));

      expect(find.text(context.l10n.call_ToolbarStatus_reconnecting), findsOneWidget);
      expect(find.text(context.l10n.call_ToolbarStatus_connecting), findsNothing);
      // Stop the pulsing dot animation cleanly.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('network quality: bars + arrow + always-visible label, no media glyph', (tester) async {
      await tester.pumpWidget(_buildSubject(callStatus: CallStatus.ready, networkQuality: _quality));
      final context = tester.element(find.byType(CallToolbarStatus));

      expect(find.byType(CallNetworkQualityMeter), findsOneWidget);
      // The toolbar renders the label itself; the meter label is suppressed,
      // so the text appears exactly once even at severe.
      expect(find.text(context.l10n.callNetworkQuality_yourAudioWeak), findsOneWidget);
      // Direction arrow stays, the mic/camera glyph does not (the label
      // already says audio/video).
      expect(find.byIcon(Icons.north), findsOneWidget);
      expect(find.byIcon(Icons.mic), findsNothing);
    });
  });
}
