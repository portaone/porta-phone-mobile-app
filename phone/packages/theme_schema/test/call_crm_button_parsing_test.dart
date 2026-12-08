import 'package:test/test.dart';

import 'package:theme_schema/theme_schema.dart';

void main() {
  group('AppConfigCall.crmButton', () {
    test('is absent when the configuration says nothing', () {
      expect(AppConfigCall.fromJson(const {}).crmButton, isNull);
      expect(AppConfig.fromJson(const {}).callConfig.crmButton, isNull);
    });

    test('takes the defaults for what an entry leaves out', () {
      final crm = AppConfigCall.fromJson(const {
        'crmButton': {'embeddedResourceId': 'crm'},
      }).crmButton!;

      expect(crm.enabled, isTrue);
      expect(crm.embeddedResourceId, 'crm');
      expect(crm.icon, isNull);
      expect(crm.titleL10n, isNull);
      expect(crm.minNumberDigits, 5);
    });

    test('reads every key it declares', () {
      final crm = AppConfigCall.fromJson(const {
        'crmButton': {
          'enabled': false,
          'embeddedResourceId': 'crm',
          'icon': '0xe18b',
          'titleL10n': 'CRM',
          'minNumberDigits': 7,
        },
      }).crmButton!;

      expect(
        crm,
        const AppConfigCrmButton(
          enabled: false,
          embeddedResourceId: 'crm',
          icon: '0xe18b',
          titleL10n: 'CRM',
          minNumberDigits: 7,
        ),
      );
    });

    test('an empty entry parses, so a half-written one cannot stop the app starting', () {
      final crm = AppConfigCall.fromJson(const {'crmButton': <String, Object?>{}}).crmButton!;
      expect(crm.embeddedResourceId, isNull);
    });

    test('comes back as itself through toJson', () {
      const call = AppConfigCall(
        crmButton: AppConfigCrmButton(embeddedResourceId: 'crm', icon: '0xe18b', minNumberDigits: 6),
      );
      expect(AppConfigCall.fromJson(call.toJson()), call);
    });

    test('is declared in the published schema', () {
      final defs = AppConfig.jsonSchema[r'$defs']! as Map<String, Object?>;
      final call = defs['AppConfigCall']! as Map<String, Object?>;
      final crm = defs['AppConfigCrmButton']! as Map<String, Object?>;
      expect((call['properties']! as Map<String, Object?>).keys, contains('crmButton'));
      expect(
        (crm['properties']! as Map<String, Object?>).keys,
        containsAll(['enabled', 'embeddedResourceId', 'icon', 'titleL10n', 'minNumberDigits']),
      );
    });
  });
}
