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

  group('digitCount', () {
    test('counts digits only', () {
      expect(CrmButtonConfig.digitCount('+1 (555) 010-2000'), 11);
      expect(CrmButtonConfig.digitCount('380 44 123'), 8);
      expect(CrmButtonConfig.digitCount('sip:1001@pbx.example.com'), 4);
      expect(CrmButtonConfig.digitCount('anonymous'), 0);
      expect(CrmButtonConfig.digitCount(''), 0);
    });
  });

  group('appliesTo', () {
    test('leaves out extensions of four digits and fewer by default', () {
      final config = crm();
      expect(config.appliesTo('1001'), isFalse);
      expect(config.appliesTo('101'), isFalse);
      expect(config.appliesTo('+12 3'), isFalse, reason: 'a plus and a space are not digits');
    });

    test('offers the button from five digits by default', () {
      final config = crm();
      expect(config.appliesTo('10012'), isTrue);
      expect(config.appliesTo('+380991234567'), isTrue);
      expect(config.appliesTo('+1 555 0100'), isTrue);
    });

    test('follows the configured threshold', () {
      final config = crm(minNumberDigits: 8);
      expect(config.appliesTo('1234567'), isFalse);
      expect(config.appliesTo('12345678'), isTrue);
      expect(crm(minNumberDigits: 0).appliesTo('anonymous'), isTrue);
    });
  });

  group('uriFor', () {
    const template = 'https://crm.example.com/contact?phone={number}&direction={direction}';

    test('fills the number and the direction in', () {
      final uri = crm(template: template).uriFor(number: '5550100', direction: CrmCallDirection.inbound);
      expect(uri.toString(), 'https://crm.example.com/contact?phone=5550100&direction=inbound');
      expect(uri.queryParameters, {'phone': '5550100', 'direction': 'inbound'});
    });

    test('names the direction inbound or outbound', () {
      final config = crm(template: template);
      expect(
        config.uriFor(number: '5550100', direction: CrmCallDirection.outbound).queryParameters['direction'],
        'outbound',
      );
      expect(CrmCallDirection.values.map((d) => d.name), ['inbound', 'outbound']);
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

    test('leaves an address without placeholders as it is', () {
      final uri = crm().uriFor(number: '5550100', direction: CrmCallDirection.inbound);
      expect(uri.toString(), 'https://crm.example.com/contact');
    });
  });

  group('pageFor', () {
    test('keeps what the resource says and takes the filled address', () {
      final config = crm(template: 'https://crm.example.com/c?p={number}');
      final page = config.pageFor(number: '5550100', direction: CrmCallDirection.inbound);
      expect(page.id, 'crm');
      expect(page.uri.toString(), 'https://crm.example.com/c?p=5550100');
      expect(page.payload, [EmbeddedPayloadData.coreToken], reason: 'the sign-in token reaches the page');
      expect(page.reconnectStrategy, ReconnectStrategy.softReload);
      expect(page.titleL10n, 'Resource title');
    });

    test('takes the button title over the resource one', () {
      final base = crm();
      final titled = CrmButtonConfig(page: base.page, uriTemplate: base.uriTemplate, titleL10n: 'CRM');
      expect(titled.pageFor(number: '5550100', direction: CrmCallDirection.inbound).titleL10n, 'CRM');
    });
  });
}
