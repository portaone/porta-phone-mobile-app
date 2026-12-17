import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart';
import 'package:webtrit_phone/features/settings/features/diagnostic/bloc/diagnostic_cubit.dart';
import 'package:webtrit_phone/features/settings/features/diagnostic/models/models.dart';

class _MockPushTokensBloc extends MockBloc<PushTokensEvent, PushTokensState> implements PushTokensBloc {}

class _MockAppPermissions extends Mock implements AppPermissions {}

class _MockDeviceInfo extends Mock implements DeviceInfo {}

/// What the Diagnostic screen says about the push registration: read from the
/// one place that knows it, [PushTokensState].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockPushTokensBloc pushTokens;
  late _MockAppPermissions appPermissions;
  late _MockDeviceInfo deviceInfo;

  setUp(() {
    pushTokens = _MockPushTokensBloc();
    appPermissions = _MockAppPermissions();
    deviceInfo = _MockDeviceInfo();
    when(() => appPermissions.permissions).thenReturn(const <Permission>[]);
    when(() => deviceInfo.manufacturer).thenReturn('Google');
  });

  Future<DiagnosticCubit> build(PushTokensState initial, {Stream<PushTokensState>? changes}) async {
    whenListen(pushTokens, changes ?? const Stream<PushTokensState>.empty(), initialState: initial);
    final cubit = DiagnosticCubit(pushTokensBloc: pushTokens, appPermissions: appPermissions, deviceInfo: deviceInfo);
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  test('the row says progress, success or error by the token and the reported failure', () async {
    final cases = <(PushTokensState, PushTokenStatusType, String?, String?)>[
      // No token and no failure yet: the registration is in progress.
      (PushTokensState.initial(), PushTokenStatusType.progress, null, null),
      (const PushTokensState(pushToken: 'token'), PushTokenStatusType.success, 'token', null),
      // A reported failure with no token is an error carrying its reason.
      (PushTokensState.uploadFailure('no APNS token'), PushTokenStatusType.error, null, 'no APNS token'),
    ];

    for (final (state, type, token, error) in cases) {
      final cubit = await build(state);

      expect(cubit.state.pushTokenStatus.type, type, reason: '$state');
      expect(cubit.state.pushTokenStatus.token, token, reason: '$state');
      expect(cubit.state.pushTokenStatus.error, error, reason: '$state');
    }
  });

  test('the row follows the registration as it changes', () async {
    final cubit = await build(
      PushTokensState.initial(),
      changes: Stream.fromIterable([PushTokensState.uploadFailure('no token'), const PushTokensState(pushToken: 't')]),
    );

    expect(cubit.state.pushTokenStatus.type, PushTokenStatusType.success);
    expect(cubit.state.pushTokenStatus.token, 't');
  });
}
