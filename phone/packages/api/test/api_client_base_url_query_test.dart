import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

// A deployment may be configured with a base URL that carries a query of its
// own. It has to survive every call, including the ones that add parameters.
void main() {
  WebtritApiClient clientCapturing(Uri baseUrl, void Function(Request request) onRequest) {
    Future<Response> handler(Request request) async {
      onRequest(request);
      return Response(
        '{"has_new_messages": false, "items": []}',
        200,
        request: request,
        headers: const {'content-type': 'application/json'},
      );
    }

    return WebtritApiClient.inner(baseUrl, '', httpClient: MockClient(handler));
  }

  test('a query the base URL carries survives every call, and a plain base URL produces none', () async {
    final withQuery = Uri.https('demo.webtrit.com', '/', {'apikey': 'abc'});
    final cases = <String, (Uri, VoicemailFolder?, Map<String, String>)>{
      'a call that adds nothing keeps what the base URL carries': (withQuery, null, {'apikey': 'abc'}),
      'a call that adds a parameter keeps it too': (
        withQuery,
        VoicemailFolder.trash,
        {'apikey': 'abc', 'folder': 'trash'},
      ),
      'a plain base URL still produces no query at all': (Uri.https('demo.webtrit.com'), null, {}),
    };

    for (final MapEntry(key: description, value: (baseUrl, folder, query)) in cases.entries) {
      late Request captured;
      final apiClient = clientCapturing(baseUrl, (request) => captured = request);

      await (folder == null
          ? apiClient.getUserVoicemailList('token')
          : apiClient.getUserVoicemailList('token', folder: folder));

      expect(captured.url.queryParameters, query, reason: description);
      expect(captured.url.hasQuery, query.isNotEmpty, reason: description);
    }
  });
}
