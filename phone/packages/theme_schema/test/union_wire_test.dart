import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:test/test.dart';
import 'package:theme_schema/theme_schema.dart';

/// Every union variant states its discriminator, and the decoder agrees.
///
/// Freezed writes a `$type` of its own and puts the value in the constructor's
/// initialiser list, where nothing outside the constructor can read it. So each
/// variant declares the field instead, with its word as the parameter default -
/// one place, readable by anything that looks at the class.
///
/// A declared field can also be given another value, which freezed's synthetic
/// one could not. That is what these tests are: every variant is built, written
/// and read back, and has to come back as itself.
void main() {
  _typesMatchTheWire();
  _anUnknownWordIsRefused();

  group('what the decoder makes of what the encoder wrote', () {
    test('a background, a supported feature and a bottom menu tab come back as the variant they say they are', () {
      final variants = <Object, Object Function(Map<String, dynamic>)>{
        for (final background in <PageBackground>[
          const PageBackground.solid(color: '#3A6EA5'),
          const PageBackground.gradient(colors: ['#000000', '#FFFFFF']),
          const PageBackground.image(imageUrl: 'https://example.invalid/a.png'),
        ])
          background: PageBackground.fromJson,
        for (final feature in <SupportedFeature>[
          const SupportedFeature.themeMode(),
          const SupportedFeature.videoCall(),
          const SupportedFeature.loggingConfig(),
          const SupportedFeature.systemNotifications(),
          const SupportedFeature.hybridPresence(),
          const SupportedFeature.callPull(),
        ])
          feature: SupportedFeature.fromJson,
        for (final tab in <BottomMenuTabScheme>[
          const BottomMenuTabScheme.favorites(titleL10n: 'a', icon: 'b'),
          const BottomMenuTabScheme.recents(titleL10n: 'a', icon: 'b'),
          const BottomMenuTabScheme.contacts(titleL10n: 'a', icon: 'b'),
          const BottomMenuTabScheme.keypad(titleL10n: 'a', icon: 'b'),
          const BottomMenuTabScheme.messaging(titleL10n: 'a', icon: 'b'),
          const BottomMenuTabScheme.voicemail(titleL10n: 'a', icon: 'b'),
          const BottomMenuTabScheme.embedded(titleL10n: 'a', icon: 'b', embeddedResourceId: '1'),
        ])
          tab: BottomMenuTabScheme.fromJson,
      };

      for (final MapEntry(key: variant, value: fromJson) in variants.entries) {
        final json = (variant as dynamic).toJson() as Map<String, dynamic>;
        expect(fromJson(json).runtimeType, variant.runtimeType);
      }
    });
  });
}

/// A field's type is the type the JSON carries.
///
/// A `JsonConverter<T, S>` is the one way those two can differ, and anything that
/// reads a field's type off the class - a schema generator among them - is then
/// describing something the document never contains. `IconDataConfig.codePoint`
/// was an `int` behind `JsonConverter<int, String>` while the JSON carried a
/// string like `e491`.
///
/// The answer is not to teach such a reader about converters. It is to have no
/// converter: a field whose type is the wire's cannot describe itself wrongly.
void _typesMatchTheWire() {
  group('what a converted field used to claim', () {
    test('and still reads as a number where one is wanted', () {
      // The parse moved to where the number is used. Both spellings are read,
      // because a theme stored before this carried either.
      expect(const IconDataConfig(codePoint: 'e491').codePointValue, 0xe491);
      expect(const IconDataConfig(codePoint: '0xe491').codePointValue, 0xe491);
    });
  });
}

/// A word the decoder does not know is refused.
///
/// The sealed base dispatches on `type` and has no default branch, so a document
/// naming a variant that does not exist fails to parse rather than quietly
/// becoming one that does.
void _anUnknownWordIsRefused() {
  group('what the decoder makes of a word it does not know', () {
    test('an unknown word is refused rather than read as something else', () {
      expect(() => PageBackground.fromJson({'type': 'video'}), throwsA(isA<CheckedFromJsonException>()));
      expect(() => SupportedFeature.fromJson({'type': 'telepathy'}), throwsA(isA<CheckedFromJsonException>()));
      expect(() => BottomMenuTabScheme.fromJson({'type': 'radio'}), throwsA(isA<CheckedFromJsonException>()));
    });
  });
}
