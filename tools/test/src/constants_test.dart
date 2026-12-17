import 'package:test/test.dart';

import 'package:webtrit_phone_tools/src/constants.dart';

void main() {
  test('a run talks to the configurator backend unless an override points it at another deployment', () {
    expect(resolveConfiguratorApiUrl(const {}), configuratorProdApiUrl);
    expect(
      resolveConfiguratorApiUrl(const {configuratorApiUrlVariable: 'http://127.0.0.1:8080/v1'}),
      'http://127.0.0.1:8080/v1',
    );
  });
}
