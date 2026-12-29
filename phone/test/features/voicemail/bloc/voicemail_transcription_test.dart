import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/voicemail/bloc/voicemail_cubit.dart';
import 'package:webtrit_phone/features/voicemail/cubits/cubits.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _Repository extends Mock implements VoicemailRepository {}

class _Contacts extends Mock implements ContactsRepository {}

Voicemail _message(String id, {ReadStatus status = ReadStatus.unread, String? text}) => Voicemail(
  id: id,
  date: '2026-12-28T10:00:00Z',
  duration: 1,
  sender: '101',
  receiver: '102',
  status: status,
  size: 1,
  type: 'voice',
  url: null,
  transcriptionAvailable: true,
  transcription: text,
);

void main() {
  late _Repository repository;
  late StreamController<List<Voicemail>> voicemails;
  late VoicemailSessionCubit session;
  late VoicemailCubit cubit;

  setUp(() {
    repository = _Repository();
    final contacts = _Contacts();
    voicemails = StreamController<List<Voicemail>>.broadcast();
    when(() => repository.isFeatureSupported).thenReturn(true);
    when(() => repository.watchVoicemails()).thenAnswer((_) => voicemails.stream);
    when(() => repository.watchUnreadVoicemailsCount()).thenAnswer((_) => const Stream.empty());
    when(() => repository.fetchVoicemails()).thenAnswer((_) async {});
    when(() => repository.updateVoicemailSeenStatus(any(), any())).thenAnswer((_) async {});
    session = VoicemailSessionCubit(repository: repository, contactsRepository: contacts)..init();
    cubit = VoicemailCubit(
      repository: repository,
      session: session,
      contactsRepository: contacts,
      onCallStarted: (_) {},
      onSubmitNotification: (_) {},
      saveSupported: true,
      trashSupported: true,
      forwardSupported: true,
    );
  });

  tearDown(() async {
    await cubit.close();
    await session.close();
    await voicemails.close();
  });

  Future<void> mailbox(List<Voicemail> items) async {
    voicemails.add(items);
    await pumpEventQueue();
  }

  List<String> listed() => cubit.view.visibleItems.map((it) => it.id).toList();

  group('opening', () {
    test('marks a new message heard, and New goes on listing it', () async {
      await mailbox([_message('1', text: 'Hello')]);
      cubit.setFilter(VoicemailFilter.unheard);

      await cubit.openTranscription(_message('1', text: 'Hello'));
      await mailbox([_message('1', text: 'Hello', status: ReadStatus.read)]);

      verify(() => repository.updateVoicemailSeenStatus('1', true)).called(1);
      expect(cubit.view.isTranscriptionOpen(_message('1')), isTrue);
      expect(listed(), ['1']);
    });

    test('marks nothing on a message heard already, nor on closing', () async {
      final heard = _message('1', text: 'Hello', status: ReadStatus.read);
      await mailbox([heard]);

      await cubit.openTranscription(heard);
      cubit.closeTranscription(heard);

      expect(cubit.view.isTranscriptionOpen(heard), isFalse);
      verifyNever(() => repository.updateVoicemailSeenStatus(any(), any()));
    });

    test('marks nothing in the trash', () async {
      when(() => repository.fetchTrashedVoicemails()).thenAnswer((_) async => [_message('1', text: 'Hello')]);
      cubit.setFilter(VoicemailFilter.trash);
      await pumpEventQueue();

      await cubit.openTranscription(_message('1', text: 'Hello'));

      expect(cubit.view.isTranscriptionOpen(_message('1')), isTrue);
      verifyNever(() => repository.updateVoicemailSeenStatus(any(), any()));
    });

    test('a message marked new again closes', () async {
      final heard = _message('1', text: 'Hello', status: ReadStatus.read);
      await cubit.openTranscription(heard);

      await cubit.toggleSeenStatus(heard);

      expect(cubit.view.isTranscriptionOpen(heard), isFalse);
      verify(() => repository.updateVoicemailSeenStatus('1', false)).called(1);
    });
  });

  group('reading', () {
    test('a text that was read already is not asked for', () async {
      await cubit.loadTranscription(_message('1', text: 'Hello'));

      verifyNever(() => repository.fetchVoicemailTranscription(any()));
    });

    test('a text that cannot be read gives up its place until the list is asked for again', () async {
      when(() => repository.fetchVoicemailTranscription('1')).thenThrow(TimeoutException('no answer'));
      expect(cubit.view.isTranscriptionLoading(_message('1')), isTrue);

      await cubit.loadTranscription(_message('1'));
      expect(cubit.view.isTranscriptionLoading(_message('1')), isFalse);

      await cubit.refresh();
      expect(cubit.view.isTranscriptionLoading(_message('1')), isTrue);
    });

    test('a message that turned out to have no text gives up its place too', () async {
      when(() => repository.fetchVoicemailTranscription('1')).thenAnswer((_) async => null);

      await cubit.loadTranscription(_message('1'));

      expect(cubit.view.isTranscriptionLoading(_message('1')), isFalse);
    });

    test('in the trash the text is put on the message', () async {
      when(() => repository.fetchTrashedVoicemails()).thenAnswer((_) async => [_message('1'), _message('2')]);
      when(() => repository.fetchVoicemailTranscription('1')).thenAnswer((_) async => 'Hello');
      cubit.setFilter(VoicemailFilter.trash);
      await pumpEventQueue();

      await cubit.loadTranscription(_message('1'));

      expect(cubit.view.visibleItems.map((it) => it.transcriptionText), ['Hello', null]);
    });

    test('the trash read again keeps the texts it has', () async {
      when(() => repository.fetchTrashedVoicemails()).thenAnswer((_) async => [_message('1'), _message('2')]);
      when(() => repository.fetchVoicemailTranscription('1')).thenAnswer((_) async => 'Hello');
      cubit.setFilter(VoicemailFilter.trash);
      await pumpEventQueue();
      await cubit.loadTranscription(_message('1'));

      await cubit.fetchTrashedVoicemails();

      expect(cubit.view.visibleItems.map((it) => it.transcriptionText), ['Hello', null]);
      expect(cubit.view.visibleItems.map(cubit.view.isTranscriptionLoading), [false, true]);
    });
  });
}
