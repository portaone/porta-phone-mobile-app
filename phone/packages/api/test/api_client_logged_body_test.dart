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
    return records.map((r) => r.message).singleWhere((m) => m.contains('response with status code'));
  }

  test('a short body is logged whole', () async {
    const body = '{"has_new_messages": false, "items": []}';

    expect(await loggedResponseFor(body), endsWith('response body: $body'));
  });

  test('a long body is cut at the limit, with its full length', () async {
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
