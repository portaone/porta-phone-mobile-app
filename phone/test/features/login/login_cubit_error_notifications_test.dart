import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pub_semver/pub_semver.dart';

import 'package:api/api.dart';

import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/login/login.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockAppInfo extends Mock implements AppInfo {}

class _MockPackageInfo extends Mock implements PackageInfo {}

RequestFailure _requestFailure(String code, {int statusCode = 422}) {
  return RequestFailure(
    url: Uri.parse('https://demo.example.com/api/v1/session/otp-create'),
    statusCode: statusCode,
    requestId: 'test-request-id',
    error: ErrorResponse(code: code),
  );
}

void main() {
  late _MockAuthRepository authRepository;
  late NotificationsBloc notificationsBloc;

  setUp(() {
    authRepository = _MockAuthRepository();
    notificationsBloc = NotificationsBloc();
  });

  tearDown(() {
    notificationsBloc.close();
  });

  LoginCubit buildCubit() {
    final appInfo = _MockAppInfo();
    when(() => appInfo.version).thenReturn(Version.parse('1.0.0'));
    final packageInfo = _MockPackageInfo();
    when(() => packageInfo.version).thenReturn('0.0.0');
    when(() => packageInfo.buildNumber).thenReturn('0');
    return LoginCubit(
      authRepository: authRepository,
      notificationsBloc: notificationsBloc,
      appInfo: appInfo,
      packageInfo: packageInfo,
      appCompatibilityResolver: const DefaultAppCompatibilityResolver(),
      onLoginSuccess: (_, _) {},
    );
  }

  test(
    'delivery_channel_unspecified is generic outside a one-time code request and names identifiers on one',
    () async {
      final cubit = buildCubit();

      // A one-time code typed on another tab says nothing about this request.
      cubit.otpSigninUserRefInputChanged('380441234567');

      cubit.handleError(_requestFailure('delivery_channel_unspecified'), StackTrace.current, LoginOperation.signup);
      await pumpEventQueue();

      var notification = notificationsBloc.state.lastNotification;
      expect(notification, isA<LoginDeliveryChannelUnspecifiedNotification>());
      // Not the request of a one-time code, so the message stays generic.
      expect((notification as LoginDeliveryChannelUnspecifiedNotification).identifiers, isEmpty);

      cubit.handleError(_requestFailure('delivery_channel_unspecified'), StackTrace.current, LoginOperation.otpRequest);
      await pumpEventQueue();

      notification = notificationsBloc.state.lastNotification;
      expect(notification, isA<LoginDeliveryChannelUnspecifiedNotification>());
      expect(
        (notification as LoginDeliveryChannelUnspecifiedNotification).identifiers,
        cubit.state.otpSigninIdentifiers,
      );
    },
  );

  test('names refused credentials even though the backend sent no code', () async {
    final cubit = buildCubit();

    cubit.handleError(
      IncorrectCredentialsException(
        url: Uri.parse('https://demo.example.com/api/v1/session'),
        requestId: 'test-request-id',
        statusCode: 401,
        error: const ErrorResponse(message: 'User authentication error'),
      ),
      StackTrace.current,
      LoginOperation.passwordSignin,
    );
    await pumpEventQueue();

    expect(notificationsBloc.state.lastNotification, isA<LoginIncorrectCredentialsNotification>());
  });

  test('a failure with no wording of its own, or a transport failure, still reaches the user', () async {
    final errors = <Object>[
      _requestFailure('something_the_app_never_heard_of'),
      const SocketException('no route to host'),
    ];
    for (final error in errors) {
      final cubit = buildCubit();

      cubit.handleError(error, StackTrace.current, LoginOperation.passwordSignin);
      await pumpEventQueue();

      expect(notificationsBloc.state.lastNotification, isA<LoginUnexpectedErrorNotification>(), reason: '$error');
    }
  });
}
