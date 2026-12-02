import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/utils/crashlytics_repeat_guard.dart';

void main() {
  late DateTime now;
  late CrashlyticsRepeatGuard guard;

  setUp(() {
    now = DateTime.utc(2026, 12, 2, 10);
    guard = CrashlyticsRepeatGuard(clock: () => now);
  });

  void pass(Duration time) => now = now.add(time);

  test('the first report from a place goes through', () {
    expect(guard.admit('StateError|CallBloc.add'), 0);
  });

  test('the same report within the hour is held back', () {
    guard.admit('StateError|CallBloc.add');
    pass(const Duration(minutes: 59, seconds: 59));

    expect(guard.admit('StateError|CallBloc.add'), isNull);
  });

  test('after the hour it goes through again and says how many were held back', () {
    guard.admit('StateError|CallBloc.add');
    for (var i = 0; i < 3; i++) {
      pass(const Duration(minutes: 10));
      expect(guard.admit('StateError|CallBloc.add'), isNull);
    }
    pass(const Duration(minutes: 30));

    expect(guard.admit('StateError|CallBloc.add'), 3);
  });

  test('the count starts over with every report that goes through', () {
    guard.admit('StateError|CallBloc.add');
    guard.admit('StateError|CallBloc.add');
    pass(const Duration(hours: 1));
    guard.admit('StateError|CallBloc.add');
    pass(const Duration(hours: 1));

    expect(guard.admit('StateError|CallBloc.add'), 0);
  });

  // The hour runs from the report that went through, not from the last one
  // held back: an error that repeats without a pause is still seen every hour.
  test('an error that never stops is still reported once an hour', () {
    guard.admit('StateError|CallBloc.add');
    var reports = 0;
    for (var minute = 1; minute <= 180; minute++) {
      pass(const Duration(minutes: 1));
      if (guard.admit('StateError|CallBloc.add') != null) reports++;
    }

    expect(reports, 3);
  });

  test('another error, or the same error from another place, is not held back', () {
    guard.admit('StateError|CallBloc.add');

    expect(guard.admit('TimeoutException|CallBloc.add'), 0);
    expect(guard.admit('StateError|PushTokensBloc.add'), 0);
  });

  test('past its capacity it forgets the oldest place, which is then let through early', () {
    final small = CrashlyticsRepeatGuard(capacity: 2, clock: () => now);
    small.admit('first');
    small.admit('second');
    small.admit('third');

    expect(small.admit('first'), 0, reason: 'forgotten, so taken as new');
    expect(small.admit('third'), isNull, reason: 'still remembered');
  });
}
