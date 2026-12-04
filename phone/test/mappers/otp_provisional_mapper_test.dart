import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/mappers/api/otp_provisional_mapper.dart';
import 'package:webtrit_phone/models/models.dart';

class _Mapper with OtpProvisionalApiMapper {}

void main() {
  final mapper = _Mapper();

  // The code screens word their text by the channel, and verifying the code sends the same
  // answer back, so every channel has to survive the trip both ways.
  for (final (apiChannel, channel) in [
    (api.OtpNotificationType.email, OtpDeliveryChannel.email),
    (api.OtpNotificationType.sms, OtpDeliveryChannel.sms),
    (null, null),
  ]) {
    test('carries the channel ${channel?.name ?? 'none'} both ways', () {
      final fromApi = api.SessionOtpProvisional(otpId: 'otp-1', notificationType: apiChannel, tenantId: 'tenant-1');

      final otp = mapper.otpProvisionalFromApi(fromApi);

      expect(otp, OtpProvisional(otpId: 'otp-1', deliveryChannel: channel, tenantId: 'tenant-1'));
      expect(mapper.otpProvisionalToApi(otp), fromApi);
    });
  }

  // The screens show the sender as an email address, so only an email's sender is kept: for
  // another channel the adapter may name a phone number there.
  test('keeps the sender of an email', () {
    final otp = mapper.otpProvisionalFromApi(
      const api.SessionOtpProvisional(
        otpId: 'otp-1',
        notificationType: api.OtpNotificationType.email,
        fromEmail: 'pbx@example.com',
      ),
    );

    expect(otp.fromEmail, 'pbx@example.com');
  });

  for (final apiChannel in [api.OtpNotificationType.sms, null]) {
    test('drops the sender of ${apiChannel?.name ?? 'an unnamed channel'}', () {
      final otp = mapper.otpProvisionalFromApi(
        api.SessionOtpProvisional(otpId: 'otp-1', notificationType: apiChannel, fromEmail: '+15550100'),
      );

      expect(otp.fromEmail, isNull);
    });
  }
}
