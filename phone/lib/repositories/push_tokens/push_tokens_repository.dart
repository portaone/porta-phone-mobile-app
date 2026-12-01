import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:api/api.dart';

/// Core cannot send a test push: the request is not there (an older Core).
class PushTestUnsupported implements Exception {
  const PushTestUnsupported();

  @override
  String toString() => 'PushTestUnsupported';
}

/// Core holds no push token of this app, so it has nowhere to send a push -
/// the test one or a call's.
class PushTestTokenMissing implements Exception {
  const PushTestTokenMissing();

  @override
  String toString() => 'PushTestTokenMissing';
}

class PushTokensRepository {
  PushTokensRepository({required WebtritApiClient webtritApiClient, required String token})
    : _webtritApiClient = webtritApiClient,
      _token = token;

  final WebtritApiClient _webtritApiClient;
  final String _token;

  Future<void> insertOrUpdatePushToken(AppPushTokenType type, String value) async {
    // If you launch the app in debug mode, then you definetely want to use dev environment for push tokens
    // Alternatively you can use ios entitlements from native part, but use kDebugMode is just simpler and cover 99% dev cases
    //
    // fcm on ios handles dev/prod automatically, so we don't need to worry about that
    final env = switch ((type, kDebugMode)) {
      (AppPushTokenType.apkvoip, true) => AppPushTokenEnv.dev,
      (AppPushTokenType.apkvoip, false) => AppPushTokenEnv.prod,
      (AppPushTokenType.apns, true) => AppPushTokenEnv.dev,
      (AppPushTokenType.apns, false) => AppPushTokenEnv.prod,
      _ => null,
    };

    var appPushToken = AppPushToken(type: type, value: value, env: env);

    return await _webtritApiClient.createAppPushToken(_token, appPushToken);
  }

  /// Asks Core to send an invisible test push to the push token of this app
  /// (`POST /app/push-tokens/test`): data only, carrying [nonce] under the
  /// `push_test_id` key, sent whatever the state of the signaling session.
  ///
  /// Completes when Core handed the push over, not when it arrived. Throws
  /// [PushTestUnsupported] for a Core without the endpoint and
  /// [PushTestTokenMissing] when Core holds no push token of this app; any
  /// other failure (Core or the push service refusing, no answer) is thrown as
  /// it came and says nothing about delivery.
  Future<void> requestTestPush(String nonce) async {
    try {
      await _webtritApiClient.createAppPushTest(_token, nonce);
    } on EndpointNotSupportedException {
      throw const PushTestUnsupported();
    } on RequestFailure catch (e) {
      if (e.error?.code == _pushTokenNotFoundCode) throw const PushTestTokenMissing();
      rethrow;
    }
  }

  static const _pushTokenNotFoundCode = 'push_token_not_found';
}
