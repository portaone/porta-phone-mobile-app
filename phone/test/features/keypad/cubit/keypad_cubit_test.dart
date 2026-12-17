import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/call/utils/contact_resolver.dart';
import 'package:webtrit_phone/features/keypad/keypad.dart';
import 'package:webtrit_phone/models/models.dart';

class _MockContactResolver extends Mock implements ContactResolver {}

Contact _contact(String alias) =>
    Contact(id: 1, sourceType: ContactSourceType.external, kind: ContactKind.visible, aliasName: alias);

void main() {
  late _MockContactResolver resolver;

  setUp(() {
    resolver = _MockContactResolver();
  });

  // Past the 300ms keypad debounce window.
  const debounceWait = Duration(milliseconds: 400);

  test('resolves the typed number through ContactResolver and emits the contact', () {
    fakeAsync((async) {
      when(() => resolver.resolve('4')).thenAnswer((_) async => _contact('Dima4'));
      final cubit = KeypadCubit(resolver);

      cubit.setValue('4');
      async.elapse(debounceWait);

      verify(() => resolver.resolve('4')).called(1);
      expect(cubit.state.contact?.maybeName, 'Dima4');
      cubit.close();
      async.flushMicrotasks();
    });
  });

  test('does not resolve when the value is cleared', () {
    fakeAsync((async) {
      final cubit = KeypadCubit(resolver);

      cubit.setValue('   ');
      async.elapse(debounceWait);

      verifyNever(() => resolver.resolve(any()));
      cubit.close();
      async.flushMicrotasks();
    });
  });

  test('a lookup that answers after the number has changed is not shown under the new number', () {
    fakeAsync((async) {
      final slow = Completer<Contact?>();
      when(() => resolver.resolve('40')).thenAnswer((_) => slow.future);
      when(() => resolver.resolve('4+')).thenAnswer((_) async => null);
      final cubit = KeypadCubit(resolver);

      cubit.setValue('40');
      async.elapse(debounceWait);
      cubit.setValue('4+');
      async.elapse(debounceWait);

      slow.complete(_contact('Forty'));
      async.flushMicrotasks();

      expect(cubit.state.value, '4+');
      expect(cubit.state.contact, isNull);
      cubit.close();
      async.flushMicrotasks();
    });
  });
}
