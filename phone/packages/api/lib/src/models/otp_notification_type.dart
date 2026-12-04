import 'package:json_annotation/json_annotation.dart';

/// The channel a one-time sign-in code was sent by, as Core reports it in `delivery_channel`.
@JsonEnum(fieldRename: FieldRename.snake)
enum OtpNotificationType { email, sms }
