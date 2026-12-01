import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/settings/features/network/bloc/network_cubit.dart';
import 'package:webtrit_phone/features/settings/features/network/models/models.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

class _MockDeviceInfo extends Mock implements DeviceInfo {}

class _MockCrashKeysWriter extends Mock implements CrashKeysWriter {}

class _IncomingCallTypes implements IncomingCallTypeRepository {
  IncomingCallType type = IncomingCallType.pushNotification;

  @override
  IncomingCallType getIncomingCallType({IncomingCallType defaultValue = IncomingCallType.pushNotification}) => type;

  @override
  Future<void> setIncomingCallType(IncomingCallType value) async => type = value;

  @override
  Future<void> clear() async => type = IncomingCallType.pushNotification;
}

void main() {
  late _MockDeviceInfo deviceInfo;
  late _MockCrashKeysWriter keys;
  late _IncomingCallTypes types;

  /// Applying a change of the type restarts the signaling service, which
  /// takes a while: the test holds it open with [applied].
  late Completer<void> applied;

  setUp(() {
    deviceInfo = _MockDeviceInfo();
    when(() => deviceInfo.sdkVersion).thenReturn(34);
    keys = _MockCrashKeysWriter();
    types = _IncomingCallTypes();
    applied = Completer<void>();
  });

  NetworkCubit build() => NetworkCubit(
    deviceInfo,
    types,
    (_) => applied.future,
    WebtritCallkeepPermissions(),
    crashlyticsContext: NetworkCrashlyticsContext(crashKeysWriter: keys),
  );

  test('a change of the type shows on the screen once it is applied', () async {
    final cubit = build();
    addTearDown(cubit.close);

    final selecting = cubit.selectIncomingCallType(IncomingCallTypeModel(IncomingCallType.socket, false));
    applied.complete();
    await selecting;

    expect(cubit.state.incomingCallType, IncomingCallType.socket);
    verify(() => keys.setKey('incomingCallType', 'socket')).called(1);
  });

  test('a change applied after the screen is left breaks nothing and still sets the Crashlytics key', () async {
    final cubit = build();

    final selecting = cubit.selectIncomingCallType(IncomingCallTypeModel(IncomingCallType.socket, false));
    await pumpEventQueue();
    await cubit.close();
    applied.complete();

    await selecting;

    verify(() => keys.setKey('incomingCallType', 'socket')).called(1);
  });
}
