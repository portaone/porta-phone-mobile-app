import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

void main() {
  const authority = 'core.webtrit.com';
  const token = 'qwerty';
  const userId = '123';

  test('buildTenantUrl adds, keeps or updates the last tenant path segments', () {
    const cases = <(String, String), String>{
      // Empty tenantId adds nothing.
      ('/', ''): '/',
      ('/path1/path2', ''): '/path1/path2',
      // Not empty tenantId adds the segments.
      ('/', 'tid'): '/tenant/tid',
      ('/path1/path2', 'tid'): '/path1/path2/tenant/tid',
      // Empty tenantId does not update existing segments.
      ('/tenant/tid1', ''): '/tenant/tid1',
      ('/path1/path2/tenant/tid1', ''): '/path1/path2/tenant/tid1',
      // Not empty tenantId updates the last segments.
      ('/tenant/tid1', 'tid2'): '/tenant/tid2',
      ('/path1/path2/tenant/tid1', 'tid2'): '/path1/path2/tenant/tid2',
      ('/path1/tenant/tid1/path2/tenant/tid2', 'tid3'): '/path1/tenant/tid1/path2/tenant/tid3',
    };

    for (final MapEntry(key: (path, tenantId), value: expected) in cases.entries) {
      final tenantUrl = WebtritApiClient.buildTenantUrl(Uri.https(authority, path), tenantId);
      expect(tenantUrl.toString(), equals('https://$authority$expected'), reason: '$path + "$tenantId"');
    }
  });

  test('core mobile_remote_logging: a malformed block is read as none, and the rest of the info still is', () async {
    Future<SystemInfo> fetch(Map<String, Object?> core) {
      Future<Response> handler(Request request) async {
        return Response(jsonEncode({'core': core, 'postgres': {}}), 200, request: request);
      }

      final apiClient = WebtritApiClient.inner(Uri.https(authority), '', httpClient: MockClient(handler));
      return apiClient.getSystemInfo();
    }

    for (final block in [
      {'enabled': 'true', 'path': '/mobile-logs'},
      {'enabled': true, 'expires_at': 'tomorrow', 'path': '/mobile-logs'},
      'enabled',
    ]) {
      final info = await fetch({'version': '1.2.3', 'mobile_remote_logging': block});

      expect(info.core.mobileRemoteLogging, isNull, reason: '$block');
      expect(info.core.version, Version(1, 2, 3));
    }
  });

  test('the user agent is sent with every request when the app provides one, left to the platform otherwise', () async {
    for (final userAgent in ['WebTrit/1.8.2 (iPhone14,3; iOS: 17.4)', null]) {
      late Request captured;
      final httpClient = MockClient((request) async {
        captured = request;
        return Response(jsonEncode({'register': true}), 200, request: request);
      });
      final apiClient = WebtritApiClient.inner(Uri.https(authority), '', httpClient: httpClient, userAgent: userAgent);

      await apiClient.getAppStatus(token);

      expect(captured.headers['user-agent'], userAgent);
      expect(captured.headers.containsKey('user-agent'), userAgent != null);
    }
  });

  test('create user answers with an otp, a token or data, by the shape of the result', () async {
    final cases = <Map<String, Object?>, SessionResult>{
      {'otp_id': 'otp_id_1', 'delivery_channel': 'email', 'delivery_from': 'from_email_1'}: SessionOtpProvisional(
        otpId: 'otp_id_1',
        notificationType: OtpNotificationType.email,
        fromEmail: 'from_email_1',
      ),
      {'token': token, 'user_id': userId}: SessionToken(token: token, userId: userId),
      {'k1': 'v1', 'k2': 'v2', 'k3': 'v3'}: SessionData(data: {'k1': 'v1', 'k2': 'v2', 'k3': 'v3'}),
    };

    for (final MapEntry(key: answer, value: expected) in cases.entries) {
      late Request captured;
      final httpClient = MockClient((request) async {
        captured = request;
        return Response(jsonEncode(answer), 200, request: request);
      });
      final apiClient = WebtritApiClient.inner(Uri.https(authority), '', httpClient: httpClient);

      final result = await apiClient.createUser(
        SessionUserCredential(bundleId: 'bundle_id_1', type: AppType.web, identifier: 'identifier_1', email: 'email_1'),
      );

      expect(result, equals(expected));
      expect(captured.method, equalsIgnoringCase('post'));
      expect(captured.url.toString(), equals('https://$authority/api/v1/user'));
      expect(captured.headers['authorization'], isNull);
      expect(
        jsonDecode(captured.body),
        equals({'bundle_id': 'bundle_id_1', 'type': 'web', 'identifier': 'identifier_1', 'email': 'email_1'}),
      );
    }
  });
}
