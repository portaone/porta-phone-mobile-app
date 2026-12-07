import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/data/data.dart' show AppDatabase;
import 'package:webtrit_phone/features/system_notifications/services/system_notifications_sync_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

// The backend may add kinds of notification after a build is released. A kind
// this build does not know must go through the whole sync - decoded, stored,
// counted and shown as unrecognized - and must not stop the notifications
// that come after it. Before, one such row failed its page, the sync asked for
// the same page on every cycle, and no later notification reached the device.
//
// Real repositories over an in-memory database and a fake HTTP backend, so the
// decoding of the wire format is part of what is tested.
void main() {
  late AppDatabase database;
  late SystemNotificationsLocalRepositoryDriftImpl local;
  late api.WebtritApiClient client;
  late SystemNotificationsRemoteRepositoryApiImpl remote;
  late List<Map<String, Object?>> history;
  late List<Map<String, Object?>> Function(DateTime since) updates;
  final updateRequests = <DateTime>[];

  Map<String, Object?> row(int id, {String type = 'system', required DateTime at, bool seen = false}) => {
    'id': id,
    'title': 'Title $id',
    'content': 'Content $id',
    'seen': seen,
    'type': type,
    'created_at': at.toIso8601String(),
    'updated_at': at.toIso8601String(),
  };

  http.Response json(Object body) =>
      http.Response(jsonEncode(body), 200, headers: const {'content-type': 'application/json'});

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    local = SystemNotificationsLocalRepositoryDriftImpl(database);
    history = [];
    updates = (_) => [];
    updateRequests.clear();
    client = api.WebtritApiClient.inner(
      Uri.parse('https://kinds.test'),
      '',
      httpClient: MockClient((request) async {
        if (request.url.pathSegments.last == 'updates') {
          final since = DateTime.parse(request.url.queryParameters['updated_after']!);
          updateRequests.add(since);
          return json({'items': updates(since)});
        }
        return json({'items': history});
      }),
    );
    remote = SystemNotificationsRemoteRepositoryApiImpl(client, 'token');
  });

  tearDown(() async {
    client.close();
    await database.close();
  });

  SystemNotificationsSyncWorker worker({int pageSize = 50}) =>
      SystemNotificationsSyncWorker(local, remote, pageSize: pageSize);

  test('a kind first seen in the history is stored, counted and shown as unrecognized', () async {
    history = [
      row(2, type: 'voicemail', at: DateTime.utc(2026, 12, 1, 10, 2)),
      row(1, at: DateTime.utc(2026, 12, 1, 10, 1)),
    ];

    await worker().refresh();

    final stored = await local.getNotifications();
    expect(stored.map((n) => (n.id, n.type)), [
      (2, SystemNotificationType.unrecognized),
      (1, SystemNotificationType.system),
    ]);
    expect(stored.first.title, 'Title 2');
    expect(await local.unseenCount().first, 2);
  });

  test('a notification after one of an unknown kind still arrives', () async {
    final sync = worker();
    history = [row(1, at: DateTime.utc(2026, 12, 1, 10))];
    await sync.refresh();

    updates = (since) => [
      row(2, type: 'voicemail', at: DateTime.utc(2026, 12, 1, 11)),
      row(3, type: 'security', at: DateTime.utc(2026, 12, 1, 12)),
    ].where((r) => DateTime.parse(r['updated_at']! as String).isAfter(since)).toList();
    await sync.refresh();

    expect((await local.getNotifications()).map((n) => n.id), [3, 2, 1]);
    expect(await local.getLastUpdate(), DateTime.utc(2026, 12, 1, 12).toLocal());

    // The next cycle starts after both, so nothing is fetched twice.
    await sync.refresh();
    expect(updateRequests.last, DateTime.utc(2026, 12, 1, 12));
  });

  test('a full page of unknown kinds moves the anchor instead of being asked for again', () async {
    final sync = worker(pageSize: 2);
    history = [row(1, at: DateTime.utc(2026, 12, 1, 10))];
    await sync.refresh();

    final feed = [
      row(2, type: 'voicemail', at: DateTime.utc(2026, 12, 1, 11)),
      row(3, type: 'voicemail', at: DateTime.utc(2026, 12, 1, 12)),
      row(4, at: DateTime.utc(2026, 12, 1, 13)),
    ];
    updates = (since) => feed.where((r) => DateTime.parse(r['updated_at']! as String).isAfter(since)).take(2).toList();
    await sync.refresh();

    expect((await local.getNotifications()).map((n) => n.id), [4, 3, 2, 1]);
    expect(updateRequests, [DateTime.utc(2026, 12, 1, 10), DateTime.utc(2026, 12, 1, 12)]);
  });

  test('a notification of an unknown kind deleted on the backend is removed here', () async {
    final sync = worker();
    history = [row(2, type: 'voicemail', at: DateTime.utc(2026, 12, 1, 10))];
    await sync.refresh();

    final deletedAt = DateTime.utc(2026, 12, 1, 11);
    updates = (_) => [
      {
        ...row(2, type: 'voicemail', at: deletedAt),
        'title': '-',
        'content': '-',
        'deleted_at': deletedAt.toIso8601String(),
      },
    ];
    await sync.refresh();

    expect(await local.getNotifications(), isEmpty);
    expect(await local.unseenCount().first, 0);
  });
}
