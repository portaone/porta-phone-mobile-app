import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/autoprovision/models/models.dart';

void main() {
  AutoprovisionConfig config({String? oldToken}) => AutoprovisionConfig(
    configToken: 'config-token-value',
    oldToken: oldToken,
    tenantId: 'new-tenant',
    oldTenantId: 'old-tenant',
    defaultCoreUrl: 'https://core.example.com',
    coreVersionConstraint: '>=1.0.0',
  );

  test('the text for a log has neither the config token nor the session token', () {
    final text = config(oldToken: 'session-token-value').toString();

    expect(text, isNot(contains('config-token-value')));
    expect(text, isNot(contains('session-token-value')));
    expect(text, contains('replacesSession: true'));
    expect(text, contains('tenantId: new-tenant'));
  });
}
