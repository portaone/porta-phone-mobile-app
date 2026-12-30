import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

Contact _bob({bool? registered}) => Contact(
  id: 7,
  sourceType: ContactSourceType.external,
  sourceId: 'bob',
  kind: ContactKind.visible,
  firstName: 'Bob',
  isCurrentUser: false,
  registered: registered,
  phones: const [ContactPhone(id: 1, number: '12025550102', label: 'work', favorite: false)],
);

void main() {
  late StreamController<List<Contact>> contacts;
  late ConversationsSearchCubit cubit;

  setUp(() {
    contacts = StreamController();
    final repository = _MockContactsRepository();
    when(() => repository.watchContactsWithPhones()).thenAnswer((_) => contacts.stream);
    cubit = ConversationsSearchCubit(repository, debounceDuration: const Duration(milliseconds: 20));
  });

  tearDown(() => cubit.close());

  test('the query is taken once typing pauses', () async {
    cubit
      ..update('1')
      ..update('14');
    await pumpEventQueue();
    expect(cubit.state.query, '');

    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(cubit.state.query, '14');
  });

  Future<void> search(String query) async {
    cubit.update(query);
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }

  test('a contact finds a chat member by name and an SMS number by the contact\'s name', () async {
    await search('BOB');
    contacts.add([_bob()]);
    await pumpEventQueue();

    final found = cubit.state;
    expect(found.inUser('bob'), isTrue);
    expect(found.inNumber('+12025550102'), isTrue);
    expect(found.inNumber('+12025550199'), isFalse);
  });

  test('a contact that changes only what the search does not read brings no new state', () async {
    await search('bob');
    contacts.add([_bob()]);
    await pumpEventQueue();
    final states = <ConversationsSearchState>[];
    final sub = cubit.stream.listen(states.add);

    contacts.add([_bob(registered: true)]);
    await pumpEventQueue();

    expect(states, isEmpty);
    await sub.cancel();
  });

  test('the contacts are watched only while there is a query', () async {
    expect(contacts.hasListener, isFalse);
    await search('bob');
    expect(contacts.hasListener, isTrue);
    await search('');
    expect(contacts.hasListener, isFalse);
    expect(cubit.state, ConversationsSearchState.none);
  });
}
