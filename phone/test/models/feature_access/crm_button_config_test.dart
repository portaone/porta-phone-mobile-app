import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

// The CRM button of the call screen: for which numbers it is offered, and the address of the page
// it opens for a call.
void main() {
  CrmButtonConfig crm({String template = 'https://crm.example.com/contact', int? minNumberDigits}) {
    return CrmButtonConfig(
      page: EmbeddedData(
        id: 'crm',
        uri: Uri.parse(template),
        reconnectStrategy: ReconnectStrategy.softReload,
        payload: const [EmbeddedPayloadData.coreToken],
        titleL10n: 'Resource title',
      ),
      uriTemplate: template,
      minNumberDigits: minNumberDigits ?? CrmButtonConfig.defaultMinNumberDigits,
    );
  }

  test('digitCount counts and digitsOf keeps the digits only', () {
    expect(CrmButtonConfig.digitCount('+1 (555) 010-2000'), 11);
    expect(CrmButtonConfig.digitCount('380 44 123'), 8);
    expect(CrmButtonConfig.digitCount('sip:1001@pbx.example.com'), 4);
    expect(CrmButtonConfig.digitCount('anonymous'), 0);
    expect(CrmButtonConfig.digitCount(''), 0);

    expect(CrmButtonConfig.digitsOf('+16402057508'), '16402057508');
    expect(CrmButtonConfig.digitsOf('+1 640-205-7508'), '16402057508');
    expect(CrmButtonConfig.digitsOf('(555) 010.2000'), '5550102000');
    expect(CrmButtonConfig.digitsOf('anonymous'), '');
  });

  test('appliesTo', () {
    final byDefault = crm();
    final eight = crm(minNumberDigits: 8);
    final cases = <(String, CrmButtonConfig, String, bool)>[
      ('an extension of four digits is left out by default', byDefault, '1001', false),
      ('an extension of three digits is left out by default', byDefault, '101', false),
      ('a plus and a space are not digits', byDefault, '+12 3', false),
      ('five digits get the button by default', byDefault, '10012', true),
      ('a full number gets it', byDefault, '+380991234567', true),
      ('a formatted number gets it', byDefault, '+1 555 0100', true),
      ('below a configured threshold', eight, '1234567', false),
      ('at a configured threshold', eight, '12345678', true),
      ('a zero threshold offers it to anything', crm(minNumberDigits: 0), 'anonymous', true),
    ];
    for (final (reason, config, number, expected) in cases) {
      expect(config.appliesTo(number), expected, reason: reason);
    }
  });

  group('uriFor', () {
    const template = 'https://crm.example.com/contact?phone={number}&direction={direction}';

    test('fills the number and the direction in', () {
      final uri = crm(template: template).uriFor(number: '5550100', direction: CrmCallDirection.inbound);
      expect(uri.toString(), 'https://crm.example.com/contact?phone=5550100&direction=inbound');
      expect(uri.queryParameters, {'phone': '5550100', 'direction': 'inbound'});
    });

    test('URL-encodes the number, so a plus or a space keeps its meaning', () {
      final uri = crm(template: template).uriFor(number: '+1 555&0100', direction: CrmCallDirection.inbound);
      expect(uri.toString(), 'https://crm.example.com/contact?phone=%2B1%20555%260100&direction=inbound');
      expect(uri.queryParameters['phone'], '+1 555&0100');
    });

    test('fills a placeholder in the path and one written percent-encoded', () {
      final path = crm(template: 'https://crm.example.com/c/{number}/{direction}');
      expect(
        path.uriFor(number: '+15550100', direction: CrmCallDirection.outbound).toString(),
        'https://crm.example.com/c/%2B15550100/outbound',
      );
      final encoded = crm(template: 'https://crm.example.com/c?n=%7Bnumber%7D&d=%7bdirection%7d');
      expect(
        encoded.uriFor(number: '5550100', direction: CrmCallDirection.inbound).toString(),
        'https://crm.example.com/c?n=5550100&d=inbound',
      );
    });

    test('fills {number} and {number_digits} side by side, each in its own form', () {
      final config = crm(template: 'https://crm.example.com/c/{number_digits}?n={number}&e=%7Bnumber_digits%7D');
      expect(
        config.uriFor(number: '+16402057508', direction: CrmCallDirection.outbound).toString(),
        'https://crm.example.com/c/16402057508?n=%2B16402057508&e=16402057508',
      );
    });

    test('leaves an address without placeholders as it is', () {
      final uri = crm().uriFor(number: '5550100', direction: CrmCallDirection.inbound);
      expect(uri.toString(), 'https://crm.example.com/contact');
    });
  });

  group('pageFor', () {
    test('keeps what the resource says and takes the filled address; the button title wins', () {
      final config = crm(template: 'https://crm.example.com/c?p={number}');
      final page = config.pageFor(number: '5550100', direction: CrmCallDirection.inbound);
      expect(page.id, 'crm');
      expect(page.uri.toString(), 'https://crm.example.com/c?p=5550100');
      expect(page.payload, [EmbeddedPayloadData.coreToken], reason: 'the sign-in token reaches the page');
      expect(page.reconnectStrategy, ReconnectStrategy.softReload);
      expect(page.titleL10n, 'Resource title');

      final base = crm();
      final titled = CrmButtonConfig(page: base.page, uriTemplate: base.uriTemplate, titleL10n: 'CRM');
      expect(titled.pageFor(number: '5550100', direction: CrmCallDirection.inbound).titleL10n, 'CRM');
    });
  });
}
