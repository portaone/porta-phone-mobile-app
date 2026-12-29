import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

// A response body goes into the log at FINE, and a contact list runs to tens of
// kilobytes: the log carries its start and its length, not all of it.
void main() {
  const authority = 'demo.webtrit.com';

  late List<LogRecord> records;
  setUp(() {
    records = [];
    Logger.root.level = Level.ALL;
    Logger.root.onRecord.listen(records.add);
  });
  tearDown(Logger.root.clearListeners);

  Future<String> loggedResponseFor(String body) async {
    final apiClient = WebtritApiClient.inner(
      Uri.https(authority),
      '',
      httpClient: MockClient(
        (request) async => Response(body, 200, request: request, headers: const {'content-type': 'application/json'}),
      ),
    );
    await apiClient.getUserVoicemailList('token');
    return records.map((r) => r.message).singleWhere((m) => m.contains('response body'));
  }

  test('the answer to a sign-in is in no record from INFO up', () async {
    const body = '{"token": "session-token-value", "user_id": "1"}';
    final apiClient = WebtritApiClient.inner(
      Uri.https(authority),
      '',
      httpClient: MockClient(
        (request) async => Response(body, 200, request: request, headers: const {'content-type': 'application/json'}),
      ),
    );

    await apiClient.createSessionAutoProvision(
      const SessionAutoProvisionCredential(type: AppType.android, identifier: 'id', configToken: 'config'),
    );

    final reported = records.where((r) => r.level >= Level.INFO).map((r) => r.message);
    expect(reported, contains(contains('POST /api/v1/session/auto-provision response with status code: 200')));
    expect(reported, everyElement(isNot(contains('session-token-value'))));
    expect(records.map((r) => r.message), contains(contains('response body: $body')));
  });

  test('what a caller said is in no record, a refusal to give it is', () async {
    var status = 200;
    var body =
        '{"id": "1", "date": "2026-12-28T10:00:00Z", "seen": false, "size": 100, "type": "voice", '
        '"attachments": [], "transcription": "my door code"}';
    final apiClient = WebtritApiClient.inner(
      Uri.https(authority),
      '',
      httpClient: MockClient(
        (request) async =>
            Response(body, status, request: request, headers: const {'content-type': 'application/json'}),
      ),
    );

    final details = await apiClient.getUserVoicemail('token', '1');

    expect(details.transcription, 'my door code');
    expect([details.duration, details.sender, details.receiver], everyElement(isNull));
    expect(records.map((r) => r.message), contains(contains('/user/voicemails/1 response with status code: 200')));
    expect(records.map((r) => '${r.message} ${r.error}'), everyElement(isNot(contains('door code'))));

    status = 500;
    body = '{"code": "mailbox_down"}';
    await expectLater(
      apiClient.getUserVoicemail('token', '1', options: RequestOptions.withNoRetries()),
      throwsA(isA<RequestFailure>()),
    );
    expect(records.map((r) => r.message), contains(contains('response body: $body')));
  });

  test('a short body is logged whole, a long one is cut at the limit with its full length', () async {
    const short = '{"has_new_messages": false, "items": []}';

    expect(await loggedResponseFor(short), endsWith('response body: $short'));

    records.clear();
    final filler = 'x' * (WebtritApiClient.loggedBodyLimit * 3);
    final body = '{"has_new_messages": false, "items": [], "pad": "$filler"}';

    final line = await loggedResponseFor(body);

    expect(
      line,
      contains('response body: ${body.substring(0, WebtritApiClient.loggedBodyLimit)}... (${body.length} chars)'),
    );
    expect(line, isNot(contains(body.substring(WebtritApiClient.loggedBodyLimit))));
  });
}
