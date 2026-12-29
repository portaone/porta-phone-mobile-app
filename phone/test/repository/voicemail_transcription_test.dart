import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _Client extends Mock implements api.WebtritApiClient {}

// The real repository and DAO over a mocked client: the list says which
// messages have a text, and the text is read one message at a time and kept.
void main() {
  late AppDatabase appDatabase;
  late _Client client;
  late VoicemailRepositoryImpl repository;
  late List<api.UserVoicemailSummary> inbox;

  setUpAll(() {
    registerFallbackValue(const api.RequestOptions());
    registerFallbackValue(api.VoicemailFolder.inbox);
  });

  api.UserVoicemailSummary listed(String id, {bool? text}) => api.UserVoicemailSummary(
    id: id,
    date: '2026-12-28T10:00:00Z',
    seen: false,
    size: 100,
    type: 'voice',
    transcriptionAvailable: text,
  );

  api.UserVoicemail details(String id, {String? text}) => api.UserVoicemail(
    id: id,
    date: '2026-12-28T10:00:00Z',
    seen: false,
    size: 100,
    type: 'voice',
    attachments: const [],
    transcription: text,
  );

  setUp(() async {
    appDatabase = AppDatabase(NativeDatabase.memory());
    client = _Client();
    inbox = [listed('1', text: true), listed('2')];
    when(
      () => client.getUserVoicemailList(
        any(),
        folder: any(named: 'folder'),
        locale: any(named: 'locale'),
      ),
    ).thenAnswer((_) async => api.UserVoicemailListResponse(hasNewMessages: false, items: [...inbox]));
    when(() => client.getVoicemailAttachmentUrl(any(), fileFormat: any(named: 'fileFormat'))).thenReturn('url');
    repository = VoicemailRepositoryImpl(
      webtritApiClient: client,
      token: 'token',
      appDatabase: appDatabase,
      trashSupported: true,
    );
    await repository.fetchVoicemails();
  });

  tearDown(() => appDatabase.close());

  // For when() and verify(): a request for the text of [id], or of any message.
  Future<api.UserVoicemail> reading([String? id]) => client.getUserVoicemail(
    any(),
    id ?? any(),
    locale: any(named: 'locale'),
    options: any(named: 'options'),
  );

  Future<Map<String, Voicemail>> stored() async => {
    for (final row in await appDatabase.voicemailDao.getAllVoicemails())
      row.id: repository.voicemailFromDrift(row, null),
  };

  test('the list says which messages have a text, and none is asked for it', () async {
    final messages = await stored();

    expect(messages['1']!.isTranscriptionUnread, isTrue);
    expect(messages['2']!.isTranscriptionUnread, isFalse);
    verifyNever(() => reading());
  });

  test('a text read once is stored and outlives the next read of the list', () async {
    when(() => reading('1')).thenAnswer((_) async => details('1', text: 'Call\n me  back'));

    expect(await repository.fetchVoicemailTranscription('1'), 'Call\n me  back');
    await repository.fetchVoicemails();

    final message = (await stored())['1']!;
    expect(message.isTranscriptionUnread, isFalse);
    expect(message.transcriptionText, 'Call me back');
  });

  test('a text the mailbox no longer reports is not shown', () async {
    when(() => reading('1')).thenAnswer((_) async => details('1', text: 'Call me back'));
    await repository.fetchVoicemailTranscription('1');

    inbox = [listed('1')];
    await repository.fetchVoicemails();

    expect((await stored())['1']!.transcriptionText, isNull);
  });

  test('one request answers everybody who asks at once, and the next one asks again', () async {
    final answer = Completer<api.UserVoicemail>();
    when(() => reading('1')).thenAnswer((_) => answer.future);

    final both = [repository.fetchVoicemailTranscription('1'), repository.fetchVoicemailTranscription('1')];
    answer.complete(details('1', text: 'Hello'));
    expect(await Future.wait(both), ['Hello', 'Hello']);
    verify(() => reading('1')).called(1);

    await repository.fetchVoicemailTranscription('1');
    verify(() => reading('1')).called(1);
  });

  test('a read that failed can be tried again', () async {
    var fails = true;
    when(() => reading('1'))
        .thenAnswer((_) async => fails ? throw TimeoutException('no answer') : details('1', text: 'Hello'));

    await expectLater(repository.fetchVoicemailTranscription('1'), throwsA(isA<TimeoutException>()));
    fails = false;

    expect(await repository.fetchVoicemailTranscription('1'), 'Hello');
  });

  group('the next read of the mailbox', () {
    Future<void> fail(String id, Object error) async {
      when(() => reading(id)).thenAnswer((_) async => throw error);
      await expectLater(repository.fetchVoicemailTranscription(id), throwsA(error));
      clearInteractions(client);
    }

    test('brings a text that could not be read, and asks for it no more', () async {
      await fail('1', TimeoutException('no answer'));
      when(() => reading('1')).thenAnswer((_) async => details('1', text: 'Hello'));

      await repository.fetchVoicemails();
      await pumpEventQueue();
      expect((await stored())['1']!.transcriptionText, 'Hello');

      await repository.fetchVoicemails();
      await pumpEventQueue();
      verify(() => reading('1')).called(1);
    });

    test('that fails itself asks for no text', () async {
      await fail('1', TimeoutException('no answer'));
      when(
        () => client.getUserVoicemailList(
          any(),
          folder: any(named: 'folder'),
          locale: any(named: 'locale'),
        ),
      ).thenThrow(TimeoutException('no answer'));

      await expectLater(repository.fetchVoicemails(), throwsA(isA<TimeoutException>()));
      await pumpEventQueue();

      verifyNever(reading);
    });

    test('goes on after a refusal, and stops where the connection is gone', () async {
      inbox = [
        for (final id in ['1', '2', '3']) listed(id, text: true),
      ];
      await repository.fetchVoicemails();
      await fail('1', api.RequestFailure(url: Uri(), requestId: 'r', statusCode: 500));
      await fail('2', TimeoutException('no answer'));
      await fail('3', TimeoutException('no answer'));

      await repository.fetchVoicemails();
      await pumpEventQueue();

      verify(() => reading('1')).called(1);
      verify(() => reading('2')).called(1);
      verifyNever(() => reading('3'));
    });

    test('does not ask for the text of a message that is not in it', () async {
      await fail('trashed', TimeoutException('no answer'));

      await repository.fetchVoicemails();
      await pumpEventQueue();

      verifyNever(reading);
    });

    test('does not ask again for a message that turned out to have no text', () async {
      when(() => reading('1')).thenAnswer((_) async => details('1'));
      expect(await repository.fetchVoicemailTranscription('1'), isNull);
      clearInteractions(client);

      await repository.fetchVoicemails();
      await pumpEventQueue();

      verifyNever(reading);
    });
  });
}
