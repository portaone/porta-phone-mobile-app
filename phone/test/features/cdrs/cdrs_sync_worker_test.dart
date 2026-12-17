import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/cdrs/cdrs.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

class MockCdrsLocalRepository extends Mock implements CdrsLocalRepository {}

class MockCdrsRemoteRepository extends Mock implements CdrsRemoteRepository {}

class MockCdrsSyncWorker extends Mock implements CdrsSyncWorker {}

class MockPollingTaskHandle extends Mock implements PollingTaskHandle {}

class MockPollingService extends Mock implements PollingService {}

class FakePollingRegistration extends Fake implements PollingRegistration {}

CdrRecord _record(String id, int minute) => CdrRecord(
  callId: id,
  direction: CallDirection.incoming,
  status: CdrStatus.accepted,
  callee: '1000',
  calleeNumber: '1000',
  caller: '2000',
  callerNumber: '2000',
  connectTime: DateTime.utc(2026, 1, 1, 0, minute),
  disconnectTime: DateTime.utc(2026, 1, 1, 0, minute, 10),
  disconnectReason: 'normal',
  duration: const Duration(seconds: 10),
);

CdrHistoryPage _page(List<CdrRecord> records, {int? itemsTotal}) =>
    CdrHistoryPage(records: records, itemsTotal: itemsTotal);

/// Fixed slices, so a test says which slice it is answering rather than
/// depending on how the deployment is configured.
const _windows = HistoryWindows(
  firstWidth: Duration(days: 7),
  maxWidth: Duration(days: 90),
  horizon: Duration(days: 365),
);

