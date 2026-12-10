import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';

void main() {
  late DeferredHolds holds;

  setUp(() => holds = DeferredHolds());

  test('the first wanted state of a call starts its wait, later ones only replace it', () {
    expect(holds.want('a', onHold: true), isTrue);
    expect(holds.want('a', onHold: false), isFalse);
    expect(holds.want('b', onHold: true), isTrue);

    expect(holds.isWaiting('a'), isTrue);
    expect(holds.take('a'), isFalse, reason: 'the last one asked for');
    expect(holds.take('a'), isNull, reason: 'given out once');
    expect(holds.isWaiting('a'), isFalse);
    expect(holds.take('b'), isTrue);
  });

  test('a removed call has nothing waiting', () {
    holds.want('a', onHold: true);
    holds.callRemoved('a');

    expect(holds.isWaiting('a'), isFalse);
    expect(holds.take('a'), isNull);
  });
}
