import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

// The queue list is what an agent reads their shift off, and two of its fields
// are easy to get wrong in the transport: a null callers_waiting that must not
// arrive as a zero, and a 404 that means two different things depending on
// whether the backend put a code in it.
void main() {
  const authority = 'demo.webtrit.com';
  const token = 'token_1';

  Map<String, dynamic> queueJson({
    String id = '0111',
    String name = 'First line support',
    bool loggedIn = true,
    int agentsTotal = 3,
    int agentsLoggedIn = 2,
    Object? callersWaiting = 3,
  }) => {
    'id': id,
    'name': name,
    'logged_in': loggedIn,
    'agents_total': agentsTotal,
    'agents_logged_in': agentsLoggedIn,
    'callers_waiting': callersWaiting,
  };

  WebtritApiClient clientAnswering(Object? responseJson) {
    Future<Response> handler(Request request) async {
      return Response(
        jsonEncode(responseJson),
        200,
        request: request,
        headers: const {'content-type': 'application/json'},
      );
    }

    return WebtritApiClient.inner(Uri.https(authority), '', httpClient: MockClient(handler));
  }

  group('reading the queues', () {
    test('an unknown callers_waiting stays null instead of becoming zero', () async {
      final apiClient = clientAnswering({
        'items': [queueJson(callersWaiting: null)],
      });

      final response = await apiClient.getUserCallQueues(token);

      expect(response.items.single.callersWaiting, isNull);
    });
  });

  group('refusals', () {
    WebtritApiClient clientFailing(int statusCode, {String body = ''}) {
      Future<Response> handler(Request request) async => Response(body, statusCode, request: request);
      return WebtritApiClient.inner(Uri.https(authority), '', httpClient: MockClient(handler));
    }

    test('a 404 with no code is an absent route, not a missing queue', () {
      final apiClient = clientFailing(404);

      expect(
        apiClient.updateUserCallQueue(token, '0111', loggedIn: true),
        throwsA(isA<EndpointNotSupportedException>()),
      );
    });

    test('a 404 carrying the code is a queue this user is not an agent of', () {
      final apiClient = clientFailing(
        404,
        body: jsonEncode({'code': 'call_queue_not_found', 'message': 'Call queue not found'}),
      );

      expect(apiClient.updateUserCallQueue(token, '0111', loggedIn: true), throwsA(isA<CallQueueNotFoundException>()));
    });
  });
}
