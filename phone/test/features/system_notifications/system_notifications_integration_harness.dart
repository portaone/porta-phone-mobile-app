import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/data/data.dart' show AppDatabase;
import 'package:webtrit_phone/features/system_notifications/system_notifications.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/app_local_push.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

import '../../mocks/fake_app_lifecycle.dart';
import '../../mocks/fake_connectivity_service.dart';

/// Real API mapping, polling owner, file-backed SQLite and push policy.
/// Only HTTP, connectivity eligibility and the native push boundary are faked.
class SystemNotificationsIntegrationHarness {
  SystemNotificationsIntegrationHarness._(
    this.directory, {
    required bool producePush,
    required this.reportsDeleted,
    this.journal,
  }) {
    database = AppDatabase(NativeDatabase(File('${directory.path}/notifications.sqlite')));
    local = SystemNotificationsLocalRepositoryDriftImpl(database);
    client = api.WebtritApiClient.inner(Uri.parse('https://refresh.test'), '', httpClient: MockClient(_respond));
    client.sessionRejections.listen((rejection) => fail('Unexpected session rejection: $rejection'));
    final remote = SystemNotificationsRemoteRepositoryApiImpl(
      client,
      'integration-token',
      includeDeleted: () => reportsDeleted,
    );
    worker = SystemNotificationsSyncWorker(
      local,
      remote,
      pageSize: 2,
      journal: journal,
      deletedRetention: () => deletedRetention,
      now: () => now,
    );
    polling = PollingService(
      connectivityService: connectivity,
      appLifecycle: FakeAppLifecycle(),
      options: const PollingOptions(jitterRatio: 0),
    );
    owner = SystemNotificationsSync(worker: worker, pollingService: polling, interval: const Duration(hours: 1));
    registerFallbackValue(AppLocalPush(0, '', ''));
    final localPush = _LocalPush();
    final remotePush = _RemotePush();
    when(() => localPush.systemNotificationsActions).thenAnswer((_) => const Stream.empty());
    when(() => remotePush.systemNotificationsOpenedPushs).thenAnswer((_) => const Stream.empty());
    when(() => remotePush.systemNotificationsForegroundPushs).thenAnswer((_) => const Stream.empty());
    when(() => localPush.displayPush(any())).thenAnswer((invocation) async {
      pushes.add(invocation.positionalArguments.single as AppLocalPush);
    });
    when(() => localPush.dismissByContent(any(), any())).thenAnswer((invocation) async {
      dismissed.add(invocation.positionalArguments.first as String);
    });
    pushService = SystemNotificationsPushService(
      remotePush,
      localPush,
      local,
      openNotifications: () {},
      producePush: producePush,
    )..init();
  }

  /// With a [journal] the worker records its syncs and can find its store
  /// stale; without one, as most scenarios run, it never does.
  static Future<SystemNotificationsIntegrationHarness> create({
    bool producePush = true,
    bool reportsDeleted = true,
    SystemNotificationsSyncJournal? journal,
  }) async {
    final directory = await Directory.systemTemp.createTemp('system-notifications-sync-');
    final harness = SystemNotificationsIntegrationHarness._(
      directory,
      producePush: producePush,
      reportsDeleted: reportsDeleted,
      journal: journal,
    );
    addTearDown(harness.dispose);
    return harness;
  }

  final Directory directory;

  /// Whether the backend is one that reports deleted notifications: the answer
  /// the remote repository is given before each request.
  bool reportsDeleted;
  final SystemNotificationsSyncJournal? journal;

  /// For how long the backend of the scenario reports a deleted notification.
  Duration? deletedRetention = const Duration(days: 180);

  /// The clock of the worker.
  DateTime now = DateTime.utc(2026, 10, 12);
  final connectivity = FakeConnectivityService(initialConnected: false);
  final requests = <http.Request>[];
  final pushes = <AppLocalPush>[];

  /// Titles of the local pushes taken out of the shade.
  final dismissed = <String>[];
  late final AppDatabase database;
  late final SystemNotificationsLocalRepositoryDriftImpl local;
  late final api.WebtritApiClient client;
  late final SystemNotificationsSyncWorker worker;
  late final PollingService polling;
  late final SystemNotificationsSync owner;
  late final SystemNotificationsPushService pushService;
  Future<http.Response> Function(http.Request) respond = (_) async => response([]);

  Future<http.Response> _respond(http.Request request) {
    requests.add(request);
    return respond(request);
  }

  static SystemNotification notification(int id) => SystemNotification(
    id: id,
    title: 'Integration notification $id',
    content: 'Integration content $id',
    seen: false,
    type: SystemNotificationType.system,
    createdAt: DateTime.utc(2026, 9, id).toLocal(),
    updatedAt: DateTime.utc(2026, 9, id).toLocal(),
  );

  static http.Response response(List<SystemNotification> items) => http.Response(
    jsonEncode({
      'items': items
          .map(
            (n) => {
              'id': n.id,
              'title': n.title,
              'content': n.content,
              'seen': n.seen,
              'type': n.type.name,
              'created_at': n.createdAt.toUtc().toIso8601String(),
              'updated_at': n.updatedAt.toUtc().toIso8601String(),
              'deleted_at': n.deletedAt?.toUtc().toIso8601String(),
            },
          )
          .toList(),
    }),
    200,
    headers: {'content-type': 'application/json'},
  );

  /// [n] as the backend reports it once it is deleted, at [at]: without its
  /// text, and changed at that moment.
  static SystemNotification deleted(SystemNotification n, DateTime at) => SystemNotification(
    id: n.id,
    title: '-',
    content: '-',
    seen: n.seen,
    type: n.type,
    createdAt: n.createdAt,
    updatedAt: at.toLocal(),
    deletedAt: at.toLocal(),
  );

  static bool isUpdates(http.Request request) => request.url.path.endsWith('/updates');

  /// [includeDeleted] false is the request made to a backend from before
  /// deleted notifications were reported.
  void expectRequest(int index, {DateTime? since, bool includeDeleted = true}) {
    final request = requests[index];
    expect(request.method.toUpperCase(), 'GET');
    expect(request.headers['authorization'], 'Bearer integration-token');
    expect(request.url.path, '/api/v1/user/notifications${since == null ? '' : '/updates'}');
    expect(request.url.queryParameters, {
      'limit': '2',
      if (since != null) 'updated_after': since.toUtc().toIso8601String(),
      if (since != null && includeDeleted) 'include_deleted': 'true',
    });
  }

  Future<void> dispose() async {
    await owner.dispose();
    await polling.dispose();
    pushService.dispose();
    client.close();
    await connectivity.dispose();
    await database.close();
    await directory.delete(recursive: true);
  }
}

class _LocalPush extends Mock implements LocalPushRepository {}

class _RemotePush extends Mock implements RemotePushRepository {}

/// A record of the last sync kept in memory.
class MemorySyncJournal implements SystemNotificationsSyncJournal {
  MemorySyncJournal([this.lastSyncedAt]);

  @override
  DateTime? lastSyncedAt;

  @override
  Future<void> markSynced(DateTime at) async => lastSyncedAt = at;
}
