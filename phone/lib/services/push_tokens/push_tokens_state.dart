import 'package:flutter/foundation.dart';

import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:webtrit_phone/data/data.dart';

part 'push_tokens_state.freezed.dart';

/// What is known about the app's registration for pushes: the one place the
/// rest of the app reads it from ([isRegistered], [registrationError],
/// [isServiceUnavailable]).
// DiagnosticableTreeMixin counts as a custom toString to freezed 4; ask for its own.
@Freezed(toStringOverride: true)
class PushTokensState with DiagnosticableTreeMixin, _$PushTokensState {
  const PushTokensState({this.pushToken, this.errorMessage, this.availability});

  final String? errorMessage;

  final String? pushToken;

  /// The push service of the device (Google Play services on Android) as last
  /// asked; null until asked the first time.
  final PushSystemAvailability? availability;

  factory PushTokensState.initial() => const PushTokensState();

  factory PushTokensState.uploadFailure(String? errorMessage) => PushTokensState(errorMessage: errorMessage);

  /// A push token was obtained and stored on the server.
  bool get isRegistered => pushToken != null;

  /// Why there is no push token, where a reason was reported; null while one
  /// is held or still awaited.
  String? get registrationError => isRegistered ? null : errorMessage;

  /// The push service cannot work on this device as it is (missing, disabled,
  /// outdated): no token will come until that changes.
  bool get isServiceUnavailable => availability?.isTerminal ?? false;
}
