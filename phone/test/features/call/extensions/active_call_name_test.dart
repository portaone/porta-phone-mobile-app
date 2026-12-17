import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

ActiveCall _call(String number, {String? displayName}) => ActiveCall(
  callId: 'call',
  direction: CallDirection.incoming,
  line: 0,
  handle: CallkeepHandle.number(number),
  createdTime: DateTime(2024),
  video: false,
  processingStatus: CallProcessingStatus.connected,
  displayName: displayName,
);

void main() {
  test('ActiveCall.nameAndNumber says a name with the number after it, and the number once otherwise', () {
    final cases = <(ActiveCall, String)>[
      (_call('555011', displayName: 'Operator 1'), 'Operator 1, 555011'),
      // No name.
      (_call('555011'), '555011'),
      // A blank name.
      (_call('555011', displayName: '  '), '555011'),
      // A name that is the number written another way.
      (_call('380445550110', displayName: '+380 44 555 0110'), '380445550110'),
    ];
    for (final (call, expected) in cases) {
      expect(call.nameAndNumber, expected, reason: call.displayName);
    }
  });
}
