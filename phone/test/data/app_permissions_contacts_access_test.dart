import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/data/app_permissions.dart';
import 'package:webtrit_phone/models/models.dart';

// The wire values permission_handler's method channel answers with.
const _denied = 0;
const _granted = 1;
const _restricted = 2;
const _limited = 3;
const _permanentlyDenied = 4;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter.baseflow.com/permissions/methods');

  void answerWith(int status) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'checkPermissionStatus');
      return status;
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<AppPermissions> permissions() => AppPermissions.init(() => const []);

  test('the permission status decides how much of the address book is read', () async {
    for (final (name, status, expected, canRead) in [
      ('a selection of contacts', _limited, ContactsAccess.selected, true),
      ('full access', _granted, ContactsAccess.all, true),
      ('not asked or refused', _denied, ContactsAccess.none, false),
      ('restricted by the device', _restricted, ContactsAccess.none, false),
      ('refused for good', _permanentlyDenied, ContactsAccess.none, false),
    ]) {
      answerWith(status);
      final appPermissions = await permissions();

      final access = await appPermissions.contactsAccess();

      expect(access, expected, reason: name);
      expect(access.canRead, canRead, reason: name);
    }
  });
}
