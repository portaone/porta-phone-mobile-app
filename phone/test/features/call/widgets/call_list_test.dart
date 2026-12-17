import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const _kHandle = CallkeepHandle.number('+380991234567');

ActiveCall _makeCall({
  String callId = 'call-1',
  CallDirection direction = CallDirection.incoming,
  CallProcessingStatus processingStatus = CallProcessingStatus.connected,
  bool held = false,
  bool video = false,
  DateTime? acceptedTime,
  CallkeepHandle handle = _kHandle,
  String? displayName,
}) {
  return ActiveCall(
    callId: callId,
    direction: direction,
    line: 0,
    handle: handle,
    createdTime: DateTime(2024),
    video: video,
    processingStatus: processingStatus,
    held: held,
    acceptedTime: acceptedTime,
    displayName: displayName,
  );
}

Widget _buildSubject({
  required List<ActiveCall> calls,
  required String focusedCallId,
  required ValueChanged<String> onCallTap,
  bool mergeSupported = false,
  VoidCallback? onMergePressed,
}) {
  return MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: CallList(
        calls: calls,
        focusedCallId: focusedCallId,
        onCallTap: onCallTap,
        action: mergeSupported
            ? CallListAction(
                label: 'Merge',
                semanticsLabel: 'Merge the calls into a conference',
                identifier: callMergeButtonId,
                icon: Icons.groups_outlined,
                onPressed: onMergePressed,
              )
            : null,
      ),
    ),
  );
}

void main() {
  final ringing = _makeCall(
    callId: 'ringing',
    processingStatus: CallProcessingStatus.incomingFromOffer,
    displayName: 'Anna Marchenko',
  );
  // Accepted moments ago so the elapsed-time label stays in MM:SS form.
  final onCall = _makeCall(
    callId: 'on-call',
    acceptedTime: DateTime.now().subtract(const Duration(seconds: 65)),
    displayName: 'Boris Klein',
  );
  final held = _makeCall(
    callId: 'held',
    acceptedTime: DateTime.now().subtract(const Duration(seconds: 65)),
    held: true,
    displayName: 'Clara Diaz',
  );

  group('CallList', () {
    testWidgets('falls back to the handle when there is no display name', (tester) async {
      final anonymous = _makeCall(callId: 'anon', processingStatus: CallProcessingStatus.incomingFromOffer);
      await tester.pumpWidget(_buildSubject(calls: [anonymous, onCall], focusedCallId: 'anon', onCallTap: (_) {}));
      expect(find.text(_kHandle.value), findsOneWidget);
    });

    testWidgets('shows the status badge matching each call state', (tester) async {
      await tester.pumpWidget(
        _buildSubject(calls: [ringing, onCall, held], focusedCallId: 'ringing', onCallTap: (_) {}),
      );
      final context = tester.element(find.byType(CallList));

      expect(find.text(context.l10n.callProcessingStatus_ringing), findsOneWidget);
      expect(find.text(context.l10n.call_CallList_statusOnCall), findsOneWidget);
      expect(find.text(context.l10n.call_description_held), findsOneWidget);
    });

    testWidgets('shows the header, and Merge beside it, only when more than one call is present', (tester) async {
      // One call is not a set to choose from and not a set to merge: the
      // header carries the control, so both appear and disappear together.
      await tester.pumpWidget(
        _buildSubject(
          calls: [onCall],
          focusedCallId: 'on-call',
          onCallTap: (_) {},
          mergeSupported: true,
          onMergePressed: () {},
        ),
      );
      final context = tester.element(find.byType(CallList));
      expect(find.text(context.l10n.call_CallList_header(1).toUpperCase()), findsNothing);
      expect(find.text('Merge'), findsNothing);

      await tester.pumpWidget(
        _buildSubject(
          calls: [onCall, held],
          focusedCallId: 'on-call',
          onCallTap: (_) {},
          mergeSupported: true,
          onMergePressed: () {},
        ),
      );
      expect(find.text(context.l10n.call_CallList_header(2).toUpperCase()), findsOneWidget);
      expect(find.text('Merge'), findsOneWidget);
    });

    testWidgets('Merge is disabled while these calls cannot be merged', (tester) async {
      await tester.pumpWidget(
        _buildSubject(calls: [ringing, onCall], focusedCallId: 'ringing', onCallTap: (_) {}, mergeSupported: true),
      );
      // Visible, so the control does not appear and vanish between frames,
      // but not pressable: one of these calls is still ringing.
      expect(find.text('Merge'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byType(TextButton)).onPressed, isNull);
    });

    testWidgets('highlights only the focused row', (tester) async {
      await tester.pumpWidget(_buildSubject(calls: [ringing, onCall], focusedCallId: 'on-call', onCallTap: (_) {}));

      CallRow rowOf(String callId) => tester.widget<CallRow>(find.byKey(ValueKey('CallRow-$callId')));
      expect(rowOf('on-call').focused, isTrue);
      expect(rowOf('ringing').focused, isFalse);
    });

    testWidgets('marks a video line with the camera glyph, and no voice line', (tester) async {
      final video = _makeCall(callId: 'video', acceptedTime: DateTime.now(), video: true, displayName: 'Video Vlad');
      await tester.pumpWidget(_buildSubject(calls: [video, onCall], focusedCallId: 'video', onCallTap: (_) {}));
      expect(find.byKey(const ValueKey('CallRowVideoBadge')), findsOneWidget);

      await tester.pumpWidget(_buildSubject(calls: [ringing, onCall], focusedCallId: 'ringing', onCallTap: (_) {}));
      expect(find.byKey(const ValueKey('CallRowVideoBadge')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows a ticking duration for an answered call and the direction while ringing', (tester) async {
      // The answered call shows an elapsed-time label (MM:SS); the ringing
      // incoming call shows the direction instead.
      await tester.pumpWidget(_buildSubject(calls: [ringing, onCall], focusedCallId: 'ringing', onCallTap: (_) {}));
      final context = tester.element(find.byType(CallList));

      expect(find.text(context.l10n.call_CallList_incoming), findsOneWidget);
      expect(find.textContaining(RegExp(r'^\d{2}:\d{2}')), findsOneWidget);

      // Let the periodic ticker fire once, then dispose cleanly.
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining(RegExp(r'^\d{2}:\d{2}')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
