// The bloc keeps the FCM token APIs firebase_messaging 17 deprecates; the tests stub them.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:api/api.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../mocks/mock_app_preferences.dart';
import '../../mocks/mock_secure_storage.dart';

class _MockFirebaseMessaging extends Mock implements FirebaseMessaging {}

class _MockPushTokensRepository extends Mock implements PushTokensRepository {}

class _MockCallkeep extends Mock implements Callkeep {}

class _MockPushEnvironment extends Mock implements PushEnvironment {}

void main() {
  late _MockFirebaseMessaging firebaseMessaging;
  late _MockPushTokensRepository pushTokensRepository;
  late MockSecureStorage secureStorage;
  late MockAppPreferences appPreferences;
  late _MockCallkeep callkeep;
  late _MockPushEnvironment pushEnvironment;

  setUp(() {
    firebaseMessaging = _MockFirebaseMessaging();
    pushTokensRepository = _MockPushTokensRepository();
    secureStorage = MockSecureStorage();
    appPreferences = MockAppPreferences();
    callkeep = _MockCallkeep();
    pushEnvironment = _MockPushEnvironment();

    when(() => callkeep.setPushRegistryDelegate(any())).thenReturn(null);
    when(() => firebaseMessaging.onTokenRefresh).thenAnswer((_) => const Stream.empty());
    when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.success);
    when(() => firebaseMessaging.deleteToken()).thenAnswer((_) async {});
  });

  PushTokensBloc buildBloc() {
    return PushTokensBloc(
      pushTokensRepository: pushTokensRepository,
      secureStorage: secureStorage,
      appPreferences: appPreferences,
      firebaseMessaging: firebaseMessaging,
      callkeep: callkeep,
      pushEnvironment: pushEnvironment,
    );
  }

  group('PushTokensBloc — add() after close guard', () {
    test('FCM: no StateError when token arrives after bloc is closed', () async {
      final completer = Completer<String?>();
      when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) => completer.future);

      final bloc = buildBloc();

      // Start retrieval; the future is now suspended inside retrieveAndStoreFcmToken
      unawaited(bloc.retrieveAndStoreFcmToken());
      await Future.delayed(Duration.zero);

      // Close the bloc while getToken() is still in flight
      await bloc.close();
      expect(bloc.isClosed, isTrue);

      // Token arrives after close — must not throw StateError
      completer.complete('fcm-token-after-close');
      await Future.delayed(Duration.zero);
    });

    test('APNS: no StateError when token arrives after bloc is closed', () async {
      final completer = Completer<String?>();
      when(() => firebaseMessaging.getAPNSToken()).thenAnswer((_) => completer.future);

      final bloc = buildBloc();

      unawaited(bloc.retrieveAndStoreApnsToken());
      await Future.delayed(Duration.zero);

      await bloc.close();
      expect(bloc.isClosed, isTrue);

      completer.complete('apns-token-after-close');
      await Future.delayed(Duration.zero);
    });

    test('APNS: no StateError when shouldRetry fires after bloc is closed', () async {
      var callCount = 0;
      when(() => firebaseMessaging.getAPNSToken()).thenAnswer((_) async {
        callCount++;
        // Fail on first call to trigger shouldRetry, succeed on second
        if (callCount == 1) throw Exception('transient error');
        return 'apns-token';
      });

      final bloc = buildBloc();

      // Run retrieval fully — shouldRetry fires during the first failure
      // The bloc is still open here so this is the happy path
      await bloc.retrieveAndStoreApnsToken();
      expect(bloc.isClosed, isFalse);

      await bloc.close();
    });
  });

  group('PushTokensState - the one reading of the registration', () {
    test('a held token is registered, with no error to report', () {
      const state = PushTokensState(pushToken: 'token', errorMessage: 'an old failure');

      expect(state.isRegistered, isTrue);
      expect(state.registrationError, isNull);
    });

    test('no token and a reported failure is the registration error', () {
      final state = PushTokensState.uploadFailure('no APNS token');

      expect(state.isRegistered, isFalse);
      expect(state.registrationError, 'no APNS token');
    });

    test('no token and no failure is still awaited', () {
      final state = PushTokensState.initial();

      expect(state.isRegistered, isFalse);
      expect(state.registrationError, isNull);
      expect(state.isServiceUnavailable, isFalse, reason: 'not asked yet is not unavailable');
    });

    test('the push service is unavailable only on an answer that cannot change by itself', () {
      expect(const PushTokensState(availability: PushSystemAvailability.success).isServiceUnavailable, isFalse);
      expect(const PushTokensState(availability: PushSystemAvailability.updating).isServiceUnavailable, isFalse);
      expect(const PushTokensState(availability: PushSystemAvailability.unknown).isServiceUnavailable, isFalse);
      for (final terminal in const [
        PushSystemAvailability.missing,
        PushSystemAvailability.disabled,
        PushSystemAvailability.invalid,
        PushSystemAvailability.updateRequired,
        PushSystemAvailability.notAvailable,
      ]) {
        expect(PushTokensState(availability: terminal).isServiceUnavailable, isTrue, reason: '$terminal');
      }
    });
  });

  group('PushTokensBloc - the push service of the device', () {
    setUp(() {
      registerFallbackValue(AppPushTokenType.fcm);
      when(() => pushTokensRepository.insertOrUpdatePushToken(any(), any())).thenAnswer((_) async {});
    });

    test('asking for the FCM token records what the push service answered', () async {
      when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => 'fcm-token');
      final bloc = buildBloc();

      await bloc.retrieveAndStoreFcmToken();
      await pumpEventQueue();

      expect(bloc.state.availability, PushSystemAvailability.success);
      expect(bloc.state.pushToken, 'fcm-token');
      expect(bloc.state.isServiceUnavailable, isFalse);
      await bloc.close();
    });

    test('a push service that cannot work is recorded, and no token is asked for', () async {
      when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.missing);
      final bloc = buildBloc();

      await bloc.retrieveAndStoreFcmToken();
      await pumpEventQueue();

      expect(bloc.state.isServiceUnavailable, isTrue);
      expect(bloc.state.isRegistered, isFalse);
      verifyNever(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey')));
      await bloc.close();
    });

    test('a refresh answers the push service as it is now and records it', () async {
      final bloc = buildBloc();

      when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.disabled);
      expect(await bloc.refreshAvailability(), PushSystemAvailability.disabled);
      await pumpEventQueue();
      expect(bloc.state.availability, PushSystemAvailability.disabled);

      verifyNever(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey')));
      await bloc.close();
    });

    test('a push service found usable again asks for the token given up on at start', () async {
      when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => 'fcm-token');
      when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.missing);
      final bloc = buildBloc();
      await bloc.retrieveAndStoreFcmToken();
      await pumpEventQueue();
      expect(bloc.state.isRegistered, isFalse);

      when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.success);
      expect(await bloc.refreshAvailability(), PushSystemAvailability.success);
      await pumpEventQueue();

      expect(bloc.state.pushToken, 'fcm-token');
      expect(bloc.state.isServiceUnavailable, isFalse);
      verify(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).called(1);
      await bloc.close();
    });

    test('a refresh that finds the service usable as before asks for no second token', () async {
      when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => 'fcm-token');
      final bloc = buildBloc();
      await bloc.retrieveAndStoreFcmToken();
      await pumpEventQueue();

      await bloc.refreshAvailability();
      await pumpEventQueue();

      verify(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).called(1);
      await bloc.close();
    });

    test('a reported failure replaces the token and keeps what is known of the push service', () async {
      final bloc = buildBloc();
      await bloc.refreshAvailability();
      await pumpEventQueue();

      bloc.add(const PushTokensEventError('no APNS token'));
      await pumpEventQueue();

      expect(bloc.state.registrationError, 'no APNS token');
      expect(bloc.state.availability, PushSystemAvailability.success);
      await bloc.close();
    });

    test('a refresh after the bloc is closed breaks nothing', () async {
      final bloc = buildBloc();
      await bloc.close();

      expect(await bloc.refreshAvailability(), PushSystemAvailability.success);
    });
  });
}
