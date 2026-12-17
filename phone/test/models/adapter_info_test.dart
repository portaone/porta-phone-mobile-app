import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  test('AdapterInfo reads a capability as supported only when the backend advertises it', () {
    final cases = <(String, List<String>?, bool, bool, bool)>[
      ('all advertised', [kSipPresenceFeatureFlag, kSipDialogsFeatureFlag, kConferenceFeatureFlag], true, true, true),
      ('one advertised, the rest missing', [kSipPresenceFeatureFlag], true, false, false),
      ('no list at all is nothing, not an error', null, false, false, false),
      ('an empty list is nothing', const [], false, false, false),
    ];
    for (final (reason, supported, presence, dialogs, conference) in cases) {
      final adapter = AdapterInfo(supported: supported);

      expect(adapter.supportsSipPresence, presence, reason: reason);
      expect(adapter.supportsSipDialogs, dialogs, reason: reason);
      expect(adapter.supportsConference, conference, reason: reason);
    }
  });
}
