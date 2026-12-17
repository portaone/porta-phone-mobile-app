import 'dart:async';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

void main() {
  const authority = 'demo.webtrit.com';
  const token = 'token_1';

  // Verbatim payload shape served by a deployment with bundled coturn.
  const responseBody = '''
{
  "ttl": 43200,
  "ice_servers": [
    {"urls": ["stun:turn.example.com:3478"]},
    {"username": "1788215689:8", "urls": ["turn:turn.example.com:3478?transport=udp"], "credential": "secret"},
    {"username": "1788215689:8", "urls": ["turns:turn.example.com:443?transport=tcp"], "credential": "secret"}
  ],
  "expires_at": "2026-08-31T22:34:49.607820Z"
}
''';

  WebtritApiClient clientAnswering(int statusCode, {String body = ''}) {
    Future<Response> handler(Request request) async {
      return Response(body, statusCode, request: request, headers: const {'content-type': 'application/json'});
    }

    return WebtritApiClient.inner(Uri.https(authority), '', httpClient: MockClient(handler));
  }

  group('getUserIceServers', () {
    group('trusted certificates', () {
      late List<LogRecord> warnings;
      late StreamSubscription<LogRecord> subscription;

      setUp(() {
        Logger.root.level = Level.ALL;
        warnings = [];
        subscription = Logger('WebtritApiClient').onRecord.listen((record) {
          if (record.level >= Level.WARNING) warnings.add(record);
        });
      });

      tearDown(() => subscription.cancel());

      test('warns that certificates a core still serves are ignored, and stays quiet when it serves none', () async {
        await clientAnswering(200, body: responseBody).getUserIceServers(token);
        await clientAnswering(200, body: '{"ice_servers": [], "trusted_certificates": []}').getUserIceServers(token);

        expect(warnings, isEmpty);

        final apiClient = clientAnswering(
          200,
          body: '{"ice_servers": [{"urls": ["turns:host:443"]}], "trusted_certificates": ["pem"]}',
        );

        final response = await apiClient.getUserIceServers(token);

        expect(response.iceServers.single.urls, ['turns:host:443']);
        expect(warnings.single.message, contains('ignoring 1 trusted certificate(s)'));
      });
    });

    test('throws EndpointNotSupportedException when the core has no such endpoint', () {
      expect(clientAnswering(501).getUserIceServers(token), throwsA(isA<EndpointNotSupportedException>()));
      expect(clientAnswering(404).getUserIceServers(token), throwsA(isA<EndpointNotSupportedException>()));
    });
  });
}
