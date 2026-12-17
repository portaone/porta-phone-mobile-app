import 'dart:async';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

void main() {
  const authority = 'demo.webtrit.com';
  const token = 'token_1';

  WebtritApiClient clientAnswering(int statusCode, {String body = ''}) {
    Future<Response> handler(Request request) async {
      return Response(body, statusCode, request: request);
    }

    final httpClient = MockClient(expectAsync1(handler));
    return WebtritApiClient.inner(Uri.https(authority), '', httpClient: httpClient);
  }

  group('optional endpoint declaration', () {
    test('only an optional endpoint reads 501 or a bare 404 as not supported', () async {
      final cases = <String, (Future<Object?> Function(WebtritApiClient), int, String, Matcher)>{
        'optional endpoint on 501': (
          (c) => c.getUserVoicemailList(token),
          501,
          '',
          isA<EndpointNotSupportedException>(),
        ),
        'optional endpoint on 404': (
          (c) => c.getUserVoicemailList(token),
          404,
          '',
          isA<EndpointNotSupportedException>(),
        ),
        'optional endpoint on 501 with a backend code': (
          (c) => c.getUserVoicemailList(token),
          501,
          '{"code": "functionality_not_implemented"}',
          isA<EndpointNotSupportedException>(),
        ),
        'mandatory endpoint on 501': (
          (c) => c.getUserInfo(token),
          501,
          '',
          isA<RequestFailure>().having((e) => e is EndpointNotSupportedException, 'is not typed', isFalse),
        ),
      };

      for (final MapEntry(key: description, value: (call, status, body, matcher)) in cases.entries) {
        await expectLater(call(clientAnswering(status, body: body)), throwsA(matcher), reason: description);
      }
    });

    test('optional endpoint throws UserNotFoundException on 404 with user_not_found', () {
      final apiClient = clientAnswering(404, body: '{"code": "user_not_found"}');

      expect(apiClient.deleteUserInfo(token), throwsA(isA<UserNotFoundException>()));
    });
  });

  group('failure log level', () {
    late List<LogRecord> records;
    late StreamSubscription<LogRecord> subscription;

    setUp(() {
      Logger.root.level = Level.ALL;
      records = [];
      subscription = Logger('WebtritApiClient').onRecord.listen((record) {
        if (record.level > Level.INFO) records.add(record);
      });
    });

    tearDown(() => subscription.cancel());

    test('a client error is logged as warning, a server error as severe, an optional 404 not at all', () async {
      final cases = <String, (Future<Object?> Function(WebtritApiClient), int, List<Level>)>{
        'mandatory 404': ((c) => c.getUserContactList(token), 404, [Level.WARNING]),
        '500': ((c) => c.getUserContactList(token), 500, [Level.SEVERE]),
        'optional 404': ((c) => c.getUserVoicemailList(token), 404, []),
      };

      for (final MapEntry(key: description, value: (call, status, levels)) in cases.entries) {
        records.clear();

        await expectLater(call(clientAnswering(status)), throwsA(isA<RequestFailure>()), reason: description);

        expect(records.map((r) => r.level), levels, reason: description);
      }
    });
  });

  group('test push', () {
    test('a Core without the endpoint is told apart by its type', () {
      expect(clientAnswering(404).createAppPushTest(token, 'n'), throwsA(isA<EndpointNotSupportedException>()));
    });
  });
}
