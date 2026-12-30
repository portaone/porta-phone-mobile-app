import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/push_notification/push_notifications.dart';

RemoteMessage _callPush({Object? offeredAt}) => RemoteMessage(
  messageId: 'push-id',
  data: {'callId': 'call', 'handleValue': '100', 'displayName': 'Alice', 'hasVideo': 'false', 'offeredAt': ?offeredAt},
);

/// The push of an incoming call names the offer it announces, as the server's incoming call
/// event of the same offer does: a push that arrives after the call ended over the socket is
/// told from a new offer of the same call id by that name.
void main() {
  test('a call push carries the identity the server gave the offer', () {
    final push = AppRemotePush.fromFCM(_callPush(offeredAt: '1795000000000'));

    expect(push, isA<PendingCallPush>());
    expect((push as PendingCallPush).offerId, 1795000000000);
    expect(push.call.id, 'call');
  });

  test('a call push from a server that does not name the offer has no identity', () {
    final push = AppRemotePush.fromFCM(_callPush()) as PendingCallPush;

    expect(push.offerId, isNull);
  });

  test('a value that is not a number is no identity, and the push is still a call', () {
    final push = AppRemotePush.fromFCM(_callPush(offeredAt: 'soon')) as PendingCallPush;

    expect(push.offerId, isNull);
    expect(push.call.id, 'call');
  });
}
