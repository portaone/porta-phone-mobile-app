import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/data/app_permissions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
  // The wire values of permission_handler: the permissions asked for, and the answer.
  const camera = 1;
  const microphone = 7;
  const granted = 1;

  late List<List<int>> asked;

  setUp(() {
    asked = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'requestPermissions');
      final permissions = (call.arguments as List).cast<int>();
      asked.add(permissions);
      return {for (final permission in permissions) permission: granted};
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('the microphone is asked for alone', () async {
    final permissions = await AppPermissions.init(() => const []);

    expect(await permissions.requestMicrophonePermission(), PermissionStatus.granted);
    expect(asked, [
      [microphone],
    ]);
  });

  test('the camera is asked for alone', () async {
    final permissions = await AppPermissions.init(() => const []);

    expect(await permissions.requestCameraPermission(), PermissionStatus.granted);
    expect(asked, [
      [camera],
    ]);
  });

  test('the request of the way in asks for everything at once, as before', () async {
    final permissions = await AppPermissions.init(() => const []);

    await permissions.request();

    expect(asked.single, containsAll([camera, microphone]));
    expect(asked.single.length, greaterThan(2));
  });
}
