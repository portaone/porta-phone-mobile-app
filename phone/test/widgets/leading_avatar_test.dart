import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/avatar_status_badge.dart';
import 'package:webtrit_phone/widgets/leading_avatar.dart';
import 'package:webtrit_phone/widgets/safe_network_image.dart';

void main() {
  Widget wrap(Widget child, {NameColorsStyle? nameColors}) {
    return MaterialApp(
      // The status badge names its state from l10n, so the delegates have to
      // be here as they are in the app.
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        extensions: [
          LeadingAvatarStyles(
            primary: LeadingAvatarStyle(
              backgroundColor: const Color(0xFFEEF3F6),
              initialsTextStyle: const TextStyle(color: Color(0xFF1F618F)),
              nameColors: nameColors,
            ),
          ),
        ],
      ),
      home: Scaffold(body: child),
    );
  }

  Color backgroundOf(WidgetTester tester) {
    final container = tester.widget<Container>(
      find.descendant(of: find.byType(LeadingAvatar), matching: find.byType(Container)).first,
    );
    return (container.decoration! as BoxDecoration).color!;
  }

  Color initialsColorOf(WidgetTester tester) {
    return tester
        .widget<Text>(find.descendant(of: find.byType(LeadingAvatar), matching: find.byType(Text)))
        .style!
        .color!;
  }

  group('LeadingAvatar name colors', () {
    testWidgets(
      'derives the background from the username, with initials that contrast it, also without a nameColors block',
      (tester) async {
        await tester.pumpWidget(wrap(const LeadingAvatar(username: 'John Doe'), nameColors: const NameColorsStyle()));

        expect(backgroundOf(tester), AvatarColors.background('John Doe', Brightness.light));
        expect(initialsColorOf(tester), AvatarColors.foreground(backgroundOf(tester), Brightness.light));

        await tester.pumpWidget(wrap(const LeadingAvatar(username: 'John Doe')));

        expect(backgroundOf(tester), AvatarColors.background('John Doe', Brightness.light), reason: 'on by default');
      },
    );

    testWidgets('keeps the themed colors when disabled', (tester) async {
      await tester.pumpWidget(
        wrap(const LeadingAvatar(username: 'John Doe'), nameColors: const NameColorsStyle(enabled: false)),
      );

      expect(backgroundOf(tester), const Color(0xFFEEF3F6));
      expect(initialsColorOf(tester), const Color(0xFF1F618F));
    });
  });

  group('LeadingAvatar photo resolution', () {
    testWidgets('asks Gravatar for a shared size that covers what it paints', (tester) async {
      // The test binding paints at 3.0, so a 74 px avatar is 222 real pixels, asked for
      // as the 256 every other avatar of about that size asks for.
      await tester.pumpWidget(
        wrap(
          LeadingAvatar(
            username: 'John Doe',
            thumbnailUrl: Uri.parse('https://www.gravatar.com/avatar/abc'),
            radius: 37,
          ),
        ),
      );

      final image = tester.widget<SafeNetworkImage>(find.byType(SafeNetworkImage));
      expect(Uri.parse(image.url).queryParameters['s'], '256');
    });
  });

  group('LeadingAvatar badge slot', () {
    testWidgets('hands the status badge the avatar diameter', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PresenceViewParams(
              hybridPresenceSupport: false,
              blfViaSipSupport: false,
              presenceViaSipSupport: false,
              child: Center(
                child: LeadingAvatar(
                  username: 'John Doe',
                  radius: 20,
                  badge: AvatarStatusBadge.maybe(registered: true),
                ),
              ),
            ),
          ),
        ),
      );

      final dot = find.descendant(of: find.byType(AvatarStatusBadge), matching: find.byType(Container));
      final avatar = tester.getRect(find.byType(LeadingAvatar));

      // The slot hands over the whole avatar square: the dot is sized from it
      // and placed on its edge, which is only possible if it knows the size.
      expect(tester.getSize(dot), Size(avatar.width * 0.4, avatar.width * 0.4));
      final reach = (tester.getRect(dot).center - avatar.center).distance;
      expect(reach, closeTo(avatar.width / 2, 0.01));
      expect(tester.getRect(dot).right, greaterThan(avatar.right));
    });
  });
}
