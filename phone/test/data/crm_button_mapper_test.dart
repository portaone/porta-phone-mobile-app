import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

// The CRM button of the call screen from `callConfig.crmButton` and the embedded resource it
// names. A brand that configures nothing, or configures it half way, must get no button.
void main() {
  const template = 'https://crm.example.com/contact?phone={number}&direction={direction}';
  const resource = EmbeddedResource(
    id: 'crm',
    uri: template,
    payload: ['coreToken', 'userId'],
    reconnectStrategy: 'notifyOnly',
  );

  test('no entry, a switched-off entry or one naming no configured resource means no button', () {
    for (final (entry, why) in [
      (null, 'no entry'),
      (const AppConfigCrmButton(enabled: false, embeddedResourceId: 'crm'), 'switched off'),
      (const AppConfigCrmButton(embeddedResourceId: 'other'), 'an unknown resource'),
      (const AppConfigCrmButton(), 'no resource named'),
    ]) {
      expect(CrmButtonMapper.map(entry, const [resource]), isNull, reason: why);
    }
  });

  test('takes the page from the resource, the address as written', () {
    final crm = CrmButtonMapper.map(const AppConfigCrmButton(embeddedResourceId: 'crm'), const [resource])!;

    expect(crm.uriTemplate, template, reason: 'the placeholders stay findable');
    expect(crm.page.id, 'crm');
    expect(crm.page.payload, [EmbeddedPayloadData.coreToken, EmbeddedPayloadData.userId]);
    expect(crm.page.reconnectStrategy, ReconnectStrategy.notifyOnly);
    expect(crm.minNumberDigits, 5);
    expect(crm.icon, isNull);
    expect(crm.titleL10n, isNull);
  });

  test('an icon that is not a code point falls back to the default rather than failing', () {
    final crm = CrmButtonMapper.map(const AppConfigCrmButton(embeddedResourceId: 'crm', icon: 'contact_page'), const [
      resource,
    ])!;
    expect(crm.icon, isNull);
  });
}
