import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:country_code_picker/country_code_picker.dart';

import 'package:webtrit_phone/features/settings/features/caller_id/widgets/dial_code_country.dart';
import 'package:webtrit_phone/features/settings/features/caller_id/widgets/widgets.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/caller_id_settings.dart';

void main() {
  /// The picker's own list, by dial code: the countries it would have to
  /// choose between when handed that code alone.
  Map<String, List<String>> countriesByDialCode() {
    final byDialCode = <String, List<String>>{};
    for (final country in codes) {
      byDialCode.putIfAbsent(country['dial_code']!, () => []).add(country['code']!);
    }
    return byDialCode;
  }

  group('the table of shared dial codes', () {
    test('has a row for every code the picker lists more than once, bar +7', () {
      final shared = {
        for (final MapEntry(key: dialCode, value: countries) in countriesByDialCode().entries)
          if (countries.length > 1) dialCode,
      };

      // +7 is shared too and is left out deliberately.
      expect(mainCountryOfSharedDialCode.keys.toSet(), shared.difference({'+7'}));
    });

    test('names a country that really has the code', () {
      final byDialCode = countriesByDialCode();

      for (final MapEntry(key: dialCode, value: country) in mainCountryOfSharedDialCode.entries) {
        expect(byDialCode[dialCode], contains(country), reason: '$country is not behind $dialCode');
      }
    });

    test('takes the country picked for a rule only when it has the rule\'s code', () {
      expect(countrySelectionForRule('+1', 'CA'), 'CA');
      expect(countrySelectionForRule('+1', 'GB'), 'US');
      expect(countrySelectionForRule('+1', 'XX'), 'US');
      expect(countrySelectionForRule('+1', null), 'US');
      expect(countrySelectionForRule('+54', null), '+54');
    });
  });

  group('a saved rule', () {
    Future<void> pumpRule(WidgetTester tester, String prefix, {String? country}) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // Keyed by the code, so each rule is a row of its own, the way the
        // screen builds them, rather than one row told to change.
        home: Scaffold(
          body: MatcherTile(
            key: ValueKey(prefix),
            matcher: PrefixMatcher(prefix, '555306', country: country),
            index: 0,
          ),
        ),
      ),
    );

    String shownFlag(WidgetTester tester) {
      final flag = tester.widget<Image>(
        find.descendant(of: find.byType(CountryCodePicker), matching: find.byType(Image)),
      );
      return (flag.image as AssetImage).assetName;
    }

    testWidgets('for +1 carries the flag of the United States, not of Canada', (tester) async {
      // The report: +1 picked with the American flag, saved, shown as Canada.
      await pumpRule(tester, '+1');

      expect(shownFlag(tester), 'flags/us.png');
    });

    testWidgets('for +1 picked as Canada carries the flag of Canada', (tester) async {
      // +1 is shared, so only the country kept with the rule can tell Canada
      // from the United States, which the code alone would show.
      await pumpRule(tester, '+1', country: 'CA');

      expect(shownFlag(tester), 'flags/ca.png');
      expect(find.text('+1'), findsOneWidget);
      // And names the country it keeps to a screen reader.
      expect(find.bySemanticsLabel('Calls to +1, Canada, show 555306'), findsOneWidget);
    });
  });
}
