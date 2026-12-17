import 'package:test/test.dart';

import 'package:api/api.dart';

// Core answers otp-create with `delivery_channel` and `delivery_from`, which the verify
// screen words its text by. A channel this build does not know must not fail the sign-in:
// the code has already been sent.
void main() {
  SessionResult decode(Map<String, Object?> json) => SessionResult.fromJson({'otp_id': 'otp-1', ...json});

  test('reads a channel it does not know as none', () {
    final result = decode({'delivery_channel': 'call', 'delivery_from': '+15550100'}) as SessionOtpProvisional;

    expect(result.notificationType, isNull);
  });
}
