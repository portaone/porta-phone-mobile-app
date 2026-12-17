import 'package:flutter_test/flutter_test.dart';
import 'package:webtrit_callkeep_android/src/common/callkeep.pigeon.dart';
import 'package:webtrit_callkeep_android/src/common/converters.dart';
import 'package:webtrit_callkeep_platform_interface/webtrit_callkeep_platform_interface.dart';

/// Every enum converter is an exhaustive switch, so a missing arm does not compile; what a test
/// can catch is a swapped arm. Each enum maps to the value of the same name, so one loop over its
/// values checks every arm.
void main() {
  test(
    'CallkeepOptions.toPigeon carries the iOS options and every Android option, with logFilePath from nativeLogFilePath',
    () {
      const ios = CallkeepIOSOptions(
        localizedName: 'TestApp',
        maximumCallGroups: 2,
        maximumCallsPerCallGroup: 1,
        supportedHandleTypes: {CallkeepHandleType.number},
      );

      final given = const CallkeepOptions(
        ios: ios,
        android: CallkeepAndroidOptions(
          ringtoneSound: 'ring.mp3',
          ringbackSound: 'ringback.mp3',
          incomingCallFullScreen: true,
          nativeLogFilePath: '/data/app_logs_native.log',
          incomingCallWhileRinging: CallkeepIncomingCallWhileRinging.reject,
        ),
      ).toPigeon().android;
      expect(given.ringtoneSound, 'ring.mp3');
      expect(given.ringbackSound, 'ringback.mp3');
      expect(given.incomingCallFullScreen, isTrue);
      expect(given.logFilePath, '/data/app_logs_native.log');
      expect(given.incomingCallWhileRinging, PIncomingCallWhileRinging.reject);

      final defaults = const CallkeepAndroidOptions().toPigeon();
      expect(defaults.ringtoneSound, isNull);
      expect(defaults.ringbackSound, isNull);
      expect(defaults.incomingCallFullScreen, isNull);
      expect(defaults.logFilePath, isNull);
      expect(defaults.incomingCallWhileRinging, PIncomingCallWhileRinging.queue);

      expect(const CallkeepAndroidOptions(incomingCallFullScreen: false).toPigeon().incomingCallFullScreen, isFalse);

      final iosGiven = const CallkeepOptions(ios: ios, android: CallkeepAndroidOptions()).toPigeon().ios;
      expect(iosGiven.localizedName, 'TestApp');
      expect(iosGiven.maximumCallGroups, 2);
      expect(iosGiven.maximumCallsPerCallGroup, 1);
      expect(iosGiven.supportsHandleTypePhoneNumber, isTrue);
      expect(iosGiven.supportsHandleTypeEmailAddress, isFalse);
    },
  );

  test('handle types map by name both ways', () {
    for (final type in PHandleTypeEnum.values) {
      expect(type.toCallkeep().name, type.name);
    }
    for (final type in CallkeepHandleType.values) {
      expect(type.toPigeon().name, type.name);
    }
  });

  test('a handle keeps its type and value both ways', () {
    for (final type in CallkeepHandleType.values) {
      final handle = CallkeepHandle(type: type, value: 'value-${type.name}');
      final pigeon = handle.toPigeon();
      expect(pigeon.type.name, type.name);
      expect(pigeon.value, 'value-${type.name}');
      final back = pigeon.toCallkeep();
      expect(back.type, type);
      expect(back.value, 'value-${type.name}');
    }
  });

  test('incoming call errors map by name', () {
    for (final error in PIncomingCallErrorEnum.values) {
      expect(error.toCallkeep().name, error.name);
    }
  });

  test('call request errors map by name', () {
    for (final error in PCallRequestErrorEnum.values) {
      expect(error.toCallkeep().name, error.name);
    }
  });

  test('end call reasons map by name, missedWhileConnecting and declinedByUser kept distinct', () {
    for (final reason in CallkeepEndCallReason.values) {
      expect(reason.toPigeon().name, reason.name);
    }
  });

  test('special permission statuses map by name', () {
    for (final status in PSpecialPermissionStatusTypeEnum.values) {
      expect(status.toCallkeep().name, status.name);
    }
  });

  test('permissions map by name both ways', () {
    for (final permission in CallkeepPermission.values) {
      expect(permission.toPigeon().name, permission.name);
    }
    for (final permission in PCallkeepPermission.values) {
      expect(permission.toCallkeep().name, permission.name);
    }
  });

  test('battery modes map by name', () {
    for (final mode in PCallkeepAndroidBatteryMode.values) {
      expect(mode.toCallkeep().name, mode.name);
    }
  });

  test('call delivery modes map by name', () {
    for (final mode in PCallkeepAndroidCallDeliveryMode.values) {
      expect(mode.toCallkeep().name, mode.name);
    }
  });

  test('lifecycle events map by name both ways', () {
    // Two loops: a round trip alone misses a swap made the same way in both directions.
    for (final event in CallkeepLifecycleEvent.values) {
      expect(event.toPigeon().name, event.name);
    }
    for (final event in PCallkeepLifecycleEvent.values) {
      expect(event.toCallkeep().name, event.name);
    }
  });

  test('service status carries its lifecycle event both ways', () {
    expect(
      PCallkeepServiceStatus(lifecycleEvent: PCallkeepLifecycleEvent.onResume).toCallkeep().lifecycleEvent,
      CallkeepLifecycleEvent.onResume,
    );
    expect(
      CallkeepServiceStatus(lifecycleEvent: CallkeepLifecycleEvent.onDestroy).toPigeon().lifecycleEvent,
      PCallkeepLifecycleEvent.onDestroy,
    );
  });

  group('PCallkeepIncomingCallDataConverter.toCallkeep()', () {
    test('all fields populated map correctly', () {
      final data = PCallkeepIncomingCallData(
        callId: 'call-42',
        handle: PHandle(type: PHandleTypeEnum.number, value: '555-0100'),
        displayName: 'Alice',
        hasVideo: true,
      );
      final result = data.toCallkeep();
      expect(result.callId, 'call-42');
      expect(result.handle?.type, CallkeepHandleType.number);
      expect(result.handle?.value, '555-0100');
      expect(result.displayName, 'Alice');
      expect(result.hasVideo, true);
    });

    test('null handle stays null', () {
      final data = PCallkeepIncomingCallData(callId: 'call-43', handle: null, displayName: null, hasVideo: false);
      final result = data.toCallkeep();
      expect(result.callId, 'call-43');
      expect(result.handle, isNull);
      expect(result.displayName, isNull);
      expect(result.hasVideo, false);
    });
  });

  test('connection states map by name', () {
    for (final state in PCallkeepConnectionState.values) {
      expect(state.toCallkeep().name, state.name);
    }
  });

  test('disconnect cause types map by name', () {
    for (final type in PCallkeepDisconnectCauseType.values) {
      expect(type.toCallkeep().name, type.name);
    }
  });

  test('a disconnect cause keeps its type and reason, a null reason included', () {
    final withReason = PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.local, reason: 'user action');
    expect(withReason.toCallkeep().type, CallkeepDisconnectCauseType.local);
    expect(withReason.toCallkeep().reason, 'user action');

    final withoutReason = PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.remote, reason: null);
    expect(withoutReason.toCallkeep().type, CallkeepDisconnectCauseType.remote);
    expect(withoutReason.toCallkeep().reason, isNull);
  });

  test('a connection keeps its callId, state and disconnect cause', () {
    final active = PCallkeepConnection(
      callId: 'abc-123',
      state: PCallkeepConnectionState.stateActive,
      disconnectCause: PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.unknown, reason: null),
    ).toCallkeep();
    expect(active.callId, 'abc-123');
    expect(active.state, CallkeepConnectionState.stateActive);
    expect(active.disconnectCause!.type, CallkeepDisconnectCauseType.unknown);
    expect(active.disconnectCause!.reason, isNull);

    final disconnected = PCallkeepConnection(
      callId: 'xyz',
      state: PCallkeepConnectionState.stateDisconnected,
      disconnectCause: PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.local, reason: 'hung up'),
    ).toCallkeep();
    expect(disconnected.callId, 'xyz');
    expect(disconnected.state, CallkeepConnectionState.stateDisconnected);
    expect(disconnected.disconnectCause!.type, CallkeepDisconnectCauseType.local);
    expect(disconnected.disconnectCause!.reason, 'hung up');
  });
}
