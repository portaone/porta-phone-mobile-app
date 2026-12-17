import 'package:test/test.dart';

import 'package:webtrit_phone_tools/src/commands/app_resources/models/build_bundle.dart';

/// What goes under the icon.
///
/// It used to be the brand's `name`, which is also the label an operator files
/// the brand under in the configurator - one field, so renaming the one renamed
/// the other on every phone that updated. The two are separate now, and a brand
/// that has not been given a caption still gets the name, because that is what
/// every build so far has shipped with.
void main() {
  BundleApplication brand({String? name, String? android, String? ios}) =>
      BundleApplication(name: name, androidLaunchName: android, iosLaunchName: ios);

  test('picks the caption under the icon per store', () {
    final cases = {
      'takes the caption a brand gives each store': (
        brand(name: 'Filed under this', android: 'Acme Phone', ios: 'Acme'),
        ('Acme Phone', 'Acme'),
      ),
      'falls back to the name a brand has always been built with': (brand(name: 'Acme'), ('Acme', 'Acme')),
      // An operator who clears the field means "use the name", not "ship an app
      // with no label".
      'treats a caption of blanks as none at all': (brand(name: 'Acme', android: '   '), ('Acme', 'Acme')),
      'trims what it is given rather than shipping the spaces': (
        brand(name: 'Acme', android: '  Acme Phone  '),
        ('Acme Phone', 'Acme'),
      ),
    };

    for (final MapEntry(key: description, value: (application, (android, ios))) in cases.entries) {
      expect(application.launchNameFor(BuildPlatform.android), android, reason: description);
      expect(application.launchNameFor(BuildPlatform.ios), ios, reason: description);
    }
  });
}
