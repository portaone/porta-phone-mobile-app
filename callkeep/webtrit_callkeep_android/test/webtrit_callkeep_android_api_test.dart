import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webtrit_callkeep_android/src/common/callkeep.pigeon.dart';
import 'package:webtrit_callkeep_android/webtrit_callkeep_android.dart';
import 'package:webtrit_callkeep_platform_interface/webtrit_callkeep_platform_interface.dart';

const _prefix = 'dev.flutter.pigeon.webtrit_callkeep_android';
final _codec = PHostApi.pigeonChannelCodec;

void _mockVoid(String channel) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
    channel,
    (message) async => const StandardMessageCodec().encodeMessage([null]),
  );
}

void _mockValue(String channel, Object? value) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
    channel,
    (message) async => const StandardMessageCodec().encodeMessage([value]),
  );
}

void _mockPigeon(String channel, Object? pigeonValue) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
    channel,
    (message) async => _codec.encodeMessage([pigeonValue]),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    WebtritCallkeepAndroid.registerWith();
    _mockVoid('$_prefix.PHostApi.setUp');
    _mockVoid('$_prefix.PHostApi.tearDown');
    _mockVoid('$_prefix.PHostApi.onDelegateSet');
    _mockVoid('$_prefix.PHostApi.onDelegateCleared');
    await WebtritCallkeepPlatform.instance.setUp(
      const CallkeepOptions(
        ios: CallkeepIOSOptions(
          localizedName: 'Test',
          maximumCallGroups: 1,
          maximumCallsPerCallGroup: 1,
          supportedHandleTypes: {CallkeepHandleType.number},
        ),
        android: CallkeepAndroidOptions(),
      ),
    );
  });

  tearDown(() async {
    await WebtritCallkeepPlatform.instance.tearDown();
  });

  // ---------------------------------------------------------------------------
  // PHostApi
  // ---------------------------------------------------------------------------

  group('WebtritCallkeepAndroid - PHostApi', () {
    test('setDelegate tells native the delegate is set, and setDelegate(null) that it is cleared', () async {
      final calls = <String>[];
      for (final name in ['onDelegateSet', 'onDelegateCleared']) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
          '$_prefix.PHostApi.$name',
          (message) async {
            calls.add(name);
            return const StandardMessageCodec().encodeMessage([]);
          },
        );
      }

      WebtritCallkeepPlatform.instance.setDelegate(_NoopDelegate());
      WebtritCallkeepPlatform.instance.setDelegate(null);
      await Future<void>.delayed(Duration.zero);

      expect(calls, ['onDelegateSet', 'onDelegateCleared']);
    });

    test('a method that can fail returns null on success and the native error mapped otherwise', () async {
      const handle = CallkeepHandle(type: CallkeepHandleType.number, value: '555');
      final platform = WebtritCallkeepPlatform.instance;
      final cases = <(String, Future<Object?> Function(), Object, Object)>[
        (
          'reportNewIncomingCall',
          () => platform.reportNewIncomingCall('call-1', handle, 'Alice', false),
          PIncomingCallError(value: PIncomingCallErrorEnum.callRejectedBySystem),
          CallkeepIncomingCallError.callRejectedBySystem,
        ),
        (
          'startCall',
          () => platform.startCall('call-1', handle, null, false, false),
          PCallRequestError(value: PCallRequestErrorEnum.selfManagedPhoneAccountNotRegistered),
          CallkeepCallRequestError.selfManagedPhoneAccountNotRegistered,
        ),
        (
          'answerCall',
          () => platform.answerCall('call-1'),
          PCallRequestError(value: PCallRequestErrorEnum.unknownCallUuid),
          CallkeepCallRequestError.unknownCallUuid,
        ),
        (
          'endCall',
          () => platform.endCall('call-1'),
          PCallRequestError(value: PCallRequestErrorEnum.internal),
          CallkeepCallRequestError.internal,
        ),
        (
          'setHeld',
          () => platform.setHeld('call-1', true),
          PCallRequestError(value: PCallRequestErrorEnum.callIsGrouped),
          CallkeepCallRequestError.callIsGrouped,
        ),
        (
          'setMuted',
          () => platform.setMuted('call-1', true),
          PCallRequestError(value: PCallRequestErrorEnum.unknown),
          CallkeepCallRequestError.unknown,
        ),
        (
          'setCallGroup',
          () => platform.setCallGroup('room', ['call-1', 'call-2']),
          PCallRequestError(value: PCallRequestErrorEnum.callGroupingNotSupported),
          CallkeepCallRequestError.callGroupingNotSupported,
        ),
        (
          'unsetCallGroup',
          () => platform.unsetCallGroup(['call-1']),
          PCallRequestError(value: PCallRequestErrorEnum.maximumCallGroupsReached),
          CallkeepCallRequestError.maximumCallGroupsReached,
        ),
        (
          'setSpeaker',
          () => platform.setSpeaker('call-1', false),
          PCallRequestError(value: PCallRequestErrorEnum.timeout),
          CallkeepCallRequestError.timeout,
        ),
        (
          'sendDTMF',
          () => platform.sendDTMF('call-1', '5'),
          PCallRequestError(value: PCallRequestErrorEnum.unentitled),
          CallkeepCallRequestError.unentitled,
        ),
        (
          'setAudioDevice',
          () => platform.setAudioDevice(
            'call-1',
            CallkeepAudioDevice(type: CallkeepAudioDeviceType.bluetooth, id: 'bt-1', name: 'Headset'),
          ),
          PCallRequestError(value: PCallRequestErrorEnum.callUuidAlreadyExists),
          CallkeepCallRequestError.callUuidAlreadyExists,
        ),
      ];

      for (final (method, call, error, expected) in cases) {
        _mockPigeon('$_prefix.PHostApi.$method', null);
        expect(await call(), isNull, reason: '$method without an error');
        _mockPigeon('$_prefix.PHostApi.$method', error);
        expect(await call(), expected, reason: '$method with an error');
      }
    });

    test('endCall tells native who asks for the end, the app by default', () async {
      final sent = <List<Object?>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
        '$_prefix.PHostApi.endCall',
        (message) async {
          sent.add(_codec.decodeMessage(message) as List<Object?>);
          return _codec.encodeMessage([null]);
        },
      );

      await WebtritCallkeepPlatform.instance.endCall('call-1');
      await WebtritCallkeepPlatform.instance.endCall('call-2', endedBy: CallkeepEndedBy.user);
      await WebtritCallkeepPlatform.instance.endCall('call-3', endedBy: CallkeepEndedBy.system);

      expect(sent, [
        ['call-1', PEndedByEnum.app],
        ['call-2', PEndedByEnum.user],
        ['call-3', PEndedByEnum.system],
      ]);
    });
  });

  // ---------------------------------------------------------------------------
  // PHostPermissionsApi
  // ---------------------------------------------------------------------------

  group('WebtritCallkeepAndroid - PHostPermissionsApi', () {
    test('getFullScreenIntentPermissionStatus returns the mapped status', () async {
      _mockPigeon(
        '$_prefix.PHostPermissionsApi.getFullScreenIntentPermissionStatus',
        PSpecialPermissionStatusTypeEnum.granted,
      );
      expect(
        await WebtritCallkeepPlatform.instance.getFullScreenIntentPermissionStatus(),
        CallkeepSpecialPermissionStatus.granted,
      );
    });

    test('getBatteryMode returns the mapped mode', () async {
      _mockPigeon('$_prefix.PHostPermissionsApi.getBatteryMode', PCallkeepAndroidBatteryMode.restricted);
      expect(await WebtritCallkeepPlatform.instance.getBatteryMode(), CallkeepAndroidBatteryMode.restricted);
    });

    test('getCallDeliveryMode returns the mapped mode', () async {
      _mockPigeon('$_prefix.PHostPermissionsApi.getCallDeliveryMode', PCallkeepAndroidCallDeliveryMode.standalone);
      expect(await WebtritCallkeepPlatform.instance.getCallDeliveryMode(), CallkeepAndroidCallDeliveryMode.standalone);
    });

    test('requestPermissions with two permissions returns both mapped', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
        '$_prefix.PHostPermissionsApi.requestPermissions',
        (message) async => _codec.encodeMessage([
          [
            PPermissionResult(
              permission: PCallkeepPermission.readPhoneState,
              status: PSpecialPermissionStatusTypeEnum.granted,
            ),
            PPermissionResult(
              permission: PCallkeepPermission.readPhoneNumbers,
              status: PSpecialPermissionStatusTypeEnum.denied,
            ),
          ],
        ]),
      );
      final results = await WebtritCallkeepPlatform.instance.requestPermissions([
        CallkeepPermission.readPhoneState,
        CallkeepPermission.readPhoneNumbers,
      ]);
      expect(results[CallkeepPermission.readPhoneState], CallkeepSpecialPermissionStatus.granted);
      expect(results[CallkeepPermission.readPhoneNumbers], CallkeepSpecialPermissionStatus.denied);
    });

    test('checkPermissionsStatus maps results correctly', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
        '$_prefix.PHostPermissionsApi.checkPermissionsStatus',
        (message) async => _codec.encodeMessage([
          [
            PPermissionResult(
              permission: PCallkeepPermission.readPhoneNumbers,
              status: PSpecialPermissionStatusTypeEnum.unknown,
            ),
          ],
        ]),
      );
      final results = await WebtritCallkeepPlatform.instance.checkPermissionsStatus([
        CallkeepPermission.readPhoneNumbers,
      ]);
      expect(results[CallkeepPermission.readPhoneNumbers], CallkeepSpecialPermissionStatus.unknown);
    });
  });

  // ---------------------------------------------------------------------------
  // PHostConnectionsApi
  // ---------------------------------------------------------------------------

  group('WebtritCallkeepAndroid - PHostConnectionsApi', () {
    test('getConnection returns CallkeepConnection', () async {
      _mockPigeon(
        '$_prefix.PHostConnectionsApi.getConnection',
        PCallkeepConnection(
          callId: 'call-1',
          state: PCallkeepConnectionState.stateActive,
          disconnectCause: PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.unknown, reason: null),
        ),
      );
      final result = await WebtritCallkeepPlatform.instance.getConnection('call-1');
      expect(result, isNotNull);
      expect(result!.callId, 'call-1');
      expect(result.state, CallkeepConnectionState.stateActive);
    });

    test('getConnections returns two connections', () async {
      final conn1 = PCallkeepConnection(
        callId: 'c1',
        state: PCallkeepConnectionState.stateRinging,
        disconnectCause: PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.unknown, reason: null),
      );
      final conn2 = PCallkeepConnection(
        callId: 'c2',
        state: PCallkeepConnectionState.stateActive,
        disconnectCause: PCallkeepDisconnectCause(type: PCallkeepDisconnectCauseType.unknown, reason: null),
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
        '$_prefix.PHostConnectionsApi.getConnections',
        (message) async => _codec.encodeMessage([
          [conn1, conn2],
        ]),
      );
      final result = await WebtritCallkeepPlatform.instance.getConnections();
      expect(result.length, 2);
      expect(result[0].callId, 'c1');
      expect(result[0].state, CallkeepConnectionState.stateRinging);
      expect(result[1].callId, 'c2');
      expect(result[1].state, CallkeepConnectionState.stateActive);
    });
  });

  // ---------------------------------------------------------------------------
  // PHostDiagnosticsApi
  // ---------------------------------------------------------------------------

  test('getDiagnosticReport returns a typed map', () async {
    _mockValue('$_prefix.PHostDiagnosticsApi.getDiagnosticReport', {'key': 'value', 'count': 42});
    final report = await WebtritCallkeepPlatform.instance.getDiagnosticReport();
    expect(report, isA<Map<String, dynamic>>());
    expect(report['key'], 'value');
    expect(report['count'], 42);
  });

  // ---------------------------------------------------------------------------
  // PHostScreenShareApi / PDelegateScreenShareFlutterApi
  // ---------------------------------------------------------------------------

  group('WebtritCallkeepAndroid - screen share', () {
    test('startScreenShareService and stopScreenShareService reach the host', () async {
      final calls = <String>[];
      for (final name in ['startScreenShareService', 'stopScreenShareService']) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
          '$_prefix.PHostScreenShareApi.$name',
          (message) async {
            calls.add(name);
            return const StandardMessageCodec().encodeMessage([null]);
          },
        );
      }

      await WebtritCallkeepPlatform.instance.startScreenShareService();
      await WebtritCallkeepPlatform.instance.stopScreenShareService();

      expect(calls, ['startScreenShareService', 'stopScreenShareService']);
    });

    test('the end of the share outside the app reaches the delegate until it is cleared', () async {
      final delegate = _ScreenShareDelegate();
      WebtritCallkeepPlatform.instance.setScreenShareDelegate(delegate);

      await _sendFromHost('$_prefix.PDelegateScreenShareFlutterApi.didEndScreenShare');
      expect(delegate.ended, 1);

      WebtritCallkeepPlatform.instance.setScreenShareDelegate(null);
      await _sendFromHost('$_prefix.PDelegateScreenShareFlutterApi.didEndScreenShare');
      expect(delegate.ended, 1);
    });
  });
}

/// Sends a message on [channel] as the host would, as a Flutter API call with no arguments.
Future<void> _sendFromHost(String channel) {
  return TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
    channel,
    PDelegateScreenShareFlutterApi.pigeonChannelCodec.encodeMessage(null),
    (_) {},
  );
}

class _ScreenShareDelegate implements CallkeepScreenShareDelegate {
  int ended = 0;

  @override
  void didEndScreenShare() => ended++;
}

class _NoopDelegate implements CallkeepDelegate {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
