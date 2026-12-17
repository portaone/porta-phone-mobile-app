import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/mappers/api/otp_provisional_mapper.dart';

class _Mapper with OtpProvisionalApiMapper {}

void main() {
  final mapper = _Mapper();

  // The screens show the sender as an email address, so only an email's sender is kept: for
  // another channel the adapter may name a phone number there.
  test('keeps the sender of an email and drops it for any other channel', () {
    for (final (apiChannel, expected) in [
      (api.OtpNotificationType.email, 'pbx@example.com'),
      (api.OtpNotificationType.sms, null),
      (null, null),
    ]) {
      final otp = mapper.otpProvisionalFromApi(
        api.SessionOtpProvisional(otpId: 'otp-1', notificationType: apiChannel, fromEmail: 'pbx@example.com'),
      );

      expect(otp.fromEmail, expected, reason: '${apiChannel?.name}');
    }
  });
}
