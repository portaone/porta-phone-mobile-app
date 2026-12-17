import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

void main() {
  test('getCdrHistory sends filters and page parameters', () async {
    late Request captured;
    final httpClient = MockClient((request) async {
      captured = request;
      return Response('{"items": []}', 200, request: request, headers: const {'content-type': 'application/json'});
    });
    final apiClient = WebtritApiClient.inner(Uri.https('core.webtrit.com'), '', httpClient: httpClient);
    final timeFrom = DateTime.utc(2026, 1, 2, 3, 4, 5);
    final timeTo = DateTime.utc(2026, 2, 3, 4, 5, 6);

    await apiClient.getCdrHistory('token', timeFrom: timeFrom, timeTo: timeTo, page: 3, limit: 50);

    expect(captured.method, equalsIgnoringCase('GET'));
    expect(captured.url.path, '/api/v1/user/history');
    expect(captured.url.queryParameters, {
      'time_from': timeFrom.toIso8601String(),
      'time_to': timeTo.toIso8601String(),
      'page': '3',
      'items_per_page': '50',
    });
    expect(captured.headers['Authorization'], 'Bearer token');
  });

  group('clearCdrHistory', () {
    test('a backend without the route reports it as not supported', () {
      // An older backend has no such route and answers a bare 404; the caller
      // has to tell that apart from a clear that failed.
      final httpClient = MockClient((request) async => Response('', 404, request: request));
      final apiClient = WebtritApiClient.inner(Uri.https('core.webtrit.com'), '', httpClient: httpClient);

      expect(apiClient.clearCdrHistory('token'), throwsA(isA<EndpointNotSupportedException>()));
    });
  });
}
