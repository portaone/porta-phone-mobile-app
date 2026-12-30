import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockSmsRepository extends Mock implements SmsRepository {}

class _MockContactsRepository extends Mock implements ContactsRepository {}

const _me = '+12025550101';
const _myOther = '+12025550201';
const _janeHome = '+12025550143';
const _janeWork = '+12025550144';
const _bob = '+12025550105';
const _ann = '+12025550106';
const _myTollFree = '+18005550100';

final _jane = Contact(
  id: 2,
  sourceType: ContactSourceType.external,
  sourceId: 'c2',
  kind: ContactKind.visible,
  aliasName: 'Jane Smith',
  phones: const [
    ContactPhone(id: 20, number: _janeHome, label: kContactSmsLabel, favorite: false),
    ContactPhone(id: 21, number: _janeWork, label: kContactSmsLabel, favorite: false),
  ],
);

typedef _SmsOpened = (String userNumber, String recipientNumber, String? recipientId);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockSmsRepository smsRepository;
  late _MockContactsRepository contactsRepository;
  late StreamController<List<Contact>> contacts;
  late List<_SmsOpened> smsOpened;
  late List<List<String>> groupsOpened;
  late List<SmsConversationBuilderCubit> built;

  setUp(() {
    // The SIM's country is what a typed national number is read in.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('device_region'),
      (_) async => 'us',
    );
    smsRepository = _MockSmsRepository();
    contactsRepository = _MockContactsRepository();
    contacts = StreamController();
    smsOpened = [];
    groupsOpened = [];
    built = [];
    when(() => contactsRepository.watchContacts('')).thenAnswer((_) => contacts.stream);
    when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_me]);
  });

  tearDown(() async {
    for (final cubit in built) {
      if (!cubit.isClosed) await cubit.close();
    }
    await contacts.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('device_region'),
      null,
    );
  });

  /// A builder with its contacts loaded; [maxRecipients] is what the screen
  /// passes from the core's system-info, [groups] whether it offers groups and
  /// [senderRules] which of the user's numbers may send what.
  Future<SmsConversationBuilderCubit> start({
    int maxRecipients = 10,
    bool groups = true,
    SmsSenderRules senderRules = SmsSenderRules.any,
  }) async {
    final cubit = SmsConversationBuilderCubit(
      smsRepository,
      contactsRepository,
      openSmsDialog: (user, recipient, id) => smsOpened.add((user, recipient, id)),
      openGroupDraft: groups ? groupsOpened.add : null,
      maxRecipients: maxRecipients,
      senderRules: senderRules,
    );
    built.add(cubit);
    contacts.add([_jane]);
    // The contacts are debounced by 250 ms before the first common state.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(cubit.state, isA<SmsCBCommon>());
    return cubit;
  }

  SmsCBCommon common(SmsConversationBuilderCubit cubit) => cubit.state as SmsCBCommon;

  List<String> picked(SmsConversationBuilderCubit cubit) => [for (final r in common(cubit).recipients) r.number];

  Future<SmsConversationBuilderCubit> inGroupMode({int maxRecipients = 10}) async {
    final cubit = await start(maxRecipients: maxRecipients);
    cubit.onCreateGroupChosen();
    return cubit;
  }

  Future<void> pick(SmsConversationBuilderCubit cubit, String number, [String? id]) async {
    cubit.onConfirm(number, id);
    await pumpEventQueue();
  }

  group('entering group mode', () {
    test('Create group starts picking with no recipient and keeps what is typed', () async {
      final cubit = await start();
      cubit.setSearchFilter('Jane');

      cubit.onCreateGroupChosen();

      expect(common(cubit).groupMode, isTrue);
      expect(common(cubit).recipients, isEmpty);
      expect(common(cubit).searchFilter, 'Jane');
    });

    test('Create group does nothing where the core offers no groups', () async {
      final cubit = await start(groups: false);
      expect(cubit.groupsEnabled, isFalse);

      cubit.onCreateGroupChosen();

      expect(common(cubit).groupMode, isFalse);
    });

    test('Create group does nothing where the limit of system-info is below two recipients', () async {
      final cubit = await start(maxRecipients: 1);
      expect(cubit.groupsEnabled, isFalse);

      cubit.onCreateGroupChosen();

      expect(common(cubit).groupMode, isFalse);
    });

    test('outside group mode a tap on a number opens its SMS conversation at once', () async {
      final cubit = await start();

      await pick(cubit, _janeHome, 'c2');

      expect(smsOpened, [(_me, _janeHome, 'c2')]);
      expect(common(cubit).recipients, isEmpty);
    });
  });

  group('picking', () {
    test('in group mode a tap picks the number instead of opening a conversation, and empties the search', () async {
      final cubit = await inGroupMode();
      cubit.setSearchFilter('Jane');

      await pick(cubit, _janeHome, 'c2');

      expect(smsOpened, isEmpty);
      expect(common(cubit).recipients, [(number: _janeHome, id: 'c2')]);
      expect(common(cubit).searchFilter, '');
    });

    test('two numbers of one contact are two recipients, and unpicking one keeps the other', () async {
      final cubit = await inGroupMode();

      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _janeWork, 'c2');
      expect(common(cubit).recipients, [(number: _janeHome, id: 'c2'), (number: _janeWork, id: 'c2')]);

      cubit.removeRecipient(_janeHome);
      expect(common(cubit).recipients, [(number: _janeWork, id: 'c2')]);
    });

    test('a number picked again, written with or without the plus, stays one recipient', () async {
      final cubit = await inGroupMode();

      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _janeHome.substring(1), null);

      expect(picked(cubit), [_janeHome]);
    });

    test('a typed number is picked by Add, and the field empties', () async {
      final cubit = await inGroupMode();
      // The SIM's country comes over a platform channel; let it answer first.
      await pumpEventQueue();
      cubit.setSearchFilter('2025550106');
      expect(common(cubit).parsedNumber, _ann);

      cubit.onConfirmByParsedNumber();
      await pumpEventQueue();

      expect(picked(cubit), [_ann]);
      expect((common(cubit).searchFilter, common(cubit).parsedNumber), ('', ''));
    });

    test('the user own number is refused in group mode too, and back returns to the picks', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');

      await pick(cubit, _me);
      final refused = cubit.state;
      expect(refused, isA<SmsCBWrongNumberSelected>());
      expect((refused as SmsCBWrongNumberSelected).recipientNumber, _me);

      cubit.onBackToCommon();
      expect(cubit.state.runtimeType, SmsCBCommon);
      expect(common(cubit).groupMode, isTrue);
      expect(picked(cubit), [_janeHome]);
    });

    test('a number that is not a phone number is refused and picks nothing', () async {
      final cubit = await inGroupMode();

      await pick(cubit, '123');

      expect(cubit.state, isA<SmsCBWrongNumberSelected>());
      expect(common(cubit).recipients, isEmpty);
    });

    test('picks stop at the max recipients of system-info; unpicking one makes room again', () async {
      final cubit = await inGroupMode(maxRecipients: 2);

      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _janeWork, 'c2');
      await pick(cubit, _bob);
      expect(picked(cubit), [_janeHome, _janeWork]);

      cubit.removeRecipient(_janeWork);
      await pick(cubit, _bob);
      expect(picked(cubit), [_janeHome, _bob]);
    });

    test('a pick removed while the user numbers load is not brought back', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      final numbers = Completer<List<String>>();
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) => numbers.future);

      cubit.onConfirm(_bob, null);
      cubit.removeRecipient(_janeHome);
      numbers.complete([_me]);
      await pumpEventQueue();

      expect(picked(cubit), [_bob]);
    });
  });

  group('going back', () {
    test('back from the group drops the picks and a tap opens an SMS again', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);

      cubit.onBackFromGroup();

      expect(common(cubit).groupMode, isFalse);
      expect(common(cubit).recipients, isEmpty);
      await pick(cubit, _ann);
      expect(smsOpened, [(_me, _ann, null)]);
    });
  });

  group('Next', () {
    test('with two recipients or more it opens the group of the user number and the picks', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);

      await cubit.onConfirmRecipients();

      expect(groupsOpened, [
        [_me, _janeHome, _bob],
      ]);
      expect(smsOpened, isEmpty);
    });

    // The view keeps Next disabled below two recipients; what the cubit does
    // with one is the fallback should it be called anyway.
    test('with a single recipient it is an SMS conversation after all', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');

      await cubit.onConfirmRecipients();

      expect(smsOpened, [(_me, _janeHome, 'c2')]);
      expect(groupsOpened, isEmpty);
    });

    test('with no recipient it does nothing', () async {
      final cubit = await inGroupMode();

      await cubit.onConfirmRecipients();

      expect(smsOpened, isEmpty);
      expect(groupsOpened, isEmpty);
      verifyNever(() => smsRepository.getUserSmsNumbers());
    });

    test('with several user numbers it asks which to send from, then opens the group from that one', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_me, _myOther]);
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);

      await cubit.onConfirmRecipients();
      final asking = cubit.state as SmsCBUserNumberConfirmationNeeded;
      expect(asking.userNumbers, [_me, _myOther]);
      expect(asking.groupRecipients, [_janeHome, _bob]);
      expect(groupsOpened, isEmpty);

      cubit.onConfirmUserNumber(_myOther);

      expect(groupsOpened, [
        [_myOther, _janeHome, _bob],
      ]);
    });

    test('back from asking the sender number keeps group mode and the picks', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_me, _myOther]);
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);
      await cubit.onConfirmRecipients();

      cubit.onBackToCommon();

      expect(cubit.state.runtimeType, SmsCBCommon);
      expect(common(cubit).groupMode, isTrue);
      expect(picked(cubit), [_janeHome, _bob]);
    });

    test('a pick removed while the user numbers load is left out of what opens', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);
      await pick(cubit, _ann);
      final numbers = Completer<List<String>>();
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) => numbers.future);

      final next = cubit.onConfirmRecipients();
      cubit.removeRecipient(_ann);
      numbers.complete([_me]);
      await next;

      expect(groupsOpened, [
        [_me, _janeHome, _bob],
      ]);
    });

    test('closed while the user numbers load, Next and a pick open and emit nothing', () async {
      final cubit = await inGroupMode();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);
      final numbers = Completer<List<String>>();
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) => numbers.future);

      final next = cubit.onConfirmRecipients();
      cubit.onConfirm(_ann, null);
      await cubit.close();
      numbers.complete([_me]);
      await next;
      await pumpEventQueue();

      // An emit after close would have thrown here as an uncaught error.
      expect(smsOpened, isEmpty);
      expect(groupsOpened, isEmpty);
    });
  });

  group('toll-free senders', () {
    const noTollFreeSms = SmsSenderRules(smsTollFree: false);
    const noTollFreeGroups = SmsSenderRules(groupMmsTollFree: false);

    test('a toll-free number may send as before where the core says nothing', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_myTollFree]);
      final cubit = await start();

      await pick(cubit, _janeHome, 'c2');

      expect(smsOpened, [(_myTollFree, _janeHome, 'c2')]);
    });

    test('the only number, when it may not send SMS, is not picked by itself: it is offered disabled', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_myTollFree]);
      final cubit = await start(senderRules: noTollFreeSms);

      await pick(cubit, _janeHome, 'c2');

      expect(smsOpened, isEmpty);
      final asking = cubit.state as SmsCBUserNumberConfirmationNeeded;
      expect(asking.userNumbers, [_myTollFree]);
      expect(asking.blockedUserNumbers, [_myTollFree]);

      cubit.onConfirmUserNumber(_myTollFree);

      expect(smsOpened, isEmpty);
      expect(cubit.state.runtimeType, SmsCBCommon);
    });

    test('with several numbers the one that may not send SMS is offered disabled, another opens', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_myTollFree, _me]);
      final cubit = await start(senderRules: noTollFreeSms);

      await pick(cubit, _janeHome, 'c2');
      final asking = cubit.state as SmsCBUserNumberConfirmationNeeded;
      expect(asking.blockedUserNumbers, [_myTollFree]);
      expect(smsOpened, isEmpty);

      cubit.onConfirmUserNumber(_me);

      expect(smsOpened, [(_me, _janeHome, 'c2')]);
    });

    test('Create group is blocked when no number of the user may start a group', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_myTollFree]);
      final cubit = await start(senderRules: noTollFreeGroups);

      expect(common(cubit).groupStartBlocked, isTrue);
      cubit.onCreateGroupChosen();

      expect(common(cubit).groupMode, isFalse);
    });

    test('a number kept from groups may still send SMS', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_myTollFree]);
      final cubit = await start(senderRules: noTollFreeGroups);

      await pick(cubit, _janeHome, 'c2');

      expect(smsOpened, [(_myTollFree, _janeHome, 'c2')]);
    });

    test('Create group stays where one number may start a group, and Next offers the other disabled', () async {
      when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) async => [_myTollFree, _me]);
      final cubit = await start(senderRules: noTollFreeGroups);
      expect(common(cubit).groupStartBlocked, isFalse);

      cubit.onCreateGroupChosen();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);
      await cubit.onConfirmRecipients();

      final asking = cubit.state as SmsCBUserNumberConfirmationNeeded;
      expect(asking.groupRecipients, [_janeHome, _bob]);
      expect(asking.blockedUserNumbers, [_myTollFree]);
      expect(groupsOpened, isEmpty);

      cubit.onConfirmUserNumber(_me);

      expect(groupsOpened, [
        [_me, _janeHome, _bob],
      ]);
    });

    test('a group started before the numbers were read is not opened from a number kept from groups', () async {
      // The first read, the one at the start, answers only once the group is picked.
      final first = Completer<List<String>>();
      var reads = 0;
      when(() => smsRepository.getUserSmsNumbers())
          .thenAnswer((_) => reads++ == 0 ? first.future : Future.value([_myTollFree]));
      final cubit = await start(senderRules: noTollFreeGroups);
      cubit.onCreateGroupChosen();
      await pick(cubit, _janeHome, 'c2');
      await pick(cubit, _bob);
      first.complete([_myTollFree]);
      await pumpEventQueue();

      await cubit.onConfirmRecipients();

      expect(groupsOpened, isEmpty);
      expect((cubit.state as SmsCBUserNumberConfirmationNeeded).blockedUserNumbers, [_myTollFree]);
    });
  });
}
