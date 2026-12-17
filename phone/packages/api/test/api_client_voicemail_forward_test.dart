import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

// Forwarding is the one call that writes into somebody else's mailbox, so how
// it reads a refusal matters more than usual.
void main() {
  const authority = 'demo.webtrit.com';
  const token = 'token_1';

  WebtritApiClient clientAnswering(Response Function(Request request) respond) {
    return WebtritApiClient.inner(
      Uri.https(authority),
      '',
      httpClient: MockClient((request) async => respond(request)),
    );
  }

  Response refused(Request request, int status, String code) => Response(
    jsonEncode({'code': code, 'message': code}),
    status,
    request: request,
    headers: const {'content-type': 'application/json'},
  );

  test('each refusal of a forward is told apart from anything else', () async {
    final cases = <(int, String), Matcher>{
      // An unknown recipient.
      (404, 'recipient_not_found'): isA<VoicemailForwardRecipientNotFoundException>(),
      // A recording too large to copy.
      (413, 'attachment_too_large'): isA<VoicemailForwardAttachmentTooLargeException>(),
      // A recipient who can hold no more.
      (422, 'recipient_forward_limit_reached'): isA<VoicemailForwardLimitReachedException>(),
    };

    for (final MapEntry(key: (status, code), value: matcher) in cases.entries) {
      final apiClient = clientAnswering((request) => refused(request, status, code));

      await expectLater(
        apiClient.forwardUserVoicemail(token, 'vm-1', toUserId: '123009', idempotencyKey: 'key-1'),
        throwsA(matcher),
        reason: code,
      );
    }
  });
}
