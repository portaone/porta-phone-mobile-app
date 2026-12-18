import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/services/attachments_preload_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

const _us = '+12025550101';
const _a = '+12025550102';
const _b = '+12025550103';

void main() {
  late Directory root;
  late AppDatabase db;
  late ChatsRepository chats;
  late SmsRepository sms;
  late GroupMmsRepository groups;
  late AttachmentsRepository cache;
  late List<Uri> downloads;
  late AttachmentsPreloadWorker worker;

  final now = DateTime(2026, 12, 17, 12);

  MessageAttachment picture(String id, {String status = 'ready'}) => MessageAttachment(
    id: id,
    position: 0,
    kindName: 'image',
    statusName: status,
    thumbnailContentType: 'image/jpeg',
    thumbnailWidth: 320,
    thumbnailHeight: 240,
  );

  SmsMessage smsMessage(int id, List<MessageAttachment> attachments, {DateTime? deletedAt}) => SmsMessage(
    id: id,
    idKey: 's$id',
    externalId: null,
    conversationId: 7,
    fromPhoneNumber: _a,
    toPhoneNumber: _us,
    sendingStatus: SendingStatus.delivered,
    content: '',
    createdAt: now,
    updatedAt: now,
    deletedAt: deletedAt,
    attachments: attachments,
  );

  GroupMmsMessage groupMessage(int id, List<MessageAttachment> attachments, {DateTime? deletedAt}) => GroupMmsMessage(
    id: id,
    idKey: 'g$id',
    externalId: null,
    conversationId: 8,
    fromPhoneNumber: _a,
    sendingStatus: SendingStatus.delivered,
    content: '',
    createdAt: now,
    updatedAt: now,
    deletedAt: deletedAt,
    attachments: attachments,
  );

  Future<bool> eventually(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition();
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('attachments_preload_worker_test_');
    db = AppDatabase(NativeDatabase.memory());
    chats = ChatsRepository(appDatabase: db);
    sms = SmsRepository(appDatabase: db);
    groups = GroupMmsRepository(appDatabase: db);
    downloads = [];
    cache = AttachmentsRepository.withLinks(
      '${root.path}/cache',
      AttachmentLinks(
        (ids) async => {
          for (final id in ids)
            id: AttachmentLinkInfo(
              url: 'https://core.example/a/$id?token=t',
              thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        },
      ),
      httpClient: MockClient((request) async {
        downloads.add(request.url);
        return http.Response.bytes([9], 200);
      }),
    );
    await sms.upsertConversation(
      SmsConversation(id: 7, firstPhoneNumber: _us, secondPhoneNumber: _a, createdAt: now, updatedAt: now),
    );
    await groups.upsertConversation(
      GroupMmsConversation(id: 8, phoneNumbers: const [_us, _a, _b], readOnly: false, createdAt: now, updatedAt: now),
    );
    worker = AttachmentsPreloadWorker(chats, sms, groups, cache)..init();
  });

  tearDown(() async {
    worker.dispose();
    cache.dispose();
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('an SMS and a group message that arrive have the thumbnails of their ready files fetched at once', () async {
    await sms.upsertMessage(smsMessage(1, [picture('s1')]));
    await groups.upsertMessage(groupMessage(1, [picture('g1'), picture('g2', status: 'importing')]));

    expect(await eventually(() => cache.thumbnail('s1') != null && cache.thumbnail('g1') != null), isTrue);
    // What the core is still fetching has no thumbnail to ask for yet.
    expect(downloads.map((u) => u.path), unorderedEquals(['/a/s1/thumbnail', '/a/g1/thumbnail']));
  });

  test('a small picture that came with no thumbnail has its own file fetched, as its tile will draw it', () async {
    const bare = MessageAttachment(id: 'm1', position: 0, kindName: 'image', statusName: 'ready', size: 300000);
    const large = MessageAttachment(
      id: 'm2',
      position: 1,
      kindName: 'image',
      statusName: 'ready',
      size: MessageAttachment.ownFileTileMaxBytes + 1,
    );
    const video = MessageAttachment(id: 'm3', position: 2, kindName: 'video', statusName: 'ready', size: 300000);

    await sms.upsertMessage(smsMessage(1, const [bare, large, video]));

    expect(await eventually(() => cache.file('m1') != null), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // Not a large one, and not what is no picture: those wait to be opened.
    expect(downloads.map((u) => u.path), ['/a/m1']);
  });

  test('the files of attachments an SMS or a group message no longer has are removed from the device', () async {
    await sms.upsertMessage(smsMessage(1, [picture('s1')]));
    await groups.upsertMessage(groupMessage(1, [picture('g1')]));
    expect(await eventually(() => cache.thumbnail('s1') != null && cache.thumbnail('g1') != null), isTrue);

    // Deleted: the core sends them with no attachments any more.
    await sms.upsertMessages([smsMessage(1, const [], deletedAt: now)], silent: true);
    await groups.upsertMessages([groupMessage(1, const [], deletedAt: now)], silent: true);

    expect(await eventually(() => cache.thumbnail('s1') == null && cache.thumbnail('g1') == null), isTrue);
  });

  test('once disposed it fetches nothing more', () async {
    worker.dispose();

    await sms.upsertMessage(smsMessage(1, [picture('s1')]));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(downloads, isEmpty);
  });
}
