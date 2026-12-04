import 'package:equatable/equatable.dart';

/// How a one-time sign-in code was sent to the user.
enum OtpDeliveryChannel { email, sms }

/// A one-time code the backend has sent and is waiting for the user to enter.
class OtpProvisional extends Equatable {
  const OtpProvisional({required this.otpId, this.deliveryChannel, this.fromEmail, this.tenantId});

  /// Names the code when it is verified.
  final String otpId;

  /// How the code went. Null when the backend did not say, or named a channel this app does
  /// not know: servers sent codes only by email before they said which.
  final OtpDeliveryChannel? deliveryChannel;

  /// The address an email code comes from, when the backend knows it.
  final String? fromEmail;

  /// The tenant the backend keeps the code under, when it says.
  final String? tenantId;

  @override
  List<Object?> get props => [otpId, deliveryChannel, fromEmail, tenantId];
}
