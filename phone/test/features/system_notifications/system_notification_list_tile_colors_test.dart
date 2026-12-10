import 'package:flutter_test/flutter_test.dart';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/features/system_notifications/widgets/system_notification_list_tile.dart';
import 'package:webtrit_phone/features/system_notifications/widgets/system_notification_type_icon.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

// Everything drawn on a card takes the role paired with the card's surface:
// onPrimaryContainer while unread, onSurface once read, and the change fades
// with the surface. What is drawn under the card, on the screen, keeps
// onSurface.
void main() {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1F618F));

  SystemNotification notification({required bool seen}) => SystemNotification(
    id: 1,
    title: 'Maintenance tonight',
    content: 'Calls may drop for a minute.',
    type: SystemNotificationType.security,
    seen: seen,
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
  );

  Widget tile({bool seen = false, bool seenPending = false}) => MaterialApp(
    theme: ThemeData(colorScheme: scheme),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SystemNotificationListTile(
        notification(seen: seen),
        timeOrDateFormat: TimeOrDateFormat(time: DateFormat.Hm(), date: DateFormat.yMd()),
        seenPending: seenPending,
      ),
    ),
  );

  // The colour a text is painted in, inherited styles included.
  Color? textColor(WidgetTester tester, String text) =>
      tester.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText))).text.style?.color;

  Color? iconColor(WidgetTester tester, IconData icon) => tester
      .widget<RichText>(find.descendant(of: find.byIcon(icon), matching: find.byType(RichText)))
      .text
      .style
      ?.color;

  final kindIcon = SystemNotificationType.security.icon;

  testWidgets('an unread card draws its text and kind icon in onPrimaryContainer', (tester) async {
    await tester.pumpWidget(tile());
    await tester.pumpAndSettle();

    expect(textColor(tester, 'Maintenance tonight'), scheme.onPrimaryContainer);
    expect(textColor(tester, 'Calls may drop for a minute.'), scheme.onPrimaryContainer);
    expect(iconColor(tester, kindIcon), scheme.onPrimaryContainer);
  });

  testWidgets('a card read on the screen fades its text and icon to onSurface with the card', (tester) async {
    await tester.pumpWidget(tile());
    await tester.pumpAndSettle();

    await tester.pumpWidget(tile(seenPending: true));
    await tester.pump(const Duration(milliseconds: 500));
    final midway = textColor(tester, 'Maintenance tonight');
    expect(midway, isNot(scheme.onPrimaryContainer));
    expect(midway, isNot(scheme.onSurface));
    expect(iconColor(tester, kindIcon), midway);

    await tester.pumpAndSettle();
    expect(textColor(tester, 'Maintenance tonight'), scheme.onSurface);
    expect(iconColor(tester, kindIcon), scheme.onSurface);
  });

  testWidgets('a card read before the screen opened is in onSurface from the first frame', (tester) async {
    await tester.pumpWidget(tile(seen: true));

    expect(textColor(tester, 'Maintenance tonight'), scheme.onSurface);
    expect(iconColor(tester, kindIcon), scheme.onSurface);
  });

  testWidgets('a card read on the screen ends with the edge of a card read before', (tester) async {
    Color edge(WidgetTester tester) {
      final box = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration! as BoxDecoration;
      return (box.border! as Border).left.color;
    }

    await tester.pumpWidget(tile(seen: true));
    final readBefore = edge(tester);

    await tester.pumpWidget(tile());
    await tester.pumpAndSettle();
    expect(edge(tester), isNot(readBefore));

    await tester.pumpWidget(tile(seenPending: true));
    await tester.pumpAndSettle();
    expect(edge(tester), readBefore);
  });

  testWidgets('the title divider is outlineVariant', (tester) async {
    await tester.pumpWidget(tile());
    await tester.pumpAndSettle();

    expect(tester.widget<Divider>(find.byType(Divider)).color, scheme.outlineVariant);
  });

  testWidgets('the date under the card is onSurface', (tester) async {
    await tester.pumpWidget(tile());
    await tester.pumpAndSettle();

    final date = TimeOrDateFormat(time: DateFormat.Hm(), date: DateFormat.yMd()).format(DateTime.utc(2026, 10, 1));
    expect(textColor(tester, date), scheme.onSurface);
  });
}
