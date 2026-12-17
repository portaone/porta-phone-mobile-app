import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:api/api.dart' as api;
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/call_center/call_center.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import 'fake_call_queues_repository.dart';

void main() {
  late FakeCallQueuesRepository repository;

  setUp(() => repository = FakeCallQueuesRepository());

  tearDown(() => repository.dispose());

  Future<void> pumpScreen(WidgetTester tester, CallQueuesSnapshot snapshot) async {
    repository = FakeCallQueuesRepository(initial: snapshot);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BlocProvider(create: (context) => CallQueuesCubit(repository), child: const CallCenterBody()),
        ),
      ),
    );
    await tester.pump();
  }

  group('what a row says', () {
    testWidgets('the row carries the queue number, the agent count and the waiting callers', (tester) async {
      await pumpScreen(
        tester,
        CallQueuesSnapshot(
          known: true,
          queues: [
            testQueue('0111', name: 'Support', callersWaiting: null, agentsLoggedIn: 2, agentsTotal: 3),
            testQueue('0222', name: 'Sales', callersWaiting: 0),
          ],
        ),
      );

      final support = tester.widget<ListTile>(find.ancestor(of: find.text('Support'), matching: find.byType(ListTile)));
      final sales = tester.widget<ListTile>(find.ancestor(of: find.text('Sales'), matching: find.byType(ListTile)));

      // An unknown number of waiting callers is a dash, a reported zero is a zero.
      expect(_subtitleOf(tester, support), contains('— waiting'));
      expect(_subtitleOf(tester, sales), contains('0 waiting'));
      expect(_subtitleOf(tester, support), contains('0111'));
      expect(_subtitleOf(tester, support), contains('2 of 3 agents'));
      expect(_subtitleOf(tester, support), contains('Online'));
    });

    testWidgets('a row whose write is in flight shows progress instead of a switch', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(
        tester,
        CallQueuesSnapshot(
          known: true,
          queues: [testQueue('0111', name: 'Support')],
          pendingIds: const {'0111'},
        ),
      );

      // The row has to stay findable by the same id - a reader that lost it
      // would have nothing to announce where the switch used to be.
      expect(find.bySemanticsIdentifier(callCenterQueueSwitchId('0111')), findsOneWidget);
      expect(find.text('Support'), findsOneWidget);

      expect(find.byKey(callCenterQueueSwitchKey('0111')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(callCenterQueueSwitchKey('0111')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(callCenterQueueSwitchKey('0111')), matching: find.byType(Switch)),
        findsNothing,
      );
      handle.dispose();
    });
  });

  group('the control for every queue', () {
    testWidgets('is on when every queue is, off when none is, and marked as mixed in between', (tester) async {
      final cases = <(List<bool>, bool, bool, String?)>[
        // (queues logged in, switch value, mixed thumb, caption)
        ([true, true], true, false, null),
        ([false, false], false, false, null),
        ([true, false], false, true, 'Taking calls from 1 of 2 queues'),
      ];
      for (final (loggedIn, value, mixed, caption) in cases) {
        await pumpScreen(
          tester,
          CallQueuesSnapshot(
            known: true,
            queues: [
              testQueue('0111', loggedIn: loggedIn[0]),
              testQueue('0222', loggedIn: loggedIn[1]),
            ],
          ),
        );

        expect(_masterSwitch(tester).value, value, reason: '$loggedIn');
        if (mixed) {
          expect(_masterSwitch(tester).thumbIcon, isNotNull, reason: 'mixed is a third appearance, not a plain off');
        }
        if (caption != null) expect(find.text(caption), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        repository.dispose();
      }
      repository = FakeCallQueuesRepository();
    });

    testWidgets('from a mixed list it logs into every queue', (tester) async {
      await pumpScreen(
        tester,
        CallQueuesSnapshot(known: true, queues: [testQueue('0111'), testQueue('0222', loggedIn: false)]),
      );

      await tester.tap(find.byKey(callCenterMasterSwitchKey));
      await tester.pumpAndSettle();

      expect(repository.writes, ['all:true']);
    });
  });

  group('the control for every queue', () {
    testWidgets('refuses while a single row is being written', (tester) async {
      // It cannot act then - the repository turns it down - so a control that
      // still looked live would swallow the tap without a word.
      await pumpScreen(
        tester,
        CallQueuesSnapshot(known: true, queues: [testQueue('0111'), testQueue('0222')], pendingIds: const {'0111'}),
      );

      expect(find.descendant(of: find.byKey(callCenterMasterSwitchKey), matching: find.byType(Switch)), findsNothing);
      expect(
        find.descendant(of: find.byKey(callCenterMasterSwitchKey), matching: find.byType(CircularProgressIndicator)),
        findsOneWidget,
      );
    });
  });

  group('acting on one queue', () {
    testWidgets('sends the opposite of what the row shows', (tester) async {
      await pumpScreen(tester, CallQueuesSnapshot(known: true, queues: [testQueue('0111', loggedIn: true)]));

      await tester.tap(find.byKey(callCenterQueueSwitchKey('0111')));
      await tester.pumpAndSettle();

      expect(repository.writes, ['0111:false']);
    });

    testWidgets('a failed write is reported by what went wrong and the row is left as it was', (tester) async {
      final url = Uri.https('demo.webtrit.com');
      final cases = <(Object, String)>[
        (
          api.RequestFailure(url: url, requestId: 'r', statusCode: 500),
          'Could not change your status in the queue. Please try again.',
        ),
        (
          api.RequestFailure(url: url, requestId: 'r', statusCode: 503),
          'The server is read-only right now, so queue status cannot be changed.',
        ),
        (
          api.CallQueueNotFoundException(url: url, requestId: 'r', statusCode: 404),
          'That queue is no longer yours. The list has been refreshed.',
        ),
      ];
      for (final (failure, message) in cases) {
        await pumpScreen(tester, CallQueuesSnapshot(known: true, queues: [testQueue('0111', loggedIn: true)]));
        repository.failWith = failure;

        await tester.tap(find.byKey(callCenterQueueSwitchKey('0111')));
        await tester.pumpAndSettle();

        expect(find.text(message), findsOneWidget);
        expect(_queueSwitch(tester, '0111').value, isTrue);
        // Let the snackbar go before the next screen.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        repository.dispose();
      }
      repository = FakeCallQueuesRepository();
    });
  });

  group('when a read fails', () {
    testWidgets('the screen says so instead of spinning forever', (tester) async {
      await pumpScreen(tester, const CallQueuesSnapshot(readFailed: true));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Could not load your queues.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('asking again goes back to the backend', (tester) async {
      await pumpScreen(tester, const CallQueuesSnapshot(readFailed: true));

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(repository.refreshCount, 1);
    });
  });

  group('before anything is known', () {
    testWidgets('waits instead of announcing that there are no queues', (tester) async {
      await pumpScreen(tester, const CallQueuesSnapshot());

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('You are not an agent of any call queue.'), findsNothing);
    });

    testWidgets('an answered empty list says the user is not an agent', (tester) async {
      await pumpScreen(tester, const CallQueuesSnapshot(known: true));

      expect(find.text('You are not an agent of any call queue.'), findsOneWidget);
    });
  });
}

String _subtitleOf(WidgetTester tester, ListTile tile) {
  final texts = find.descendant(of: find.byWidget(tile.subtitle!), matching: find.byType(Text));
  return tester.widgetList<Text>(texts).map((text) => text.data ?? '').join(' ');
}

Switch _masterSwitch(WidgetTester tester) =>
    tester.widget<Switch>(find.descendant(of: find.byKey(callCenterMasterSwitchKey), matching: find.byType(Switch)));

Switch _queueSwitch(WidgetTester tester, String queueId) => tester.widget<Switch>(
  find.descendant(of: find.byKey(callCenterQueueSwitchKey(queueId)), matching: find.byType(Switch)),
);