void main() {
  setUpAll(() => registerFallbackValue(FakePollingRegistration()));

  late MockCdrsLocalRepository localRepository;
  late MockCdrsRemoteRepository remoteRepository;
  late CdrsSyncWorker worker;

  setUp(() {
    localRepository = MockCdrsLocalRepository();
    remoteRepository = MockCdrsRemoteRepository();
    worker = CdrsSyncWorker(localRepository, remoteRepository, pageSize: 2, historyWindows: _windows);

    when(() => localRepository.upsertCdrs(any())).thenAnswer((_) async {});
    when(() => localRepository.getLastSyncTime()).thenAnswer((_) async => null);
    when(() => localRepository.markSyncCompleted(any())).thenAnswer((_) async {});
    when(() => localRepository.getHistoryWalkedTo()).thenAnswer((_) async => null);
    when(() => localRepository.markHistoryWalkedTo(any())).thenAnswer((_) async {});
    when(() => localRepository.notifyInitialSyncFailed()).thenAnswer((_) async {});
    when(() => localRepository.getHistory(limit: 1)).thenAnswer((_) async => const []);
    when(
      () => localRepository.replaceAfterClear(
        any(),
        syncedAt: any(named: 'syncedAt'),
        archiveHidden: any(named: 'archiveHidden'),
      ),
    ).thenAnswer((_) async {});
  });

  tearDown(() => worker.dispose());

  group('CdrsSyncWorker.refresh', () {
    test('stores the newest page it finds and marks the completed cycle', () async {
      final newer = _record('newer', 2);
      final older = _record('older', 1);
      final completedAt = DateTime.utc(2026, 1, 2);
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => null);
      _answerWindows(remoteRepository, [
        [newer, older],
      ]);

      await withClock(Clock.fixed(completedAt), worker.refresh);

      expect(_windowsAsked(remoteRepository), 1, reason: 'the first slice held records, so the walk stops there');
      verify(() => localRepository.upsertCdrs([older, newer])).called(1);
      verify(() => localRepository.markSyncCompleted(completedAt)).called(1);
      verifyNever(() => localRepository.notifyInitialSyncFailed());
    });

    test('walks past the days that hold nothing and records every slice it walked', () async {
      // The reason the cycle walks at all: a request that names no range is
      // answered about recent history alone, so a first launch after a quiet
      // week used to store an empty list and call it a day.
      final found = _record('older-than-two-weeks', 1);
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => null);
      _answerWindows(remoteRepository, [
        [],
        [],
        [found],
      ]);

      await worker.refresh();

      expect(_windowsAsked(remoteRepository), 3);
      verify(() => localRepository.upsertCdrs([found])).called(1);

      // The cycle and the lists share one archive and one cache; days this
      // walked are days nobody needs to ask about a second time.
      final marked = verify(() => localRepository.markHistoryWalkedTo(captureAny())).captured.cast<DateTime>();
      expect(marked, hasLength(3), reason: 'two empty slices and the page that ended the walk');
      expect(marked.last, found.connectTime, reason: 'the rest of that slice is still for a list to walk');
      expect(marked[1].isBefore(marked[0]), isTrue, reason: 'each empty slice moved it further back');
    });

    test('marks a successful initial cycle even when the whole horizon is empty', () async {
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => null);
      _answerWindows(remoteRepository, const []);

      await worker.refresh();

      expect(_windowsAsked(remoteRepository), 7, reason: 'a year of silence is seven slices');
      verifyNever(() => localRepository.upsertCdrs(any()));
      verify(() => localRepository.markSyncCompleted(any())).called(1);
    });

    test('an account that stays empty is asked about the most recent slice only', () async {
      // Nothing to be incremental from, but no reason to re-walk the archive
      // every five minutes either.
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => null);
      when(() => localRepository.getLastSyncTime()).thenAnswer((_) async => DateTime.utc(2026, 1, 1));
      _answerWindows(remoteRepository, const []);

      await worker.refresh();

      expect(_windowsAsked(remoteRepository), 1);
    });

    test('with the walk switched off the first cycle asks for no range at all', () async {
      final worker = CdrsSyncWorker(
        localRepository,
        remoteRepository,
        pageSize: 2,
        historyWindows: const HistoryWindows(
          firstWidth: Duration(days: 7),
          maxWidth: Duration(days: 90),
          horizon: Duration.zero,
        ),
      );
      addTearDown(worker.dispose);
      final record = _record('1', 1);
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => null);
      when(() => remoteRepository.getHistory(page: 1, limit: 2)).thenAnswer((_) async => _page([record]));

      await worker.refresh();

      verify(() => remoteRepository.getHistory(page: 1, limit: 2)).called(1);
      verify(() => localRepository.upsertCdrs([record])).called(1);
    });

    test('drains incremental pages in order and stops after a partial page', () async {
      final lastUpdate = DateTime.utc(2026, 1, 1);
      final page1 = [_record('4', 4), _record('3', 3)];
      final page2 = [_record('2', 2)];
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => lastUpdate);
      when(
        () => remoteRepository.getHistory(
          timeFrom: lastUpdate,
          page: any(named: 'page'),
          limit: 2,
        ),
      ).thenAnswer((invocation) async {
        return switch (invocation.namedArguments[#page]) {
          1 => _page(page1),
          2 => _page(page2),
          _ => throw StateError('Unexpected page'),
        };
      });

      await worker.refresh();

      verifyInOrder([
        () => remoteRepository.getHistory(timeFrom: lastUpdate, page: 1, limit: 2),
        () => remoteRepository.getHistory(timeFrom: lastUpdate, page: 2, limit: 2),
        () => localRepository.upsertCdrs([...page2.reversed, ...page1.reversed]),
      ]);
      verifyNever(() => remoteRepository.getHistory(timeFrom: lastUpdate, page: 3, limit: 2));
    });

    test('reads again the calls of the revisit window, so a recording added later lands', () async {
      final revisiting = CdrsSyncWorker(
        localRepository,
        remoteRepository,
        pageSize: 2,
        historyWindows: _windows,
        revisit: const Duration(minutes: 10),
      );
      addTearDown(revisiting.dispose);
      final earlier = _record('earlier', 3);
      final newest = _record('newest', 4);
      final earlierRecorded = CdrRecord(
        callId: earlier.callId,
        direction: earlier.direction,
        status: earlier.status,
        callee: earlier.callee,
        calleeNumber: earlier.calleeNumber,
        caller: earlier.caller,
        callerNumber: earlier.callerNumber,
        connectTime: earlier.connectTime,
        disconnectTime: earlier.disconnectTime,
        disconnectReason: earlier.disconnectReason,
        duration: earlier.duration,
        recordingId: 'recorded',
      );
      final from = newest.connectTime.subtract(const Duration(minutes: 10));
      when(() => localRepository.getEarliestStartOfCallsEndedSince(from)).thenAnswer((_) async => earlier.connectTime);
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => newest.connectTime);
      when(() => localRepository.getHistory(limit: 1)).thenAnswer((_) async => [newest]);
      when(() => remoteRepository.getHistory(timeFrom: from, page: 1, limit: 2))
          .thenAnswer((_) async => _page([newest, earlierRecorded]));
      when(() => remoteRepository.getHistory(timeFrom: from, page: 2, limit: 2)).thenAnswer((_) async => _page([]));

      await revisiting.refresh();

      verify(() => localRepository.upsertCdrs([earlierRecorded, newest])).called(1);
    });

    test('a long call that ended in the revisit window is asked for from its start', () async {
      final revisiting = CdrsSyncWorker(
        localRepository,
        remoteRepository,
        pageSize: 2,
        historyWindows: _windows,
        revisit: const Duration(minutes: 10),
      );
      addTearDown(revisiting.dispose);
      // A call of 40 minutes, then a short one right after it.
      final long = _record('long', 1);
      final redial = _record('redial', 42);
      final window = redial.connectTime.subtract(const Duration(minutes: 10));
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => redial.connectTime);
      when(() => localRepository.getEarliestStartOfCallsEndedSince(window)).thenAnswer((_) async => long.connectTime);
      when(() => localRepository.getHistory(limit: 1)).thenAnswer((_) async => [redial]);
      when(() => remoteRepository.getHistory(timeFrom: long.connectTime, page: 1, limit: 2))
          .thenAnswer((_) async => _page([redial]));

      await revisiting.refresh();

      verify(() => remoteRepository.getHistory(timeFrom: long.connectTime, page: 1, limit: 2)).called(1);
    });

    test('requests a terminating empty page after an exact number of full pages', () async {
      final lastUpdate = DateTime.utc(2026, 1, 1);
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => lastUpdate);
      when(
        () => remoteRepository.getHistory(
          timeFrom: lastUpdate,
          page: any(named: 'page'),
          limit: 2,
        ),
      ).thenAnswer((invocation) async {
        return switch (invocation.namedArguments[#page]) {
          1 => _page([_record('4', 4), _record('3', 3)]),
          2 => _page([_record('2', 2), _record('1', 1)]),
          3 => const CdrHistoryPage.empty(),
          _ => throw StateError('Unexpected page'),
        };
      });

      await worker.refresh();

      verifyInOrder([
        () => remoteRepository.getHistory(timeFrom: lastUpdate, page: 1, limit: 2),
        () => remoteRepository.getHistory(timeFrom: lastUpdate, page: 2, limit: 2),
        () => remoteRepository.getHistory(timeFrom: lastUpdate, page: 3, limit: 2),
      ]);
    });

    test('does not advance local history when a later incremental page fails', () async {
      final lastUpdate = DateTime.utc(2026, 1, 1);
      final error = Exception('page 2 failed');
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => lastUpdate);
      when(
        () => remoteRepository.getHistory(
          timeFrom: lastUpdate,
          page: any(named: 'page'),
          limit: 2,
        ),
      ).thenAnswer((invocation) async {
        if (invocation.namedArguments[#page] == 1) {
          return _page([_record('2', 2), _record('1', 1)]);
        }
        throw error;
      });

      await expectLater(worker.refresh(), throwsA(same(error)));

      verifyNever(() => localRepository.upsertCdrs(any()));
      verifyNever(() => localRepository.markSyncCompleted(any()));
      verify(() => localRepository.notifyInitialSyncFailed()).called(1);
    });

    test('uses the persisted marker as source of truth after a cache wipe', () async {
      final lastUpdate = DateTime.utc(2026, 1, 1);
      var markerRead = 0;
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => lastUpdate);
      when(() => remoteRepository.getHistory(timeFrom: lastUpdate, page: 1, limit: 2))
          .thenAnswer((_) async => const CdrHistoryPage.empty());
      when(() => localRepository.getLastSyncTime()).thenAnswer((_) async {
        markerRead++;
        return markerRead == 1 ? DateTime.utc(2026, 1, 1) : null;
      });

      await worker.refresh();
      verifyNever(() => localRepository.markSyncCompleted(any()));

      await worker.refresh();
      verify(() => localRepository.markSyncCompleted(any())).called(1);
    });

    for (final source in ['remote', 'local persistence']) {
      test('reports and rethrows a $source failure without marking success', () async {
        final error = Exception('$source failed');
        final stackTrace = StackTrace.current;
        when(() => localRepository.getLastUpdate()).thenAnswer((_) async => null);
        if (source == 'remote') {
          when(
            () => remoteRepository.getHistory(
              timeFrom: any(named: 'timeFrom'),
              timeTo: any(named: 'timeTo'),
              page: 1,
              limit: 2,
            ),
          ).thenAnswer((_) => Future<CdrHistoryPage>.error(error, stackTrace));
        } else {
          _answerWindows(remoteRepository, [
            [_record('1', 1)],
          ]);
          when(() => localRepository.upsertCdrs(any())).thenThrow(error);
        }

        Object? caughtError;
        StackTrace? caughtStackTrace;
        try {
          await worker.refresh();
        } catch (error, stackTrace) {
          caughtError = error;
          caughtStackTrace = stackTrace;
        }

        expect(caughtError, same(error));
        if (source == 'remote') expect(caughtStackTrace, same(stackTrace));
        verify(() => localRepository.notifyInitialSyncFailed()).called(1);
        verifyNever(() => localRepository.markSyncCompleted(any()));
      });
    }

    test('a notification failure never masks the original cycle failure', () async {
      final syncError = Exception('sync failed');
      when(() => localRepository.getLastUpdate()).thenThrow(syncError);
      when(() => localRepository.notifyInitialSyncFailed()).thenThrow(Exception('notification failed'));

      await expectLater(worker.refresh(), throwsA(same(syncError)));
    });

    test('rejects refresh after disposal', () async {
      await worker.dispose();

      await expectLater(worker.refresh(), throwsA(isA<StateError>()));
      expect(worker.isActive, isFalse);
      verifyNever(() => localRepository.getLastUpdate());
    });
  });

  group('CdrsSyncWorker.refresh after a history clear', () {
    // A clear on another device reaches this one only through what the
    // backend stops returning: the newest stored record comes back while the
    // history is intact and does not once it was cleared. Missing from the
    // incremental pages, it is asked for in a range from its connect time to
    // its disconnect time and a margin either side.
    final newestStored = _record('newest-stored', 10);
    final lastUpdate = newestStored.connectTime;
    final checkFrom = lastUpdate.subtract(CdrsSyncWorker.clearCheckMargin);
    final checkTo = newestStored.disconnectTime.add(CdrsSyncWorker.clearCheckMargin);

    void answerCheck(List<CdrRecord> records) {
      when(() => remoteRepository.getHistory(timeFrom: checkFrom, timeTo: checkTo, page: 1, limit: 2))
          .thenAnswer((_) async => _page(records));
    }

    void answerIncremental(List<CdrRecord> records) {
      when(() => remoteRepository.getHistory(timeFrom: lastUpdate, page: 1, limit: 2))
          .thenAnswer((_) async => _page(records));
    }

    setUp(() {
      when(() => localRepository.getLastUpdate()).thenAnswer((_) async => lastUpdate);
      when(() => localRepository.getHistory(limit: 1)).thenAnswer((_) async => [newestStored]);
    });

    test('keeps the stored history while the backend still returns the newest record', () async {
      final newer = _record('newer', 12);
      answerCheck([newestStored]);
      answerIncremental([newer]);

      await worker.refresh();

      verifyNever(
        () => localRepository.replaceAfterClear(
          any(),
          syncedAt: any(named: 'syncedAt'),
          archiveHidden: any(named: 'archiveHidden'),
        ),
      );
      verify(() => localRepository.upsertCdrs([newer])).called(1);
    });

    test('a newest record found on the incremental pages needs no check', () async {
      final newer = _record('newer', 12);
      answerIncremental([newer, newestStored]);
      when(() => remoteRepository.getHistory(timeFrom: lastUpdate, page: 2, limit: 2))
          .thenAnswer((_) async => _page(const []));

      await worker.refresh();

      verifyNever(() => remoteRepository.getHistory(timeFrom: checkFrom, timeTo: checkTo, page: 1, limit: 2));
      verify(() => localRepository.upsertCdrs([newestStored, newer])).called(1);
    });

    test('a short incremental page alone does not count as a clear', () async {
      // The pages may stop early - a backend may serve fewer records per page
      // than asked - so the clear is read from the check, not from them.
      answerCheck([newestStored]);
      answerIncremental(const []);

      await worker.refresh();

      verifyNever(
        () => localRepository.replaceAfterClear(
          any(),
          syncedAt: any(named: 'syncedAt'),
          archiveHidden: any(named: 'archiveHidden'),
        ),
      );
    });

    test('replaces the stored history with the calls made after the clear', () async {
      final completedAt = DateTime.utc(2026, 1, 2);
      final afterClear = _record('after-clear', 12);
      answerCheck(const []);
      answerIncremental([afterClear]);

      await withClock(Clock.fixed(completedAt), worker.refresh);

      // The clear is inferred, so the archive stays for the lists to walk: a
      // wrong guess costs requests, not history.
      verify(() => localRepository.replaceAfterClear([afterClear], syncedAt: completedAt, archiveHidden: false))
          .called(1);
      verifyNever(() => localRepository.upsertCdrs(any()));
    });

    test('a failed cycle drops nothing', () async {
      final error = Exception('offline');
      answerCheck(const []);
      when(() => remoteRepository.getHistory(timeFrom: lastUpdate, page: 1, limit: 2)).thenThrow(error);

      await expectLater(worker.refresh(), throwsA(same(error)));

      verifyNever(
        () => localRepository.replaceAfterClear(
          any(),
          syncedAt: any(named: 'syncedAt'),
          archiveHidden: any(named: 'archiveHidden'),
        ),
      );
    });
  });

  group('CdrsSync', () {
    test('a call-ended refresh waits a second, or the configured post-call delay', () async {
      final syncWorker = MockCdrsSyncWorker();
      final pollingService = MockPollingService();
      final task = MockPollingTaskHandle();
      when(() => syncWorker.dispose()).thenAnswer((_) async {});
      when(() => pollingService.register(any())).thenReturn(task);
      when(() => task.isRegistered).thenReturn(true);
      final byDefault = CdrsSync(
        worker: syncWorker,
        pollingService: pollingService,
        interval: const Duration(seconds: 10),
      );
      addTearDown(byDefault.dispose);
      final configured = CdrsSync(
        worker: syncWorker,
        pollingService: pollingService,
        interval: const Duration(seconds: 10),
        postCallRefreshDelay: const Duration(seconds: 3),
      );
      addTearDown(configured.dispose);

      byDefault.requestPostCallRefresh();
      verify(() => task.invalidate(after: const Duration(seconds: 1))).called(1);

      configured.requestPostCallRefresh();
      verify(() => task.invalidate(after: const Duration(seconds: 3))).called(1);
    });

    test('a late refresh follows the call when its delay is set, once per burst of calls', () {
      fakeAsync((async) {
        final syncWorker = MockCdrsSyncWorker();
        final pollingService = MockPollingService();
        final task = MockPollingTaskHandle();
        when(() => syncWorker.dispose()).thenAnswer((_) async {});
        when(() => pollingService.register(any())).thenReturn(task);
        when(() => task.isRegistered).thenReturn(true);
        final sync = CdrsSync(
          worker: syncWorker,
          pollingService: pollingService,
          interval: const Duration(minutes: 5),
          lateRefreshDelay: const Duration(seconds: 45),
        );

        sync.requestPostCallRefresh();
        async.elapse(const Duration(seconds: 30));
        sync.requestPostCallRefresh();
        async.elapse(const Duration(seconds: 44));
        verifyNever(() => task.invalidate(after: Duration.zero));

        async.elapse(const Duration(seconds: 1));
        verify(() => task.invalidate(after: Duration.zero)).called(1);

        sync.requestPostCallRefresh();
        sync.dispose();
        async.elapse(const Duration(minutes: 1));
        verifyNever(() => task.invalidate(after: Duration.zero));
      });
    });

    test('without a late delay only the post-call refresh is requested', () {
      fakeAsync((async) {
        final syncWorker = MockCdrsSyncWorker();
        final pollingService = MockPollingService();
        final task = MockPollingTaskHandle();
        when(() => syncWorker.dispose()).thenAnswer((_) async {});
        when(() => pollingService.register(any())).thenReturn(task);
        when(() => task.isRegistered).thenReturn(true);
        final sync = CdrsSync(worker: syncWorker, pollingService: pollingService, interval: const Duration(minutes: 5));

        sync.requestPostCallRefresh();
        async.elapse(const Duration(minutes: 2));

        verify(() => task.invalidate(after: const Duration(seconds: 1))).called(1);
        verifyNever(() => task.invalidate(after: Duration.zero));
        sync.dispose();
      });
    });
  });
}

/// Answers the walk slice by slice: [slices] in order, then empty.
void _answerWindows(MockCdrsRemoteRepository remote, List<List<CdrRecord>> slices) {
  var asked = 0;
  when(
    () => remote.getHistory(
      timeFrom: any(named: 'timeFrom'),
      timeTo: any(named: 'timeTo'),
      page: any(named: 'page'),
      limit: any(named: 'limit'),
    ),
  ).thenAnswer((_) async {
    final records = asked < slices.length ? slices[asked] : const <CdrRecord>[];
    asked++;
    return _page(records, itemsTotal: records.length);
  });
}

int _windowsAsked(MockCdrsRemoteRepository remote) => verify(
  () => remote.getHistory(
    timeFrom: any(named: 'timeFrom'),
    timeTo: any(named: 'timeTo'),
    page: any(named: 'page'),
    limit: any(named: 'limit'),
  ),
).callCount;
