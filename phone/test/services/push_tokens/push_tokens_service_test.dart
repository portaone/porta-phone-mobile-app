// The service keeps the FCM token APIs firebase_messaging 17 deprecates; the tests stub them.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:api/api.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/services/services.dart';

class _MockFirebaseMessaging extends Mock implements FirebaseMessaging {}

class _MockCallkeep extends Mock implements Callkeep {}

class _MockPushEnvironment extends Mock implements PushEnvironment {}

/// What one session's Core was sent.
class _Core {
  final uploads = <(AppPushTokenType, String)>[];

  Future<void> upload(AppPushTokenType type, String value) async => uploads.add((type, value));
}

void main() {
  late _MockFirebaseMessaging firebaseMessaging;
  late _MockCallkeep callkeep;
  late _MockPushEnvironment pushEnvironment;
  late StreamController<String> tokenRefresh;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    firebaseMessaging = _MockFirebaseMessaging();
    callkeep = _MockCallkeep();
    pushEnvironment = _MockPushEnvironment();
    tokenRefresh = StreamController<String>.broadcast();

    when(() => callkeep.setPushRegistryDelegate(any())).thenReturn(null);
    when(() => firebaseMessaging.onTokenRefresh).thenAnswer((_) => tokenRefresh.stream);
    when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.success);
    when(() => firebaseMessaging.deleteToken()).thenAnswer((_) async {});
    when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => 'fcm-1');
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await tokenRefresh.close();
  });

  PushTokensServiceImpl build() {
    final service = PushTokensServiceImpl(
      callkeep: callkeep,
      pushEnvironment: pushEnvironment,
      firebaseMessaging: firebaseMessaging,
    );
    addTearDown(service.dispose);
    return service;
  }

  test('a bound session gets the FCM token and the state says registered', () async {
    final service = build();
    final core = _Core();

    service.bind(core.upload);
    await pumpEventQueue();

    expect(core.uploads, [(AppPushTokenType.fcm, 'fcm-1')]);
    expect(service.state.pushToken, 'fcm-1');
    expect(service.fcmToken, 'fcm-1');
  });

  test('a token the session already sent is not sent again', () async {
    final service = build();
    final core = _Core();
    service.bind(core.upload);
    // Firebase announces a token it has just handed out through getToken.
    tokenRefresh.add('fcm-1');
    await pumpEventQueue();
    tokenRefresh.add('fcm-1');
    await pumpEventQueue();

    expect(core.uploads, [(AppPushTokenType.fcm, 'fcm-1')]);
  });

  test('a changed token is sent again, and every session gets the token once', () async {
    final service = build();
    final first = _Core();
    final session = service.bind(first.upload);
    await pumpEventQueue();
    tokenRefresh.add('fcm-2');
    await pumpEventQueue();
    expect(first.uploads, [(AppPushTokenType.fcm, 'fcm-1'), (AppPushTokenType.fcm, 'fcm-2')]);
    await session.end();

    when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => 'fcm-2');
    final second = _Core();
    service.bind(second.upload);
    await pumpEventQueue();
    expect(second.uploads, [(AppPushTokenType.fcm, 'fcm-2')]);
  });

  test('a token refreshed while no session is bound goes to the next session', () async {
    final service = build();
    final first = _Core();
    final session = service.bind(first.upload);
    await pumpEventQueue();
    await session.end();

    // The next session asks Firebase again; the cached token is what it gets.
    when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => 'fcm-2');
    tokenRefresh.add('fcm-2');
    await pumpEventQueue();
    expect(first.uploads, [(AppPushTokenType.fcm, 'fcm-1')], reason: 'the ended session is sent nothing');

    final second = _Core();
    service.bind(second.upload);
    await pumpEventQueue();
    expect(second.uploads.last, (AppPushTokenType.fcm, 'fcm-2'));
  });

  test('a VoIP token delivered before any session is sent to the first one bound', () async {
    final service = build();
    service.bind((_, _) async {});
    await pumpEventQueue();
    // The system delivers the token to the registered delegate whenever it likes.
    service.didUpdatePushTokenForPushTypeVoIP('voip-1');
    await pumpEventQueue();

    final core = _Core();
    service.bind(core.upload);
    await pumpEventQueue();
    expect(core.uploads, contains((AppPushTokenType.apkvoip, 'voip-1')));
  });

  test('a VoIP token the system invalidated is not sent to the next session', () async {
    final service = build();
    service.bind((_, _) async {});
    service.didUpdatePushTokenForPushTypeVoIP('voip-1');
    service.didUpdatePushTokenForPushTypeVoIP(null);
    await pumpEventQueue();

    final core = _Core();
    service.bind(core.upload);
    await pumpEventQueue();
    expect(core.uploads.where((u) => u.$1 == AppPushTokenType.apkvoip), isEmpty);
  });

  test('an upload that ends after its session ended does not mark the next session registered', () async {
    final service = build();
    final gate = Completer<void>();
    final session = service.bind((_, _) => gate.future);
    await pumpEventQueue();
    await session.end();

    final next = service.bind((_, _) => Completer<void>().future);
    gate.complete();
    await pumpEventQueue();

    expect(service.state.isRegistered, isFalse);
    await next.end();
  });

  test('ending a session another one has replaced leaves the new one bound', () async {
    final service = build();
    final old = service.bind((_, _) async {});
    final core = _Core();
    service.bind(core.upload);
    await old.end();

    tokenRefresh.add('fcm-3');
    await pumpEventQueue();
    expect(core.uploads, contains((AppPushTokenType.fcm, 'fcm-3')));
  });

  test('a push service found usable again asks for the token given up on at bind', () async {
    when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.missing);
    final service = build();
    final core = _Core();
    service.bind(core.upload);
    await pumpEventQueue();
    expect(service.state.isServiceUnavailable, isTrue);
    expect(core.uploads, isEmpty);
    verifyNever(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey')));

    when(() => pushEnvironment.getAvailability()).thenAnswer((_) async => PushSystemAvailability.success);
    expect(await service.refreshAvailability(), PushSystemAvailability.success);
    await pumpEventQueue();

    expect(core.uploads, [(AppPushTokenType.fcm, 'fcm-1')]);
    expect(service.state.isServiceUnavailable, isFalse);
  });

  test('a refresh that finds the service usable as before asks for no second token', () async {
    final service = build();
    service.bind((_, _) async {});
    await pumpEventQueue();

    await service.refreshAvailability();
    await pumpEventQueue();

    verify(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).called(1);
  });

  test('a token that arrives after dispose changes nothing and throws nothing', () async {
    final asked = Completer<String?>();
    when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) => asked.future);
    final service = build();
    final core = _Core();
    service.bind(core.upload);
    await pumpEventQueue();
    await service.dispose();

    asked.complete('fcm-late');
    await pumpEventQueue();

    expect(core.uploads, isEmpty);
    expect(service.state.isRegistered, isFalse);
  });

  test('a refresh after dispose breaks nothing', () async {
    final service = build();
    await service.dispose();

    expect(await service.refreshAvailability(), PushSystemAvailability.success);
  });

  group('sign-out', () {
    // Firebase caches the token: until deleteToken completes, getToken answers
    // with the token being deleted.
    late String cached;
    late Completer<void> deletion;

    setUp(() {
      cached = 'fcm-old';
      deletion = Completer<void>();
      when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey'))).thenAnswer((_) async => cached);
      when(() => firebaseMessaging.deleteToken()).thenAnswer((_) async {
        await deletion.future;
        cached = 'fcm-new';
      });
    });

    test('ending a session deletes nothing: a remount keeps the token', () async {
      final service = build();
      final session = service.bind((_, _) async {});
      await pumpEventQueue();
      await session.end();

      verifyNever(() => firebaseMessaging.deleteToken());
    });

    test('a session bound while the token is being deleted registers the new token', () async {
      final service = build();
      final first = service.bind((_, _) async {});
      await pumpEventQueue();
      await first.end();

      final deleting = service.deleteFcmToken();
      final core = _Core();
      service.bind(core.upload);
      await pumpEventQueue();
      expect(core.uploads, isEmpty, reason: 'the token is asked for only after the deletion');

      deletion.complete();
      await deleting;
      await pumpEventQueue();
      expect(core.uploads, [(AppPushTokenType.fcm, 'fcm-new')]);
    });

    test('a sign-out forgets the FCM token it deletes', () async {
      final service = build();
      final session = service.bind((_, _) async {});
      await pumpEventQueue();
      expect(service.fcmToken, 'fcm-old');
      await session.end();

      final deleting = service.deleteFcmToken();
      deletion.complete();
      await deleting;

      expect(service.fcmToken, isNull);
    });

    test('a sign-out with no session ever bound leaves Firebase alone', () async {
      final service = build();
      await service.deleteFcmToken();

      verifyNever(() => firebaseMessaging.deleteToken());
    });
  });

  group('on iOS', () {
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(() => firebaseMessaging.getAPNSToken()).thenAnswer((_) async => 'apns-1');
    });

    test('a bound session gets the FCM token and the APNs token', () async {
      final service = build();
      final core = _Core();

      service.bind(core.upload);
      await pumpEventQueue();

      expect(core.uploads, containsAll([(AppPushTokenType.fcm, 'fcm-1'), (AppPushTokenType.apns, 'apns-1')]));
    });

    test('a failed APNs token replaces the token and keeps what is known of the push service', () async {
      when(() => firebaseMessaging.getToken(vapidKey: any(named: 'vapidKey')))
          .thenAnswer((_) => Completer<String?>().future);
      when(() => firebaseMessaging.getAPNSToken()).thenThrow(Exception('no APNS token'));
      final service = build();

      service.bind((_, _) async {});
      await pumpEventQueue();

      expect(service.state.registrationError, contains('no APNS token'));
      expect(service.state.availability, PushSystemAvailability.success);
    });

    test('an APNs token that arrives after the session ended is sent nowhere', () async {
      final asked = Completer<String?>();
      when(() => firebaseMessaging.getAPNSToken()).thenAnswer((_) => asked.future);
      final service = build();
      final core = _Core();
      final session = service.bind(core.upload);
      await pumpEventQueue();
      await session.end();

      asked.complete('apns-late');
      await pumpEventQueue();

      expect(core.uploads, isNot(contains((AppPushTokenType.apns, 'apns-late'))));
      expect(service.state.isRegistered, isFalse);
    });
  });

  test('a held token is registered; without one a failure is the error; unavailable only on a final answer', () {
    for (final (name, state, registered, error) in <(String, PushTokensState, bool, String?)>[
      ('held token', const PushTokensState(pushToken: 'token', errorMessage: 'an old failure'), true, null),
      ('reported failure', PushTokensState.uploadFailure('no APNS token'), false, 'no APNS token'),
      ('still awaited', PushTokensState.initial(), false, null),
    ]) {
      expect(state.isRegistered, registered, reason: name);
      expect(state.registrationError, error, reason: name);
    }
    expect(PushTokensState.initial().isServiceUnavailable, isFalse, reason: 'not asked yet is not unavailable');

    for (final availability in PushSystemAvailability.values) {
      final terminal = const [
        PushSystemAvailability.missing,
        PushSystemAvailability.disabled,
        PushSystemAvailability.invalid,
        PushSystemAvailability.updateRequired,
        PushSystemAvailability.notAvailable,
      ].contains(availability);
      expect(PushTokensState(availability: availability).isServiceUnavailable, terminal, reason: '$availability');
    }
  });
}
