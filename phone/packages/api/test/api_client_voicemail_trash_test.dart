import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

// The trash lives entirely in the request line: which folder is listed, and
// whether a delete is the reversible one.
void main() {
  const authority = 'demo.webtrit.com';
  const token = 'token_1';

  WebtritApiClient clientCapturing(void Function(Request request) onRequest) {
    Future<Response> handler(Request request) async {
      onRequest(request);
      final body = request.url.path.endsWith('/user/voicemails') ? '{"has_new_messages": false, "items": []}' : '{}';
      return Response(body, 200, request: request, headers: const {'content-type': 'application/json'});
    }

    return WebtritApiClient.inner(Uri.https(authority), '', httpClient: MockClient(handler));
  }

  test('the trash is listed by name, the inbox names no folder', () async {
    final cases = <VoicemailFolder?, String?>{null: null, VoicemailFolder.inbox: null, VoicemailFolder.trash: 'trash'};

    for (final MapEntry(key: folder, value: named) in cases.entries) {
      late Request captured;
      final apiClient = clientCapturing((request) => captured = request);

      await (folder == null
          ? apiClient.getUserVoicemailList(token)
          : apiClient.getUserVoicemailList(token, folder: folder));

      expect(captured.url.queryParameters['folder'], named, reason: '$folder');
      expect(captured.url.queryParameters.containsKey('folder'), named != null, reason: '$folder');
    }
  });

  test('a move to the trash asks for the trash by name, a permanent delete says nothing at all', () async {
    // A delete that says nothing is the permanent one, so the trash is what
    // has to be asked for. Saying the word is what keeps the message
    // reachable. There is no parameter for a permanent delete: a backend
    // refuses `permanent=true` as an unexpected field.
    final cases = <bool, Map<String, String>>{
      false: {'trash': 'true'},
      true: {},
    };

    for (final MapEntry(key: permanent, value: query) in cases.entries) {
      late Request captured;
      final apiClient = clientCapturing((request) => captured = request);

      await apiClient.deleteUserVoicemail(token, 'vm-1', permanent: permanent);

      expect(captured.url.path, endsWith('/user/voicemails/vm-1'));
      expect(captured.url.queryParameters, query, reason: 'permanent: $permanent');
    }
  });
}
