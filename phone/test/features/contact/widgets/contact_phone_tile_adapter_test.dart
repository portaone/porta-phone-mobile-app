import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/contact/widgets/contact_phone_tile_adapter.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

void main() {
  Widget buildTestable(ContactPhoneTileAdapter adapter) {
    return MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: adapter),
    );
  }

  ContactPhoneTileAdapter buildAdapter({
    String number = '1001',
    String displayLabel = 'ext',
    bool favorite = false,
    List<String> callNumbers = const [],
    bool isSmsEnabled = false,
    bool isMessageEnabled = false,
    bool enableTileFavorite = false,
    bool enableTileVoiceCall = false,
    bool enableTileVideoCall = false,
    bool enableTileTransfer = false,
    bool enableTileCallLog = false,
    bool hasActiveCall = false,
    bool isPickingDestination = false,
    VoidCallback? onPickPressed,
    String? pickLabel,
    IconData? pickIcon,
    void Function(bool)? onFavoriteChanged,
    VoidCallback? onAudioPressed,
    VoidCallback? onVideoPressed,
    VoidCallback? onTransferPressed,
    VoidCallback? onSmsPressed,
    VoidCallback? onCallLogPressed,
    VoidCallback? onMessagePressed,
    void Function(String)? onCallFromPressed,
  }) {
    return ContactPhoneTileAdapter(
      number: number,
      displayLabel: displayLabel,
      favorite: favorite,
      callNumbers: callNumbers,
      isSmsEnabled: isSmsEnabled,
      isMessageEnabled: isMessageEnabled,
      enableTileFavorite: enableTileFavorite,
      enableTileVoiceCall: enableTileVoiceCall,
      enableTileVideoCall: enableTileVideoCall,
      enableTileTransfer: enableTileTransfer,
      enableTileCallLog: enableTileCallLog,
      hasActiveCall: hasActiveCall,
      isPickingDestination: isPickingDestination,
      onPickPressed: onPickPressed,
      pickLabel: pickLabel,
      pickIcon: pickIcon,
      onFavoriteChanged: onFavoriteChanged ?? (_) {},
      onAudioPressed: onAudioPressed ?? () {},
      onVideoPressed: onVideoPressed ?? () {},
      onTransferPressed: onTransferPressed ?? () {},
      onSmsPressed: onSmsPressed ?? () {},
      onCallLogPressed: onCallLogPressed ?? () {},
      onMessagePressed: onMessagePressed ?? () {},
      onCallFromPressed: onCallFromPressed ?? (_) {},
    );
  }

  group('ContactPhoneTileAdapter', () {
    testWidgets('the star follows enableTileFavorite and favorite, and a press toggles it', (tester) async {
      await tester.pumpWidget(buildTestable(buildAdapter(enableTileFavorite: false)));
      expect(find.byKey(contactPhoneTileFavIconKey), findsNothing);

      for (final favorite in [true, false]) {
        bool? received;
        await tester.pumpWidget(
          buildTestable(
            buildAdapter(enableTileFavorite: true, favorite: favorite, onFavoriteChanged: (v) => received = v),
          ),
        );

        expect(find.byIcon(Icons.star), favorite ? findsOneWidget : findsNothing, reason: '$favorite');
        expect(find.byIcon(Icons.star_border), favorite ? findsNothing : findsOneWidget, reason: '$favorite');
        await tester.tap(find.byKey(contactPhoneTileFavIconKey));
        expect(received, !favorite, reason: '$favorite');
      }
    });

    testWidgets('each call and message icon shows by its flag and reports a press', (tester) async {
      final cases = <(String, IconData, ContactPhoneTileAdapter Function(bool, VoidCallback))>[
        ('audio', Icons.call, (on, cb) => buildAdapter(enableTileVoiceCall: on, onAudioPressed: cb)),
        ('video', Icons.videocam, (on, cb) => buildAdapter(enableTileVideoCall: on, onVideoPressed: cb)),
        ('message', Icons.message, (on, cb) => buildAdapter(isMessageEnabled: on, onMessagePressed: cb)),
      ];
      for (final (name, icon, build) in cases) {
        var called = false;
        await tester.pumpWidget(buildTestable(build(false, () {})));
        expect(find.byIcon(icon), findsNothing, reason: name);

        await tester.pumpWidget(buildTestable(build(true, () => called = true)));
        expect(find.byIcon(icon), findsOneWidget, reason: name);
        await tester.tap(find.byIcon(icon));
        expect(called, isTrue, reason: name);
      }
    });

    group('the control that answers a choice', () {
      testWidgets('is shown for a number the purpose will take', (tester) async {
        await tester.pumpWidget(buildTestable(buildAdapter(isPickingDestination: true, onPickPressed: () {})));

        expect(find.byIcon(Icons.phone_forwarded), findsOneWidget);
      });

      testWidgets('carries the mark of what is being chosen for', (tester) async {
        await tester.pumpWidget(
          buildTestable(buildAdapter(isPickingDestination: true, onPickPressed: () {}, pickIcon: Icons.person_add)),
        );

        expect(find.byIcon(Icons.person_add), findsOneWidget);
        expect(find.byIcon(Icons.phone_forwarded), findsNothing);
      });

      testWidgets('is not shown for one it refuses', (tester) async {
        // A refusal has one shape - no callback - so the row cannot look
        // pickable and then decline.
        await tester.pumpWidget(buildTestable(buildAdapter(isPickingDestination: true)));

        expect(find.byIcon(Icons.phone_forwarded), findsNothing);
      });

      testWidgets('does not depend on the call-transfer configuration', (tester) async {
        // That setting is permission to hand a call over, not permission to
        // answer whatever is being asked. Gating on it left another purpose
        // unanswerable wherever transfers are switched off.
        await tester.pumpWidget(
          buildTestable(buildAdapter(enableTileTransfer: false, isPickingDestination: true, onPickPressed: () {})),
        );

        expect(find.byIcon(Icons.phone_forwarded), findsOneWidget);
      });

      testWidgets('takes the place of calling, even on a row that cannot be picked', (tester) async {
        // Left in place the call controls act on a number the person came here
        // to choose, and on a refused row they were the only thing on offer.
        await tester.pumpWidget(
          buildTestable(buildAdapter(enableTileVoiceCall: true, enableTileVideoCall: true, isPickingDestination: true)),
        );

        expect(find.byIcon(Icons.call), findsNothing);
        expect(find.byIcon(Icons.videocam), findsNothing);
      });

      testWidgets('is named by whoever is asking', (tester) async {
        await tester.pumpWidget(
          buildTestable(buildAdapter(isPickingDestination: true, onPickPressed: () {}, pickLabel: 'Forward to 1001')),
        );

        expect(find.bySemanticsLabel('Forward to 1001'), findsOneWidget);
      });

      testWidgets('leaves no other way to submit while a choice is being made', (tester) async {
        // The overflow menu kept "Transfer current call" during picking, and
        // that entry reached the purpose without asking whether it would take
        // the number. A route around the rule is the rule not applying.
        await tester.pumpWidget(
          buildTestable(buildAdapter(enableTileTransfer: true, hasActiveCall: true, isPickingDestination: true)),
        );

        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();

        expect(find.text('Transfer current call'), findsNothing);
      });

      testWidgets('reports the choice when pressed', (tester) async {
        var called = false;
        await tester.pumpWidget(
          buildTestable(buildAdapter(isPickingDestination: true, onPickPressed: () => called = true)),
        );

        await tester.tap(find.byIcon(Icons.phone_forwarded));
        expect(called, isTrue);
      });
    });

    testWidgets('each menu entry shows by its flags and reports a press', (tester) async {
      final cases = <(String, ContactPhoneTileAdapter Function(VoidCallback), ContactPhoneTileAdapter)>[
        // A transfer needs a call to hand over: enabled alone it is not offered.
        (
          'Transfer current call',
          (cb) => buildAdapter(enableTileTransfer: true, hasActiveCall: true, onTransferPressed: cb),
          buildAdapter(enableTileTransfer: true, hasActiveCall: false),
        ),
        ('Send sms message', (cb) => buildAdapter(isSmsEnabled: true, onSmsPressed: cb), buildAdapter()),
        ('History', (cb) => buildAdapter(enableTileCallLog: true, onCallLogPressed: cb), buildAdapter()),
      ];
      for (final (entry, shown, hidden) in cases) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(buildTestable(hidden));
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        expect(find.text(entry), findsNothing, reason: entry);

        var called = false;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(buildTestable(shown(() => called = true)));
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry));
        await tester.pumpAndSettle();
        expect(called, isTrue, reason: entry);
      }
    });
  });
}
