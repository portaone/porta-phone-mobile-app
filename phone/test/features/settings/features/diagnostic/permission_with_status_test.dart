import 'package:flutter_test/flutter_test.dart';

import 'package:permission_handler/permission_handler.dart';

import 'package:webtrit_phone/features/settings/features/diagnostic/models/models.dart';

void main() {
  test('a permission is working and ranked by its status, a selection of contacts reading as granted', () {
    final cases = <(Permission, PermissionStatus, bool, PermissionStatus)>[
      // A selection of contacts is a working permission and reads as granted.
      (Permission.contacts, PermissionStatus.limited, true, PermissionStatus.granted),
      // A limited grant of anything else keeps its own status.
      (Permission.camera, PermissionStatus.limited, false, PermissionStatus.limited),
      // A refusal is never working.
      (Permission.contacts, PermissionStatus.permanentlyDenied, false, PermissionStatus.permanentlyDenied),
    ];

    for (final (permission, status, working, severity) in cases) {
      final subject = PermissionWithStatus(permission, status);

      expect(subject.isWorking, working, reason: '$permission $status');
      expect(subject.severity, severity, reason: '$permission $status');
    }
  });
}
