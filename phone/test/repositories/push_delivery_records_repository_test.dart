import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../mocks/mock_app_preferences.dart';

void main() {
  late MockAppPreferences prefs;
  late PushDeliveryRecordsRepository repository;

  setUp(() {
    prefs = MockAppPreferences();
    repository = PushDeliveryRecordsRepositoryPrefsImpl(prefs);
  });

  test('a network never seen has the empty record', () {
    expect(repository.get('wifi'), const PushDeliveryRecord());
  });

  test('a record survives a new repository over the same preferences', () async {
    final record = PushDeliveryRecord(
      verdict: PushDeliveryVerdict.notDelivered,
      checkedAt: DateTime(2026, 12, 1, 10),
      dismissedUntil: DateTime(2026, 12, 8, 10),
    );
    await repository.put('mobile', record);

    final reopened = PushDeliveryRecordsRepositoryPrefsImpl(prefs);
    expect(reopened.get('mobile'), record);
    expect(reopened.get('wifi'), const PushDeliveryRecord());
  });

  test('unreadable stored data reads as no records', () async {
    await prefs.setString('push-delivery-records', 'not json');
    expect(repository.get('wifi'), const PushDeliveryRecord());

    await repository.put('wifi', const PushDeliveryRecord(verdict: PushDeliveryVerdict.delivered));
    expect(repository.get('wifi').verdict, PushDeliveryVerdict.delivered);
  });

  test('past the cap the networks checked longest ago are dropped, never the one being written', () async {
    const cap = PushDeliveryRecordsRepositoryPrefsImpl.maxNetworks;
    for (var i = 0; i < cap; i++) {
      await repository.put('n$i', PushDeliveryRecord(checkedAt: DateTime(2026, 1, 1 + i)));
    }

    await repository.put('new', PushDeliveryRecord(checkedAt: DateTime(2025)));

    expect(repository.get('n0').checkedAt, isNull, reason: 'the oldest made room');
    expect(repository.get('n1').checkedAt, DateTime(2026, 1, 2));
    expect(repository.get('new').checkedAt, DateTime(2025));
  });
}
