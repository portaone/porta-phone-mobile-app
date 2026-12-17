import 'package:test/test.dart';

import 'package:theme_schema/theme_schema.dart';

void main() {
  group('AppConfig.mainConfig parsing', () {
    test('the default terms item carries no embedded resource reference', () {
      // `0` used to stand here for "none". It is not an id: the app looks it up
      // among the application's embedded resources, finds nothing and falls
      // back to its built-in terms screen, so it only ever meant absence.
      // Both routes to the default matter: an absent settings block uses the
      // constructor default, a present-but-empty one uses the generated one.
      for (final json in const [
        <String, dynamic>{},
        <String, dynamic>{'settingsConfig': <String, dynamic>{}},
      ]) {
        // `settingsSections` and not `sections`: the default no longer sits in
        // the constructor, because a non-empty collection default crashes the
        // schema generator. Both routes still reach it - an absent settings
        // block and a present-but-empty one.
        final items = AppConfig.fromJson(json).settingsConfig.settingsSections.expand((section) => section.items);
        final terms = items.firstWhere((item) => item.type == 'terms');
        expect(terms.embeddedResourceId, isNull, reason: 'json: $json');
      }
    });
  });

  group('RecentsTabScheme.layout parsing', () {
    RecentsTabScheme recentsTab(Map<String, Object?> extra) {
      return BottomMenuTabScheme.fromJson({
            'type': 'recents',
            'enabled': true,
            'titleL10n': 'recents',
            'icon': '0xe03a',
            ...extra,
          })
          as RecentsTabScheme;
    }

    test('one that names none keeps the arrangement it has, and one written for a newer app still opens', () {
      expect(recentsTab(const {}).layout, RecentsLayoutScheme.tabbed);
      expect(recentsTab({'layout': 'something-this-build-never-heard-of'}).layout, RecentsLayoutScheme.tabbed);
    });
  });

  group('ContactsTabScheme.layout parsing', () {
    ContactsTabScheme contactsTab(Map<String, Object?> extra) {
      return BottomMenuTabScheme.fromJson({
            'type': 'contacts',
            'enabled': true,
            'titleL10n': 'contacts',
            'icon': '0xee35',
            ...extra,
          })
          as ContactsTabScheme;
    }

    test('one that names none keeps the arrangement it has, and one written for a newer app still opens', () {
      // The configurator can offer an arrangement before every installed app
      // can draw it. Such a build has to fall back to the one it knows, not
      // fail to read its own settings and take the whole configuration down
      // with it.
      expect(contactsTab(const {}).layout, ContactsLayoutScheme.tabbed);
      expect(contactsTab(const {}).favorites, isTrue);
      expect(contactsTab({'layout': 'something-this-build-never-heard-of'}).layout, ContactsLayoutScheme.tabbed);
    });
  });

  test('RecentsTabScheme.supportsCallHistory: the new key, the legacy useCdrs key and the default', () {
    bool recentsSupportsCallHistory(Map<String, Object?> extra) {
      final scheme = BottomMenuTabScheme.fromJson({
        'type': 'recents',
        'enabled': true,
        'titleL10n': 'recents',
        'icon': '0xe03a',
        ...extra,
      });
      return (scheme as RecentsTabScheme).supportsCallHistory;
    }

    const cases = <String, (Map<String, Object?>, bool)>{
      'new key is honoured (false)': ({'supportsCallHistory': false}, false),
      'new key is honoured (true)': ({'supportsCallHistory': true}, true),
      'legacy useCdrs key migrates when new key is absent (false)': ({'useCdrs': false}, false),
      'legacy useCdrs key migrates when new key is absent (true)': ({'useCdrs': true}, true),
      'new key wins over legacy useCdrs (true)': ({'supportsCallHistory': true, 'useCdrs': false}, true),
      'new key wins over legacy useCdrs (false)': ({'supportsCallHistory': false, 'useCdrs': true}, false),
      'explicit null new key does not fall back to legacy useCdrs (default applies)': (
        {'supportsCallHistory': null, 'useCdrs': false},
        true,
      ),
      'defaults to true when neither key is present': ({}, true),
    };

    for (final MapEntry(key: description, value: (json, expected)) in cases.entries) {
      expect(recentsSupportsCallHistory(json), expected, reason: description);
    }
  });
}
