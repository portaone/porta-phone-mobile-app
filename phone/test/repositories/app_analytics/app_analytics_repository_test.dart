import 'package:flutter_test/flutter_test.dart';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/repositories/app_analytics/app_analytics_repository.dart';

class _MockFirebaseAnalytics extends Mock implements FirebaseAnalytics {}

void main() {
  late _MockFirebaseAnalytics analytics;
  late FirebaseAppAnalyticsRepository repository;

  setUp(() {
    analytics = _MockFirebaseAnalytics();
    repository = FirebaseAppAnalyticsRepository(instance: analytics);
  });

  test('an event is passed on with its name and what it says', () {
    when(
      () => analytics.logEvent(
        name: any(named: 'name'),
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((_) async {});

    repository.logEvent('ice_failed_wanna_turn_tcp_tls', parameters: {'turn': 'none', 'network': 'wifi'});

    verify(
      () => analytics.logEvent(name: 'ice_failed_wanna_turn_tcp_tls', parameters: {'turn': 'none', 'network': 'wifi'}),
    ).called(1);
  });

  // The event counts a failure of a call; a count that cannot be recorded
  // must not become a second failure.
  test('an event analytics refuses later breaks nothing', () async {
    when(
      () => analytics.logEvent(
        name: any(named: 'name'),
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((_) async => throw StateError('analytics is not available'));

    repository.logEvent('ice_failed_wanna_turn_tcp_tls');
    await pumpEventQueue();
  });

  test('an event analytics refuses at once breaks nothing', () {
    when(
      () => analytics.logEvent(
        name: any(named: 'name'),
        parameters: any(named: 'parameters'),
      ),
    ).thenThrow(StateError('no Firebase app'));

    repository.logEvent('ice_failed_wanna_turn_tcp_tls');
  });

  test('a build without Firebase counts nothing and breaks nothing', () {
    const NoopAppAnalyticsRepository().logEvent('ice_failed_wanna_turn_tcp_tls', parameters: {'turn': 'none'});
  });
}
