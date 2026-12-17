import 'package:test/test.dart';

import 'package:webtrit_phone_tools/src/commands/app_resources/constants/constants.dart';
import 'package:webtrit_phone_tools/src/commands/app_resources/utils/utils.dart';

void main() {
  Map<String, dynamic> filesWith(Object? embeddeds) => {
        assetAppConfigEmbeddedsPath: embeddeds,
      };

  group('TermsEmbedCheck.problemIn', () {
    test('finds nothing wrong with a terms page that has an address, among pages of other types', () {
      final files = filesWith([
        {'id': 'help-1', 'type': 'unknown', 'uri': 'https://brand.one/help'},
        {'id': 'terms-1', 'type': 'terms', 'uri': 'https://brand.one/terms'},
      ]);

      expect(TermsEmbedCheck.problemIn(files), isNull);
    });

    test('names the missing page', () {
      final cases = <String, Map<String, dynamic>>{
        'the brand has no embedded pages': filesWith(<Object?>[]),
        'none of the pages is of type terms': filesWith([
          {'id': 'help-1', 'type': 'unknown', 'uri': 'https://brand.one/help'},
        ]),
        'the bundle carries no embedded document at all': const {},
        'the embedded document is not a list': filesWith({'type': 'terms'}),
      };

      for (final MapEntry(key: description, value: files) in cases.entries) {
        expect(TermsEmbedCheck.problemIn(files), contains('Terms resource is missing'), reason: description);
      }
    });

    test('names the missing address of the terms page the phone opens', () {
      final cases = <String, List<Map<String, Object?>>>{
        for (final uri in <Object?>[null, '', '   '])
          'uri: "$uri"': [
            {'id': 'terms-1', 'type': 'terms', 'uri': uri},
          ],
        // The first terms page is judged, the one the phone opens.
        'the first of two terms pages': [
          {'id': 'terms-1', 'type': 'terms', 'uri': ''},
          {'id': 'terms-2', 'type': 'terms', 'uri': 'https://brand.one/terms'},
        ],
      };

      for (final MapEntry(key: description, value: embeddeds) in cases.entries) {
        expect(TermsEmbedCheck.problemIn(filesWith(embeddeds)), contains('has no address'), reason: description);
      }
    });
  });
}
