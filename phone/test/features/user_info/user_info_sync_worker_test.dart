import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/user_info/user_info.dart';
import 'package:webtrit_phone/repositories/user_info/user_repository.dart';

class _MockUserLocalDatasource extends Mock implements UserLocalDatasource {}

class _MockUserRemoteDatasource extends Mock implements UserRemoteDatasource {}

const _cachedUser = UserInfo(
  numbers: Numbers(main: '1000'),
  balance: Balance(amount: 10),
);
const _updatedUser = UserInfo(
  numbers: Numbers(main: '1000'),
  balance: Balance(amount: 20),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => registerFallbackValue(_cachedUser));

  group('UserInfoSyncWorker', () {
    late _MockUserLocalDatasource local;
    late _MockUserRemoteDatasource remote;
    late UserRepository repository;
    late UserInfoSyncWorker worker;
    late UserInfo cached;

    setUp(() {
      cached = _cachedUser;
      local = _MockUserLocalDatasource();
      remote = _MockUserRemoteDatasource();
      when(() => local.getInfo()).thenAnswer((_) => cached);
      when(() => local.setInfo(_updatedUser)).thenAnswer((_) async => cached = _updatedUser);
      when(() => remote.getInfo()).thenAnswer((_) async => _updatedUser);
      repository = UserRepository(localDatasource: local, remoteDatasource: remote);
      worker = UserInfoSyncWorker(userRepository: repository);
    });

    tearDown(() => worker.dispose());

    test('refresh waits for persistence before publishing and completing', () async {
      final persisted = Completer<void>();
      when(() => local.setInfo(_updatedUser)).thenAnswer((_) async {
        await persisted.future;
        cached = _updatedUser;
      });
      final updates = <UserInfo>[];
      final subscription = repository.getAndListen().listen(updates.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      var completed = false;
      final refresh = worker.refresh().then((_) => completed = true);
      await pumpEventQueue();

      verify(() => local.setInfo(_updatedUser)).called(1);
      expect(completed, isFalse);
      expect(repository.getLocalInfo(), _cachedUser);
      expect(updates, [_cachedUser]);

      persisted.complete();
      await refresh;
      await pumpEventQueue();

      expect(repository.getLocalInfo(), _updatedUser);
      expect(updates, [_cachedUser, _updatedUser]);
    });

    test('equal remote data completes without another write or stream update', () async {
      final unchanged = UserInfo(numbers: _cachedUser.numbers, balance: _cachedUser.balance);
      when(() => remote.getInfo()).thenAnswer((_) async => unchanged);
      final updates = <UserInfo>[];
      final subscription = repository.getAndListen().listen(updates.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();
      clearInteractions(local);

      await worker.refresh();
      await pumpEventQueue();

      expect(repository.getLocalInfo(), _cachedUser);
      expect(updates, [_cachedUser]);
      verifyNever(() => local.setInfo(unchanged));
      verify(() => remote.getInfo()).called(1);
    });

    for (final failureSource in ['remote', 'persistence']) {
      test('$failureSource failure preserves the original error and cached stream, then recovers', () async {
        final error = Exception('$failureSource failed');
        final stackTrace = StackTrace.fromString('$failureSource failure origin');
        if (failureSource == 'remote') {
          when(() => remote.getInfo()).thenAnswer((_) => Future<UserInfo>.error(error, stackTrace));
        } else {
          when(() => local.setInfo(_updatedUser)).thenAnswer((_) => Future<void>.error(error, stackTrace));
        }
        final updates = <UserInfo>[];
        final streamErrors = <Object>[];
        final subscription = repository.getAndListen().listen(updates.add, onError: streamErrors.add);
        addTearDown(subscription.cancel);
        await pumpEventQueue();

        await worker.refresh().then<void>(
          (_) => fail('A failed refresh must not complete normally.'),
          onError: (Object actualError, StackTrace actualStackTrace) {
            expect(actualError, same(error));
            expect(actualStackTrace, same(stackTrace));
          },
        );
        await pumpEventQueue();

        expect(repository.getLocalInfo(), _cachedUser);
        expect(updates, [_cachedUser]);
        expect(streamErrors, isEmpty);
        if (failureSource == 'remote') verifyNever(() => local.setInfo(_updatedUser));

        when(() => remote.getInfo()).thenAnswer((_) async => _updatedUser);
        when(() => local.setInfo(_updatedUser)).thenAnswer((_) async => cached = _updatedUser);
        await worker.refresh();
        await pumpEventQueue();

        expect(repository.getLocalInfo(), _updatedUser);
        expect(updates, [_cachedUser, _updatedUser]);
        expect(streamErrors, isEmpty);
      });
    }

    test('refresh after disposal is rejected before fetching', () async {
      await worker.dispose();
      await worker.dispose();

      expect(worker.isActive, isFalse);
      await expectLater(worker.refresh(), throwsStateError);
      verifyNever(() => remote.getInfo());
    });

    test('disposal during a fetch fails the cycle without persisting', () async {
      final fetched = Completer<UserInfo>();
      when(() => remote.getInfo()).thenAnswer((_) => fetched.future);

      final refresh = worker.refresh();
      await pumpEventQueue();
      await worker.dispose();
      fetched.complete(_updatedUser);

      await expectLater(refresh, throwsStateError);
      verifyNever(() => local.setInfo(any()));
      expect(repository.getLocalInfo(), _cachedUser);
    });
  });
}
