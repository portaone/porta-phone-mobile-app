import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/contacts/contacts.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

class MockContactsBloc extends MockBloc<ContactsEvent, ContactsState> implements ContactsBloc {}

class MockPollingTaskStateSource extends Mock implements PollingTaskStateSource {}

class MockPollingTaskRunner extends Mock implements PollingTaskRunner {}

void main() {
  late MockContactsRepository contactsRepository;
  late MockContactsBloc searchBloc;
  late MockPollingTaskStateSource syncState;
  late MockPollingTaskRunner syncRunner;

  setUp(() {
    contactsRepository = MockContactsRepository();
    searchBloc = MockContactsBloc();
    syncState = MockPollingTaskStateSource();
    syncRunner = MockPollingTaskRunner();

    when(() => contactsRepository.watchContacts('', ContactSourceType.external))
        .thenAnswer((_) => Stream.value(const <Contact>[]));
    when(() => searchBloc.state).thenReturn(const ContactsState(sourceType: ContactSourceType.external));
    when(() => syncState.states).thenAnswer((_) => const Stream.empty());
    when(() => syncRunner.runNow()).thenAnswer((_) async {});
  });

  ContactsExternalTabBloc build() => ContactsExternalTabBloc(
    contactsRepository: contactsRepository,
    contactsSearchBloc: searchBloc,
    syncState: syncState,
    syncRunner: syncRunner,
  );

  void withSyncPhase(PollingTaskPhase phase) {
    when(() => syncState.state).thenReturn(PollingTaskState(phase: phase));
  }

  test('the phase of the sync maps to the status of an empty tab', () async {
    // Idle waits for the leading cycle; succeeded is the empty state, not loading.
    const cases = {
      PollingTaskPhase.idle: ContactsExternalTabStatus.inProgress,
      PollingTaskPhase.running: ContactsExternalTabStatus.inProgress,
      PollingTaskPhase.succeeded: ContactsExternalTabStatus.success,
      PollingTaskPhase.waitingForConnectivity: ContactsExternalTabStatus.failure,
      PollingTaskPhase.failed: ContactsExternalTabStatus.failure,
      PollingTaskPhase.stopped: ContactsExternalTabStatus.failure,
    };
    for (final MapEntry(key: phase, value: status) in cases.entries) {
      withSyncPhase(phase);
      final bloc = build();
      final first = bloc.stream.first;
      bloc.add(const ContactsExternalTabStarted(search: ''));
      final state = await first;
      await bloc.close();

      expect(state.status, status, reason: '$phase');
      expect(state.contacts, isEmpty, reason: '$phase');
    }
  });

  blocTest<ContactsExternalTabBloc, ContactsExternalTabState>(
    'polling state transitions arrive through the stream',
    setUp: () {
      withSyncPhase(PollingTaskPhase.running);
      when(() => syncState.states).thenAnswer(
        (_) => Stream.fromIterable(const [
          PollingTaskState(phase: PollingTaskPhase.running),
          PollingTaskState(phase: PollingTaskPhase.succeeded),
        ]),
      );
    },
    build: build,
    act: (bloc) => bloc.add(const ContactsExternalTabStarted(search: '')),
    expect: () => [
      isA<ContactsExternalTabState>().having((s) => s.status, 'status', ContactsExternalTabStatus.inProgress),
      isA<ContactsExternalTabState>().having((s) => s.status, 'status', ContactsExternalTabStatus.success),
    ],
  );

  blocTest<ContactsExternalTabBloc, ContactsExternalTabState>(
    'manual refresh runs through the polling registration',
    build: build,
    act: (bloc) async => expect(await bloc.refresh(), isTrue),
    expect: () => [
      isA<ContactsExternalTabState>().having((s) => s.status, 'status', ContactsExternalTabStatus.inProgress),
      isA<ContactsExternalTabState>().having((s) => s.status, 'status', ContactsExternalTabStatus.success),
    ],
    verify: (_) => verify(() => syncRunner.runNow()).called(1),
  );

  blocTest<ContactsExternalTabBloc, ContactsExternalTabState>(
    'manual refresh failure is mapped without escaping the BLoC',
    setUp: () => when(() => syncRunner.runNow()).thenThrow(StateError('task was unregistered')),
    build: build,
    act: (bloc) async => expect(await bloc.refresh(), isFalse),
    expect: () => [
      isA<ContactsExternalTabState>().having((s) => s.status, 'status', ContactsExternalTabStatus.inProgress),
      isA<ContactsExternalTabState>().having((s) => s.status, 'status', ContactsExternalTabStatus.failure),
    ],
    verify: (_) => verify(() => syncRunner.runNow()).called(1),
  );
}
