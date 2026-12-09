import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../../helpers/semantics.dart';
import 'call_active_scaffold_harness.dart';

/// The CRM button in the call screen's toolbar: offered for a call with a number long enough to
/// be a customer's and not while an incoming call rings, named by the brand or by the app, and
/// opening the CRM page for the call over the call screen. Reached through semantics, as the QA
/// stand reaches it.
void main() {
  late MockCallBloc callBloc;
  late StreamController<CallState> callStates;

  setUp(() {
    callBloc = newCallBloc();
    callStates = StreamController<CallState>.broadcast();
    whenListen(callBloc, callStates.stream, initialState: const CallState());
    pinPortraitSurface();
  });

  tearDown(() => callStates.close());

  const template = 'https://crm.example.com/contact?phone={number}&direction={direction}';

  CrmButtonConfig crm({String? titleL10n}) => CrmButtonConfig(
    page: EmbeddedData(
      id: 'crm',
      uri: Uri.parse(template),
      reconnectStrategy: ReconnectStrategy.softReload,
      payload: const [EmbeddedPayloadData.coreToken],
    ),
    uriTemplate: template,
    titleL10n: titleL10n,
  );

  ActiveCall callTo(
    String number, {
    String callId = 'call-1',
    CallDirection direction = CallDirection.incoming,
    bool answered = true,
  }) {
    return ActiveCall(
      callId: callId,
      direction: direction,
      line: 0,
      handle: CallkeepHandle.number(number),
      createdTime: DateTime(2024),
      video: false,
      processingStatus: answered ? CallProcessingStatus.connected : CallProcessingStatus.incomingFromOffer,
      acceptedTime: answered ? DateTime(2024) : null,
    );
  }

  Future<void> pumpOn(WidgetTester tester, ActiveCall call, {CrmButtonConfig? crmButton}) {
    return pumpCallScaffold(
      tester,
      buildCallScaffold(callBloc, activeCalls: [call], focusedCall: call, crmButton: crmButton),
    );
  }

  late final crmButton = find.bySemanticsIdentifier(callActionsCrmId);
  final crmPage = find.byKey(const ValueKey('embeddedPageStub'));

  testWidgets('an answered call to a customer number has the button; it opens the page for the call', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('+380 99 123 4567'), crmButton: crm());

    expectTapTargetSemantics(
      tester,
      crmButton,
      label: 'Open CRM',
      identifier: callActionsCrmId,
      pressArea: find.byKey(callActionsCrmKey),
    );
    expect(tester, meetsGuideline(labeledTapTargetGuideline));

    await tapViaSemantics(tester, crmButton);
    await tester.pumpAndSettle();

    expect(crmPage, findsOneWidget);
    expect(
      tester.widget<Text>(crmPage).data,
      'https://crm.example.com/contact?phone=%2B380%2099%20123%204567&direction=inbound',
    );

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('an outgoing call opens the page as outbound, while it still rings', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('5550100', direction: CallDirection.outgoing, answered: false), crmButton: crm());

    await tapViaSemantics(tester, crmButton);
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(crmPage).data, 'https://crm.example.com/contact?phone=5550100&direction=outbound');

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('back from the page returns to the call screen', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('5550100'), crmButton: crm());

    await tapViaSemantics(tester, crmButton);
    await tester.pumpAndSettle();
    expect(crmPage, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(crmPage, findsNothing);
    expect(crmButton, findsOneWidget, reason: 'the call screen is back, the call on it');

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('a call starting to ring closes the page, so it can be answered', (tester) async {
    final semantics = tester.ensureSemantics();
    final answered = callTo('5550100');
    await pumpOn(tester, answered, crmButton: crm());

    await tapViaSemantics(tester, crmButton);
    await tester.pumpAndSettle();
    expect(crmPage, findsOneWidget);

    // The focus stays on the answered call, as on a call the person picked.
    await tester.pumpWidget(
      buildCallScaffold(
        callBloc,
        activeCalls: [
          answered,
          callTo('5550199', callId: 'call-2', answered: false),
        ],
        focusedCall: answered,
        crmButton: crm(),
      ),
    );
    await tester.pumpAndSettle();

    expect(crmPage, findsNothing);

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('the page goes when its call ends and the screen stays for another', (tester) async {
    final semantics = tester.ensureSemantics();
    final first = callTo('5550100');
    final second = callTo('5550199', callId: 'call-2');
    await pumpCallScaffold(
      tester,
      buildCallScaffold(callBloc, activeCalls: [first, second], focusedCall: first, crmButton: crm()),
    );

    await tapViaSemantics(tester, crmButton);
    await tester.pumpAndSettle();
    expect(crmPage, findsOneWidget);

    await pumpCallScaffold(
      tester,
      buildCallScaffold(callBloc, activeCalls: [second], focusedCall: second, crmButton: crm()),
    );
    await tester.pumpAndSettle();

    expect(crmPage, findsNothing);
    expect(crmButton, findsOneWidget, reason: 'the call screen is on the call that goes on');

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('the brand\'s title names the button', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('5550100'), crmButton: crm(titleL10n: 'Customer card'));

    expectTapTargetSemantics(tester, crmButton, label: 'Customer card', identifier: callActionsCrmId);

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('a call between extensions has no button', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('1001'), crmButton: crm());

    expect(crmButton, findsNothing);

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('an incoming call has no button while it rings', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('5550100', answered: false), crmButton: crm());

    expect(crmButton, findsNothing);

    await teardownCallScaffold(tester);
    semantics.dispose();
  });

  testWidgets('a brand without the button configured has none', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpOn(tester, callTo('5550100'));

    expect(crmButton, findsNothing);
    expect(tester, meetsGuideline(labeledTapTargetGuideline));

    await teardownCallScaffold(tester);
    semantics.dispose();
  });
}
