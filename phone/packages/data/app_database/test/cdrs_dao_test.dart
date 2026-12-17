import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

// The backend reports one IVR call twice under the same callId: an outgoing leg
// and the leg the IVR created onward, which carries no direction. Only one row
// survives the primary key, and nothing chooses between them - the last write
// wins.
//
// These tests do not ask for that to be right. They pin what happens today, so
// the behaviour is stated somewhere other than a bug report, and so a change to
// the upsert or to the order the sync worker writes in shows up here rather
// than in someone's call history.
void main() {
  late AppDatabase database;

  CdrRecordData leg(CallDirectionData direction) => CdrRecordData(
    callId: 'OEk6Vq1n7chCC0G0098Syj4L',
    direction: direction,
    status: CdrStatusData.accepted,
    callee: '*199',
    caller: '111000555',
    connectTimeUsec: 1789550078000000,
    disconnectTimeUsec: 1789550087000000,
    disconnectReason: 'Normal call clearing',
    durationSeconds: 9,
  );

  Future<CallDirectionData> storedDirection() async {
    final stored = await database.cdrsDao.getHistory();
    expect(stored.length, 1, reason: 'one row per callId');
    return stored.single.direction;
  }

  setUp(() => database = AppDatabase(NativeDatabase.memory()));
  tearDown(() => database.close());

  test('the last write wins, in a page and across pages, and an ordinary record still updates in place', () async {
    const outgoing = CallDirectionData.outgoing;
    const unknown = CallDirectionData.unknown;

    // Each case writes its pages in order and names the direction that stays.
    final cases = <String, (List<List<CallDirectionData>>, CallDirectionData)>{
      // The API returns a page newest-first and the sync worker upserts it
      // reversed, so this is the order production writes in: the attributed
      // leg lands last and wins.
      'the attributed leg written last is the one kept': (
        [
          [unknown, outgoing],
        ],
        outgoing,
      ),
      // Same page, opposite order - which is what a page that is not reversed,
      // or a backend that orders the two legs the other way round, would
      // produce.
      'but the order alone decides it': (
        [
          [outgoing, unknown],
        ],
        unknown,
      ),
      // History pages 50 records at a time, so the two legs can reach the store
      // in separate calls. Nothing spans them: the call ends up stored, and
      // shown, with no direction.
      'the later page overwrites the earlier one': (
        [
          [outgoing],
          [unknown],
        ],
        unknown,
      ),
      'and the other way round it recovers': (
        [
          [unknown],
          [outgoing],
        ],
        outgoing,
      ),
    };

    for (final MapEntry(key: name, value: (pages, kept)) in cases.entries) {
      await database.cdrsDao.wipeData();
      for (final page in pages) {
        await database.cdrsDao.upsertCdrs([for (final direction in page) leg(direction)]);
      }

      expect(await storedDirection(), kept, reason: name);
    }

    await database.cdrsDao.wipeData();
    await database.cdrsDao.upsertCdrs([leg(outgoing)]);
    await database.cdrsDao.upsertCdrs([
      CdrRecordData(
        callId: 'OEk6Vq1n7chCC0G0098Syj4L',
        direction: outgoing,
        status: CdrStatusData.accepted,
        callee: '*199',
        caller: '111000555',
        connectTimeUsec: 1789550078000000,
        disconnectTimeUsec: 1789550087000000,
        disconnectReason: 'Normal call clearing',
        durationSeconds: 9,
        recordingId: '36495',
      ),
    ]);

    final stored = await database.cdrsDao.getHistory();

    expect(stored.single.recordingId, '36495', reason: 'a recording that shows up later must land');
  });

  test('the recorded calls are the ones with a recording, newest first', () async {
    CdrRecordData call(String id, int second, {String? recordingId}) => CdrRecordData(
      callId: id,
      direction: CallDirectionData.outgoing,
      status: CdrStatusData.accepted,
      callee: '*199',
      caller: '111000555',
      connectTimeUsec: 1789550000000000 + second * 1000000,
      disconnectTimeUsec: 1789550000000000 + (second + 9) * 1000000,
      disconnectReason: 'Normal call clearing',
      durationSeconds: 9,
      recordingId: recordingId,
    );
    await database.cdrsDao.upsertCdrs([
      call('a', 1, recordingId: '1'),
      call('b', 2),
      call('c', 3, recordingId: '3'),
      call('d', 4),
    ]);

    final recorded = await database.cdrsDao.getHistory(recordedOnly: true);
    final older = await database.cdrsDao.getHistory(
      recordedOnly: true,
      olderThan: DateTime.fromMicrosecondsSinceEpoch(1789550000000000 + 3 * 1000000),
    );

    expect(recorded.map((cdr) => cdr.callId), ['c', 'a']);
    expect(older.map((cdr) => cdr.callId), ['a'], reason: 'a page further back keeps the filter');
  });

  test('the earliest start among the calls that ended since a moment', () async {
    CdrRecordData call(String id, int start, int end) => CdrRecordData(
      callId: id,
      direction: CallDirectionData.outgoing,
      status: CdrStatusData.accepted,
      callee: '*199',
      caller: '111000555',
      connectTimeUsec: start * 1000000,
      disconnectTimeUsec: end * 1000000,
      disconnectReason: 'Normal call clearing',
      durationSeconds: end - start,
    );
    await database.cdrsDao.upsertCdrs([call('old', 100, 200), call('long', 300, 2700), call('short', 2710, 2720)]);

    expect(
      await database.cdrsDao.getEarliestStartOfCallsEndedSince(DateTime.fromMicrosecondsSinceEpoch(2100 * 1000000)),
      DateTime.fromMicrosecondsSinceEpoch(300 * 1000000),
    );
    expect(
      await database.cdrsDao.getEarliestStartOfCallsEndedSince(DateTime.fromMicrosecondsSinceEpoch(3000 * 1000000)),
      isNull,
    );
  });

  group('history walk watermark', () {
    test('moves only further back', () async {
      // The column holds an instant, so read it back as one: the getter returns
      // it in the local zone, as the sync cursor's does.
      final older = DateTime.utc(2026, 6, 1);
      final newer = DateTime.utc(2026, 9, 1);

      await database.cdrsDao.markHistoryWalkedTo(newer);
      expect((await database.cdrsDao.getHistoryWalkedTo())?.toUtc(), newer);

      await database.cdrsDao.markHistoryWalkedTo(older);
      expect((await database.cdrsDao.getHistoryWalkedTo())?.toUtc(), older);

      // A second list resuming from a newer cursor must not shorten what the
      // first one already covered.
      await database.cdrsDao.markHistoryWalkedTo(newer);
      expect((await database.cdrsDao.getHistoryWalkedTo())?.toUtc(), older);
    });

    test('a wipe clears it with the records', () async {
      await database.cdrsDao.markHistoryWalkedTo(DateTime.utc(2026, 6, 1));
      await database.cdrsDao.setSyncCursor(DateTime.utc(2026, 9, 1));

      await database.cdrsDao.wipeData();

      expect(await database.cdrsDao.getHistoryWalkedTo(), isNull);
      expect(await database.cdrsDao.getSyncCursor(), isNull);
    });

    test('the sync cursor and the watermark do not disturb each other', () async {
      // They are two rows of one table now, told apart by their kind, so this
      // is what keeps that from being a merge. The sync cursor's PRESENCE means
      // the first cycle completed; a walk that runs before any cycle must not
      // be able to claim that.
      await database.cdrsDao.markHistoryWalkedTo(DateTime.utc(2026, 6, 1));
      expect(await database.cdrsDao.getSyncCursor(), isNull);

      await database.cdrsDao.setSyncCursor(DateTime.utc(2026, 9, 1));
      expect((await database.cdrsDao.getHistoryWalkedTo())?.toUtc(), DateTime.utc(2026, 6, 1));
    });
  });

  group('replaceAfterClear', () {
    CdrRecordData record(String id, int second) => CdrRecordData(
      callId: id,
      direction: CallDirectionData.incoming,
      status: CdrStatusData.accepted,
      callee: '1000',
      caller: '2000',
      connectTimeUsec: 1789550000000000 + second * 1000000,
      disconnectTimeUsec: 1789550000000000 + (second + 10) * 1000000,
      disconnectReason: 'Normal call clearing',
      durationSeconds: 10,
    );

    test('keeps only the records it is given and sets both cursors', () async {
      final dao = database.cdrsDao;
      await dao.upsertCdrs([record('before-1', 1), record('before-2', 2)]);
      await dao.setSyncCursor(DateTime.utc(2026, 10, 1));
      await dao.markHistoryWalkedTo(DateTime.utc(2026, 9, 1));
      final syncedAt = DateTime.utc(2026, 10, 28, 12);
      final walkedTo = DateTime.utc(1970);

      await dao.replaceAfterClear([record('after', 30)], syncedAt: syncedAt, walkedTo: walkedTo);

      final stored = await dao.getHistory();
      expect(stored.map((r) => r.callId), ['after']);
      expect(await dao.getSyncCursor(), syncedAt.toLocal());
      expect(await dao.getHistoryWalkedTo(), walkedTo.toLocal());
    });

    test('without a walk watermark it leaves the archive unwalked', () async {
      final dao = database.cdrsDao;
      await dao.upsertCdrs([record('before', 1)]);
      await dao.markHistoryWalkedTo(DateTime.utc(2026, 9, 1));

      await dao.replaceAfterClear(const [], syncedAt: DateTime.utc(2026, 10, 28), walkedTo: null);

      expect(await dao.getHistory(), isEmpty);
      expect(await dao.getHistoryWalkedTo(), isNull);
    });
  });
}
