import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/call/call_tile.dart';

import '../../helpers/helpers.dart';

void main() {
  Widget buildTestable(Widget child) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );
  }

  CallTile buildTile({
    VoidCallback? onTap,
    bool expanded = false,
    bool gesturesEnabled = true,
    VoidCallback? onDialPressed,
    IconData? dialIcon,
    bool dialIsVideo = false,
    VoidCallback? onAudioCallPressed,
    VoidCallback? onVideoCallPressed,
    VoidCallback? onChatPressed,
    VoidCallback? onCallLogPressed,
    VoidCallback? onViewContactPressed,
    String? identifier,
  }) {
    return CallTile(
      identifier: identifier,
      leading: const CircleAvatar(),
      name: 'John Doe',
      subName: '1001',
      timeLabel: '12:00',
      callNumbers: const [],
      copyNumber: '1001',
      onTap: onTap,
      expanded: expanded,
      gesturesEnabled: gesturesEnabled,
      onDialPressed: onDialPressed,
      dialIcon: dialIcon,
      dialIsVideo: dialIsVideo,
      onAudioCallPressed: onAudioCallPressed,
      onVideoCallPressed: onVideoCallPressed,
      onChatPressed: onChatPressed,
      onCallLogPressed: onCallLogPressed,
      onViewContactPressed: onViewContactPressed,
    );
  }

  group('CallTile identifier', () {
    testWidgets('the id is on the node that carries the row\'s words and press', (tester) async {
      final handle = tester.ensureSemantics();
      var tapped = 0;
      await tester.pumpWidget(
        buildTestable(buildTile(identifier: 'recentsCdrItem', onTap: () => tapped++, onDialPressed: () {})),
      );
      await tester.pumpAndSettle();

      final row = find.bySemanticsIdentifier('recentsCdrItem');
      expect(row, findsOneWidget);
      expect(tester.getSemantics(row).getSemanticsData().label, contains('John Doe'));
      await tapViaSemantics(tester, row);
      expect(tapped, 1);
      // The dial button keeps a node of its own.
      expect(find.bySemanticsIdentifier(callTileDialId), findsOneWidget);

      handle.dispose();
    });
  });

  group('CallTile expansion', () {
    testWidgets('collapsed tile does not show the actions bar', (tester) async {
      await tester.pumpWidget(
        buildTestable(
          buildTile(
            onVideoCallPressed: () {},
            onChatPressed: () {},
            onCallLogPressed: () {},
            onViewContactPressed: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Video call'), findsNothing);
      expect(find.text('Message'), findsNothing);
      expect(find.text('History'), findsNothing);
      expect(find.text('Contact'), findsNothing);
      expect(find.text('More'), findsNothing);
    });

    testWidgets('expanded tile shows actions for non-null callbacks only', (tester) async {
      await tester.pumpWidget(
        buildTestable(
          buildTile(
            expanded: true,
            onVideoCallPressed: () {},
            onChatPressed: () {},
            onCallLogPressed: () {},
            onViewContactPressed: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Video call'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Contact'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      await tester.pumpWidget(buildTestable(buildTile(expanded: true, onCallLogPressed: () {})));
      await tester.pumpAndSettle();

      expect(find.text('Video call'), findsNothing, reason: 'a null callback hides its action');
      expect(find.text('Message'), findsNothing);
      expect(find.text('Contact'), findsNothing);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
    });

    testWidgets('row tap calls onTap and not onDialPressed', (tester) async {
      var tapped = false;
      var dialed = false;
      await tester.pumpWidget(buildTestable(buildTile(onTap: () => tapped = true, onDialPressed: () => dialed = true)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('John Doe'));
      expect(tapped, isTrue);
      expect(dialed, isFalse);
    });

    testWidgets('without onDialPressed falls back to the menu button', (tester) async {
      await tester.pumpWidget(buildTestable(buildTile()));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.call), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
    });

    testWidgets('expanded action buttons fire their callbacks', (tester) async {
      var audio = false;
      var video = false;
      var history = false;
      await tester.pumpWidget(
        buildTestable(
          buildTile(
            expanded: true,
            onAudioCallPressed: () => audio = true,
            onVideoCallPressed: () => video = true,
            onCallLogPressed: () => history = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Audio call'));
      await tester.tap(find.text('Video call'));
      await tester.tap(find.text('History'));
      expect(audio, isTrue);
      expect(video, isTrue);
      expect(history, isTrue);
    });

    testWidgets('expanded hides the inline action of the kind the dial button is', (tester) async {
      final cases = <(IconData?, bool, IconData, String, String)>[
        (null, false, Icons.call, 'Audio call', 'Video call'),
        (Icons.videocam, true, Icons.videocam, 'Video call', 'Audio call'),
      ];
      for (final (dialIcon, dialIsVideo, shownIcon, hidden, kept) in cases) {
        await tester.pumpWidget(
          buildTestable(
            buildTile(
              expanded: true,
              onDialPressed: () {},
              dialIcon: dialIcon,
              dialIsVideo: dialIsVideo,
              onAudioCallPressed: () {},
              onVideoCallPressed: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // The static dial button stays and keeps its action; the inline one
        // is dropped so it is not duplicated.
        expect(find.byIcon(shownIcon), findsOneWidget);
        expect(find.text(hidden), findsNothing, reason: 'dialIsVideo: $dialIsVideo');
        expect(find.text(kept), findsOneWidget, reason: 'dialIsVideo: $dialIsVideo');
      }
    });

    testWidgets('disabled gestures hide dial button and actions bar', (tester) async {
      await tester.pumpWidget(
        buildTestable(buildTile(expanded: true, gesturesEnabled: false, onDialPressed: () {}, onCallLogPressed: () {})),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.call), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text('History'), findsNothing);
    });

    testWidgets('without any menu actions hides the menu button and More', (tester) async {
      await tester.pumpWidget(
        buildTestable(
          const CallTile(
            leading: CircleAvatar(),
            name: 'John Doe',
            timeLabel: '12:00',
            callNumbers: [],
            expanded: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text('More'), findsNothing);
    });

    testWidgets('More opens the overflow menu without the inline actions', (tester) async {
      // Audio call is a primary (inline) action; copyNumber is an overflow action.
      await tester.pumpWidget(buildTestable(buildTile(expanded: true, onAudioCallPressed: () {})));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(CallTileActionsBar, 'Audio call'), findsOneWidget);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();

      // The overflow menu carries the remaining action, not the inline ones.
      expect(find.widgetWithText(PopupMenuItem<dynamic>, 'Copy number'), findsOneWidget);
      expect(find.widgetWithText(PopupMenuItem<dynamic>, 'Audio call'), findsNothing);
    });

    testWidgets('long press opens the full menu including inline actions', (tester) async {
      await tester.pumpWidget(buildTestable(buildTile(onAudioCallPressed: () {})));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('John Doe'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(PopupMenuItem<dynamic>, 'Audio call'), findsOneWidget);
      expect(find.widgetWithText(PopupMenuItem<dynamic>, 'Copy number'), findsOneWidget);
    });
  });

  group('CallTile accessibility', () {
    testWidgets('dial button is announced as "Call <name>" or "Video call <name>" and is targetable by id', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      for (final (dialIcon, dialIsVideo, label) in const [
        (null, false, 'Call John Doe'),
        (Icons.videocam, true, 'Video call John Doe'),
      ]) {
        await tester.pumpWidget(
          buildTestable(buildTile(onDialPressed: () {}, dialIcon: dialIcon, dialIsVideo: dialIsVideo)),
        );
        await tester.pumpAndSettle();

        expectTapTargetSemantics(
          tester,
          find.bySemanticsIdentifier(callTileDialId),
          label: label,
          identifier: callTileDialId,
          isButton: true,
        );
      }

      handle.dispose();
    });

    testWidgets('trailing menu button is announced as "More"', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(buildTestable(buildTile(onAudioCallPressed: () {})));
      await tester.pumpAndSettle();

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(callTileMenuId),
        label: 'More',
        identifier: callTileMenuId,
        isButton: true,
      );

      handle.dispose();
    });

    testWidgets('dial button fires its callback when activated through semantics', (tester) async {
      final handle = tester.ensureSemantics();

      var called = false;
      await tester.pumpWidget(buildTestable(buildTile(onDialPressed: () => called = true)));
      await tester.pumpAndSettle();

      await tapViaSemantics(tester, find.bySemanticsIdentifier(callTileDialId));
      expect(called, isTrue);

      handle.dispose();
    });

    testWidgets('the Contact action carries its id on the tappable node', (tester) async {
      final handle = tester.ensureSemantics();
      var opened = 0;

      await tester.pumpWidget(
        buildTestable(
          buildTile(
            identifier: contactsExtContactTileId,
            onTap: () {},
            expanded: true,
            onChatPressed: () {},
            onViewContactPressed: () => opened++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final action = find.bySemanticsIdentifier(callTileViewContactId);
      expectTapTargetSemantics(tester, action, label: 'Contact', identifier: callTileViewContactId, isButton: true);
      await tapViaSemantics(tester, action);
      expect(opened, 1);

      handle.dispose();
    });

    testWidgets('inline actions expose their visible label on the tappable node', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(buildTestable(buildTile(expanded: true, onVideoCallPressed: () {})));
      await tester.pumpAndSettle();

      expectTapTargetSemantics(
        tester,
        find.descendant(of: find.byType(CallTileActionsBar), matching: find.text('Video call')),
        label: 'Video call',
        isButton: true,
      );

      handle.dispose();
    });
  });
}
