import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/user_info/user_info.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

class MockUserRepository extends Mock implements UserRepository {}

class MockPollingTaskRunner extends Mock implements PollingTaskRunner {}

void main() {
  late MockUserRepository userRepository;
  late MockPollingTaskRunner syncRunner;
  late StreamController<UserInfo> updates;

  setUp(() {
    userRepository = MockUserRepository();
    syncRunner = MockPollingTaskRunner();
    updates = StreamController<UserInfo>.broadcast();
    when(() => userRepository.getAndListen()).thenAnswer((_) => updates.stream);
    when(() => syncRunner.runNow()).thenAnswer((_) async {});
  });

  tearDown(() => updates.close());

  UserInfoCubit build() => UserInfoCubit(userRepository, syncRunner: syncRunner);

  test('refresh runs the shared polling task and reports whether the cycle went through', () async {
    for (final (name, Future<void> Function() runNow, ok) in <(String, Future<void> Function(), bool)>[
      ('success', () async {}, true),
      ('sync throw', () => throw StateError('task was unregistered'), false),
      ('async error', () => Future<void>.error(StateError('backend unavailable')), false),
    ]) {
      when(() => syncRunner.runNow()).thenAnswer((_) => runNow());
      final cubit = build();

      expect(await cubit.refresh(), ok, reason: name);
      verify(() => syncRunner.runNow()).called(1);
      await cubit.close();
    }
  });
}
