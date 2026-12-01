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
  group('ActiveCall.nameAndNumber', () {
    test('a name is said with the number after it', () {
      expect(_call('555011', displayName: 'Operator 1').nameAndNumber, 'Operator 1, 555011');
    });

    test('no name says the number once', () {
      expect(_call('555011').nameAndNumber, '555011');
    });

    test('a blank name says the number once', () {
      expect(_call('555011', displayName: '  ').nameAndNumber, '555011');
    });

    test('a name that is the number written another way says the number once', () {
      expect(_call('380445550110', displayName: '+380 44 555 0110').nameAndNumber, '380445550110');
    });
  });
}
