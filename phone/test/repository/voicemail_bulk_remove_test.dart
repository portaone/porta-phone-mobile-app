import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../mocks/voicemails_fixture_factory.dart';

// Bulk removal goes message by message and the server may refuse some of
// them. These tests pin what a partial outcome leaves behind: the real DAO
// against a client whose DELETE answers per message.
void main() {
  late AppDatabase appDatabase;
  late _Client client;
  late VoicemailRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(const api.RequestOptions());
  });

  setUp(() async {
    appDatabase = AppDatabase(NativeDatabase.memory());
    client = _Client();
    when(() => client.getUserVoicemailList(any(), locale: any(named: 'locale')))
        .thenAnswer((_) async => api.UserVoicemailListResponse(hasNewMessages: false, items: const []));
    repository = VoicemailRepositoryImpl(
      webtritApiClient: client,
      token: 'token',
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

  Future<void> insert(List<String> ids) async {
    for (final id in ids) {
      await appDatabase.voicemailDao.insertOrUpdateVoicemail(VoicemailsFixtureFactory.createVoicemail(id: id));
    }
  }

  Future<List<String>> storedIds() async =>
      (await appDatabase.voicemailDao.getAllVoicemails()).map((voicemail) => voicemail.id).toList();

  void deleteAnswers(Map<String, Object?> outcomes) {
    when(
      () => client.deleteUserVoicemail(
        any(),
        any(),
        permanent: any(named: 'permanent'),
        locale: any(named: 'locale'),
        options: any(named: 'options'),
      ),
    ).thenAnswer((invocation) {
      final id = invocation.positionalArguments[1] as String;
      final outcome = outcomes[id];
      return outcome == null ? Future.value() : Future.error(outcome);
    });
  }

  api.RequestFailure refused() => api.RequestFailure(url: Uri(), requestId: 'request', statusCode: 500);

  api.UnauthorizedException unauthorized() =>
      api.UnauthorizedException(url: Uri(), requestId: 'request', statusCode: 401);

  test('a delete means the trash where there is one', () async {
    await insert(['1']);
    deleteAnswers({});

    await repository.removeVoicemail('1');

    verify(() => client.deleteUserVoicemail('token', '1', permanent: false, options: any(named: 'options'))).called(1);
  });

  test('a delete is permanent where there is no trash', () async {
    // Without this the message would go to a trash this client cannot reach,
    // and go on occupying the mailbox with no way back to it.
    final withoutTrash = VoicemailRepositoryImpl(
      webtritApiClient: client,
      token: 'token',
      appDatabase: appDatabase,
      trashSupported: false,
    );
    await pumpEventQueue();
    await insert(['1']);
    deleteAnswers({});

    await withoutTrash.removeVoicemail('1');

    verify(() => client.deleteUserVoicemail('token', '1', permanent: true, options: any(named: 'options'))).called(1);
  });

  group('removeMultipleVoicemails', () {
    test('deletes locally what the server deleted', () async {
      await insert(['1', '2', '3']);
      deleteAnswers({});

      await repository.removeMultipleVoicemails(['1', '3']);

      expect(await storedIds(), ['2']);
    });

    test('a refused message stays, the rest go, and the failure is rethrown', () async {
      await insert(['1', '2', '3']);
      final error = refused();
      deleteAnswers({'2': error});

      await expectLater(repository.removeMultipleVoicemails(['1', '2', '3']), throwsA(same(error)));

      expect(await storedIds(), ['2']);
      verify(
        () => client.deleteUserVoicemail(
          'token',
          '3',
          permanent: any(named: 'permanent'),
          options: any(named: 'options'),
        ),
      ).called(1);
    });

    test('the first of several failures is the one rethrown', () async {
      await insert(['1', '2', '3']);
      final first = refused();
      final second = refused();
      deleteAnswers({'1': first, '3': second});

      await expectLater(repository.removeMultipleVoicemails(['1', '2', '3']), throwsA(same(first)));

      expect(await storedIds(), ['1', '3']);
    });

    test('a missing session, voicemail switched off, a request that never arrived or a 401 stops the loop', () async {
      final stops = <String, Object>{
        'a session that went missing is not skipped': api.SessionMissingException(
          url: Uri(),
          requestId: 'request',
          statusCode: 401,
        ),
        'voicemail being switched off': api.VoicemailNotConfiguredException(
          url: Uri(),
          requestId: 'request',
          statusCode: 422,
        ),
        'a request that never reached the server': TimeoutException('no route to host'),
        'a 401 is rethrown': unauthorized(),
      };
      for (final MapEntry(key: reason, value: error) in stops.entries) {
        await insert(['1', '2', '3']);
        deleteAnswers({'2': error});

        await expectLater(repository.removeMultipleVoicemails(['1', '2', '3']), throwsA(same(error)), reason: reason);

        expect(await storedIds(), ['2', '3'], reason: reason);
        verifyNever(
          () => client.deleteUserVoicemail(
            'token',
            '3',
            permanent: any(named: 'permanent'),
            options: any(named: 'options'),
          ),
        );
      }
    });
  });

  group('removeAllVoicemails', () {
    test('keeps what the server refused and rethrows', () async {
      await insert(['1', '2']);
      final error = refused();
      deleteAnswers({'1': error});

      await expectLater(repository.removeAllVoicemails(), throwsA(same(error)));

      expect(await storedIds(), ['1']);
    });
  });
}

class _Client extends Mock implements api.WebtritApiClient {}
