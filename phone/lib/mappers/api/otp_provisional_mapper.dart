import 'package:api/api.dart' as api;

import 'package:webtrit_phone/models/models.dart';

mixin OtpProvisionalApiMapper {
  OtpProvisional otpProvisionalFromApi(api.SessionOtpProvisional otp) {
    return OtpProvisional(
      otpId: otp.otpId,
      deliveryChannel: switch (otp.notificationType) {
        api.OtpNotificationType.email => OtpDeliveryChannel.email,
        api.OtpNotificationType.sms => OtpDeliveryChannel.sms,
        null => null,
      },
      // Only an email's sender is an address; for another channel it may be a phone number.
      fromEmail: otp.notificationType == api.OtpNotificationType.email ? otp.fromEmail : null,
      tenantId: otp.tenantId,
    );
  }

  api.SessionOtpProvisional otpProvisionalToApi(OtpProvisional otp) {
    return api.SessionOtpProvisional(
      otpId: otp.otpId,
      notificationType: switch (otp.deliveryChannel) {
        OtpDeliveryChannel.email => api.OtpNotificationType.email,
        OtpDeliveryChannel.sms => api.OtpNotificationType.sms,
        null => null,
      },
      fromEmail: otp.fromEmail,
      tenantId: otp.tenantId,
    );
  }
}
