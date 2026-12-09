import 'package:material_ui/material_ui.dart';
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

  test('no entry means no button', () {
    expect(CrmButtonMapper.map(null, const [resource]), isNull);
  });

  test('a switched-off entry means no button', () {
    expect(
      CrmButtonMapper.map(const AppConfigCrmButton(enabled: false, embeddedResourceId: 'crm'), const [resource]),
      isNull,
    );
  });

  test('an entry naming no configured resource means no button', () {
    expect(CrmButtonMapper.map(const AppConfigCrmButton(embeddedResourceId: 'other'), const [resource]), isNull);
    expect(CrmButtonMapper.map(const AppConfigCrmButton(), const [resource]), isNull);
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

  test('takes the icon, the title and the threshold of the entry', () {
    final crm = CrmButtonMapper.map(
      const AppConfigCrmButton(embeddedResourceId: 'crm', icon: '0xe18b', titleL10n: 'CRM', minNumberDigits: 7),
      const [resource],
    )!;

    expect(crm.icon, const IconData(0xe18b, fontFamily: 'MaterialIcons'));
    expect(crm.titleL10n, 'CRM');
    expect(crm.minNumberDigits, 7);
  });

  test('an icon that is not a code point falls back to the default rather than failing', () {
    final crm = CrmButtonMapper.map(const AppConfigCrmButton(embeddedResourceId: 'crm', icon: 'contact_page'), const [
      resource,
    ])!;
    expect(crm.icon, isNull);
  });

  test('reaches the call config through CallMapper', () {
    final appConfig = AppConfig.fromJson(const {
      'callConfig': {
        'crmButton': {'embeddedResourceId': 'crm'},
      },
    });

    final withResources = CallMapper.map(
      appConfig,
      const FeatureOverrides(),
      null,
      embeddedResources: const [resource],
    );
    expect(withResources.crmButton?.uriTemplate, template);

    final unconfigured = CallMapper.map(AppConfig.fromJson(const {}), const FeatureOverrides(), null);
    expect(unconfigured.crmButton, isNull);
  });
}
