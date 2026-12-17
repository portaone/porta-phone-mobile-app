import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

// Forwarding is the one operation that writes into somebody else's mailbox, so
// what it must NOT do locally matters as much as what it sends.
void main() {
  late AppDatabase appDatabase;
  late _Client client;
  late VoicemailRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(const api.RequestOptions());
    registerFallbackValue(api.VoicemailFolder.inbox);
  });

  setUp(() async {
    appDatabase = AppDatabase(NativeDatabase.memory());
    client = _Client();
    when(
      () => client.getUserVoicemailList(
        any(),
        folder: any(named: 'folder'),
        locale: any(named: 'locale'),
      ),
    ).thenAnswer((_) async => const api.UserVoicemailListResponse(hasNewMessages: false, items: []));
    repository = VoicemailRepositoryImpl(
      webtritApiClient: client,
      token: 'token',
      appDatabase: appDatabase,
      trashSupported: true,
    );
    await pumpEventQueue();
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('each forward carries a key of its own', () async {
    final keys = <String>[];
    when(
      () => client.forwardUserVoicemail(
        any(),
        any(),
        toUserId: any(named: 'toUserId'),
        idempotencyKey: any(named: 'idempotencyKey'),
        locale: any(named: 'locale'),
        options: any(named: 'options'),
      ),
    ).thenAnswer((invocation) async {
      keys.add(invocation.namedArguments[#idempotencyKey] as String);
      return 'fwd_1';
    });

    await repository.forwardVoicemail('vm-1', toUserId: '1');
    await repository.forwardVoicemail('vm-1', toUserId: '2');

    // Two deliberate forwards are two messages, so they must not share a key -
    // reusing one is how a retry is told apart from a new send.
    expect(keys, hasLength(2));
    expect(keys.first, isNotEmpty);
    expect(keys.first, isNot(keys.last));
  });
}

class _Client extends Mock implements api.WebtritApiClient {}
