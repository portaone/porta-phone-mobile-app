import 'package:test/test.dart';

import 'package:api/api.dart';

// Core answers otp-create with `delivery_channel` and `delivery_from`, which the verify
// screen words its text by. A channel this build does not know must not fail the sign-in:
// the code has already been sent.
void main() {
  SessionResult decode(Map<String, Object?> json) => SessionResult.fromJson({'otp_id': 'otp-1', ...json});

  test('reads the email channel and its sender', () {
    expect(
      decode({'delivery_channel': 'email', 'delivery_from': 'pbx@example.com'}),
      const SessionOtpProvisional(
        otpId: 'otp-1',
        notificationType: OtpNotificationType.email,
        fromEmail: 'pbx@example.com',
      ),
    );
  });

  test('reads the sms channel without a sender', () {
    final result = decode({'delivery_channel': 'sms'}) as SessionOtpProvisional;

    expect(result.notificationType, OtpNotificationType.sms);
    expect(result.fromEmail, isNull);
  });

  test('reads a channel it does not know as none', () {
    final result = decode({'delivery_channel': 'call', 'delivery_from': '+15550100'}) as SessionOtpProvisional;

    expect(result.notificationType, isNull);
  });

  test('reads an answer without a channel as none', () {
    final result = decode({}) as SessionOtpProvisional;

    expect(result.notificationType, isNull);
    expect(result.fromEmail, isNull);
  });
}
