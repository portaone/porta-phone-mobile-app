import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:drift/native.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../mocks/mocks.dart';
import '../mocks/voicemails_fixture_factory.dart';

void main() {
  late AppDatabase appDatabase;
  late VoicemailRepositoryImpl repo;
  late MockWebtritApiClient apiClient;

  setUp(() async {
    appDatabase = AppDatabase(NativeDatabase.memory());
    apiClient = MockWebtritApiClient();
    repo = VoicemailRepositoryImpl(
      webtritApiClient: apiClient,
      token: 'user_token',
      appDatabase: appDatabase,
      trashSupported: true,
    );
    // Let the refresh the constructor starts finish before a test seeds or
    // asserts. It is detached (`.ignore()`), so without this a test races the
    // very cycle it is exercising: what it observes depends on which of the two
    // reaches the database first.
    await pumpEventQueue();
  });

  tearDown(() async {
    await appDatabase.close();
  });

  group('watchUnreadVoicemailsCount', () {
    test('emits only the unread count when voicemails are mixed', () async {
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '1', seen: false),
      );
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '2', seen: true),
      );
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '3', seen: false),
      );
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '4', seen: true),
      );

      expect(await repo.watchUnreadVoicemailsCount().first, equals(2));
    });

    test('decreases reactively when an unread voicemail is marked as seen', () async {
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '1', seen: false),
      );
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '2', seen: false),
      );

      final future = expectLater(repo.watchUnreadVoicemailsCount(), emitsInOrder([2, 1]));
      await pumpEventQueue();
      await repo.updateVoicemailSeenStatus('1', true);
      await future;
    });

    test('decreases reactively when an unread voicemail is deleted', () async {
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '1', seen: false),
      );
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(
        VoicemailsFixtureFactory.createVoicemail(id: '2', seen: false),
      );

      final future = expectLater(repo.watchUnreadVoicemailsCount(), emitsInOrder([2, 1]));
      await pumpEventQueue();
      await repo.removeVoicemail('1');
      await future;
    });
  });
}
