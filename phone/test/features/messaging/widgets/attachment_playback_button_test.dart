// The tests of the voicemail player's play button, copied for the messaging
// feature's own copy; they go with it when the app's shared playback service
// replaces it.

import 'dart:ui' show SemanticsAction, Tristate;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_playback_button.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      // The button names itself for assistive technology, so it needs the
      // localizations even in a bare harness.
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets('offers to start playback while idle and to stop it while playing', (tester) async {
    await tester.pumpWidget(wrap(AttachmentPlaybackButton(playing: false, onPressed: () {})));
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    await tester.pumpWidget(wrap(AttachmentPlaybackButton(playing: true, onPressed: () {})));
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });

  testWidgets('reports the press', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(wrap(AttachmentPlaybackButton(playing: false, onPressed: () => pressed++)));

    await tester.tap(find.byType(AttachmentPlaybackButton));
    expect(pressed, 1);
  });

  testWidgets('with nothing to press it is a button that is off, and says so', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(wrap(const AttachmentPlaybackButton(playing: false, onPressed: null)));

    final data = tester.getSemantics(find.byType(AttachmentPlaybackButton)).getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isFalse);
    expect(data.flagsCollection.isEnabled, Tristate.isFalse);
    await tester.tap(find.byType(AttachmentPlaybackButton), warnIfMissed: false);

    handle.dispose();
  });
}
