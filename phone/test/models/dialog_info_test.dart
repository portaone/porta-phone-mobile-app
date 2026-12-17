import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

DialogInfo _dialog({DialogState state = DialogState.confirmed, String id = 'dlg-1', bool? hasVideo}) => DialogInfo(
  id: id,
  entityNumber: '111000333',
  state: state,
  callId: 'call-1',
  direction: DialogDirection.initiator,
  localTag: 'lt',
  localNumber: '111000333',
  localDisplayName: null,
  remoteTag: 'rt',
  remoteNumber: '111000444',
  remoteDisplayName: null,
  arrivalVersion: '1',
  arrivalTime: DateTime(2026, 6, 24),
  hasVideo: hasVideo,
);

void main() {
  group('DialogInfo.pullable', () {
    test('a confirmed dialog is pullable whatever its media (video offers carry an inactive video m-line)', () {
      for (final hasVideo in [false, null, true]) {
        expect(_dialog(hasVideo: hasVideo).pullable, isTrue, reason: 'hasVideo: $hasVideo');
      }
    });

    test('hasVideo does not override the other pullable preconditions', () {
      // Not confirmed -> never pullable, regardless of media type.
      expect(_dialog(state: DialogState.early, id: 'dlg-2', hasVideo: false).pullable, isFalse);
    });
  });

  group('the established call of a contact', () {
    test('is the answered one, not whichever arrived first', () {
      final dialogs = [
        _dialog(state: DialogState.early, id: 'ringing'),
        _dialog(state: DialogState.confirmed, id: 'answered'),
      ];

      expect(dialogs.established?.id, 'answered');
    });

    test('is nothing while every call is still ringing, or when there are no calls at all', () {
      expect([_dialog(state: DialogState.early)].established, isNull);
      expect(const <DialogInfo>[].established, isNull);
    });
  });
}
