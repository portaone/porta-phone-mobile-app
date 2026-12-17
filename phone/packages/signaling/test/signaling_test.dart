import 'package:test/test.dart';

import 'package:signaling/signaling.dart';

void main() {
  const host = 'core.webtrit.com';

  test('buildTenantUrl adds, keeps or updates the last tenant path segments', () {
    const cases = <(String, String), String>{
      // Empty tenantId adds nothing.
      ('/', ''): '/',
      ('/path', ''): '/path',
      // Not empty tenantId adds the segments.
      ('/', 'tid'): '/tenant/tid',
      ('/path', 'tid'): '/path/tenant/tid',
      // Empty tenantId does not update existing segments.
      ('/tenant/tid1', ''): '/tenant/tid1',
      ('/path/tenant/tid1', ''): '/path/tenant/tid1',
      // Not empty tenantId updates the last segments.
      ('/tenant/tid1', 'tid2'): '/tenant/tid2',
      ('/path/tenant/tid1', 'tid2'): '/path/tenant/tid2',
      ('/path1/tenant/tid1/path2/tenant/tid2', 'tid3'): '/path1/tenant/tid1/path2/tenant/tid3',
    };

    for (final MapEntry(key: (path, tenantId), value: expected) in cases.entries) {
      final tenantUrl = WebtritSignalingClient.buildTenantUrl(Uri(scheme: 'wss', host: host, path: path), tenantId);
      expect(tenantUrl.toString(), equals('wss://$host$expected'), reason: '$path + "$tenantId"');
    }
  });
}
