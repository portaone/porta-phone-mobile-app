import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockSmsRepository extends Mock implements SmsRepository {}

class _MockContactsRepository extends Mock implements ContactsRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockSmsRepository smsRepository;
  late StreamController<List<Contact>> contacts;
  late Completer<List<String>> userNumbers;
  late SmsConversationBuilderCubit cubit;

  setUp(() async {
    smsRepository = _MockSmsRepository();
    final contactsRepository = _MockContactsRepository();
    contacts = StreamController<List<Contact>>();
    userNumbers = Completer<List<String>>();
    when(() => contactsRepository.watchContacts('')).thenAnswer((_) => contacts.stream);
    when(() => smsRepository.getUserSmsNumbers()).thenAnswer((_) => userNumbers.future);

    cubit = SmsConversationBuilderCubit(smsRepository, contactsRepository, openSmsDialog: (_, _, _) {});
    contacts.add(const []);
    await cubit.stream.firstWhere((state) => state is SmsCBCommon);
  });

  tearDown(() async {
    await cubit.close();
    await contacts.close();
  });

  // The user's numbers are read after the tap; the sheet goes on meanwhile.
  group('a number confirmed while the user numbers are read', () {
    test('asks which number to send from without losing what changed meanwhile', () async {
      cubit.onConfirm('+12025550103', null);
      cubit.setSearchFilter('anna');

      userNumbers.complete(['+12025550101', '+12025550102']);
      final asked = await cubit.stream.firstWhere((state) => state is SmsCBUserNumberConfirmationNeeded);

      expect((asked as SmsCBUserNumberConfirmationNeeded).searchFilter, 'anna');
    });

    test('does nothing once the sheet is closed', () async {
      cubit.onConfirm('+12025550103', null);
      await cubit.close();

      userNumbers.complete(['+12025550101', '+12025550102']);
      // A late emit on the closed cubit would fail the test from its zone.
      await Future<void>.delayed(Duration.zero);
    });
  });
}
