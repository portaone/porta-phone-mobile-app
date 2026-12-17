import 'package:test/test.dart';

import 'package:webtrit_phone_tools/src/commands/app_resources/utils/utils.dart';

void main() {
  group('ArbMergeUtil.mergeArb', () {
    test('preserves local key order and appends new keys at the end', () {
      final local = <String, dynamic>{'a': '1', 'b': '2'};
      final downloaded = <String, dynamic>{'b': '2-updated', 'c': '3'};

      final result = ArbMergeUtil.mergeArb(local, downloaded);

      expect(result.keys.toList(), ['a', 'b', 'c']);
      expect(result['b'], '2-updated');
    });

    // The failure this rule exists for. The service keeps placeholders in a map
    // and hands them back alphabetically; `gen-l10n` turns their order into the
    // order of the generated method's arguments. Letting the download win
    // rewrote a call signature - which is a compile error when the two types
    // differ, and silently swapped arguments when they do not.
    test('keeps the order the app declared its placeholders in', () {
      final local = <String, dynamic>{
        'details': '{description} (code: {code})',
        '@details': {
          'placeholders': {
            'description': {'type': 'String'},
            'code': {'type': 'int'},
          },
        },
      };
      final downloaded = <String, dynamic>{
        'details': '{description} (kod: {code})',
        '@details': {
          'placeholders': {
            'code': {'type': 'int'},
            'description': {'type': 'String'},
          },
        },
      };

      final result = ArbMergeUtil.mergeArb(local, downloaded);

      expect(result['details'], '{description} (kod: {code})');
      final placeholders = (result['@details'] as Map<String, dynamic>)['placeholders'] as Map<String, dynamic>;
      expect(placeholders.keys.toList(), ['description', 'code']);
    });

    test('takes the definition of a message the checkout has never seen', () {
      final local = <String, dynamic>{'foo': 'Foo'};
      final downloaded = <String, dynamic>{
        'foo': 'Foo',
        'bar': 'Bar',
        '@bar': {'description': 'a message this checkout does not declare'},
      };

      final result = ArbMergeUtil.mergeArb(local, downloaded);

      expect(result['@bar'], {'description': 'a message this checkout does not declare'});
    });

    test('a locale marker is not a message definition and still comes across', () {
      final local = <String, dynamic>{'@@locale': 'en'};
      final downloaded = <String, dynamic>{'@@locale': 'uk'};

      expect(ArbMergeUtil.mergeArb(local, downloaded)['@@locale'], 'uk');
    });

    // The failure this rule exists for. The catalog follows master; release
    // 1.17.0 reads forwardFailed as a getter, and the catalog's text made
    // `gen-l10n` generate a method taking `name` instead.
    test('keeps the checkout text when the service changes the placeholders or sends text that does not parse', () {
      final cases = {
        'adds a placeholder': (
          <String, dynamic>{
            'voicemail_Snackbar_forwardFailed': 'Could not forward',
            '@voicemail_Snackbar_forwardFailed': {'description': 'Shown when forwarding failed.'},
          },
          <String, dynamic>{
            'voicemail_Snackbar_forwardFailed': "Couldn't forward to {name}",
            '@voicemail_Snackbar_forwardFailed': {'description': 'Shown when forwarding failed.'},
          },
          ['voicemail_Snackbar_forwardFailed'],
        ),
        'drops or renames a placeholder': (
          <String, dynamic>{'dropped': 'Hello {name}', 'renamed': 'Hello {name}'},
          <String, dynamic>{'dropped': 'Hello', 'renamed': 'Hello {user}'},
          ['dropped', 'renamed'],
        ),
        'sends text that does not parse': (
          <String, dynamic>{'greeting': 'Hello {name}'},
          <String, dynamic>{'greeting': 'Hello {name'},
          ['greeting'],
        ),
      };

      for (final MapEntry(key: description, value: (local, downloaded, expectedKept)) in cases.entries) {
        final kept = <String>[];

        final result = ArbMergeUtil.mergeArb(local, downloaded, onKept: kept.add);

        expect(result, local, reason: description);
        expect(kept, expectedKept, reason: description);
      }
    });

    test('takes the text when only the wording and the placeholder position change', () {
      final local = <String, dynamic>{'forwarded': 'Forwarded to {name}'};
      final downloaded = <String, dynamic>{'forwarded': '{name} received a copy'};
      final kept = <String>[];

      final result = ArbMergeUtil.mergeArb(local, downloaded, onKept: kept.add);

      expect(result['forwarded'], '{name} received a copy');
      expect(kept, isEmpty);
    });
  });
}
