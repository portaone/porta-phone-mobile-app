import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/utils/attachment_actions.dart';
import 'package:webtrit_phone/models/models.dart';

/// Notes what would reach the share sheet instead of opening it.
class _RecordingActions extends AttachmentActions {
  _RecordingActions() : super(copiesPath: '/cache/.copies');

  final shared = <List<String>>[];

  @override
  Future<void> shareAll(List<(File, MessageAttachment)> files) async {
    shared.add([for (final (file, attachment) in files) '${attachment.id}:${file.path}']);
  }
}

void main() {
  MessageAttachment attachment(String id, String status) =>
      MessageAttachment(id: id, position: 0, kindName: 'image', statusName: status);

  test('the files of a message on the core are fetched and shared at once; the others are left out', () async {
    final actions = _RecordingActions();
    final fetched = <String>[];

    await actions.shareReady([attachment('a', 'ready'), attachment('b', 'importing'), attachment('c', 'ready')], (
      id,
    ) async {
      fetched.add(id);
      return File('/cache/$id');
    });

    expect(fetched, ['a', 'c']);
    expect(actions.shared, [
      ['a:/cache/a', 'c:/cache/c'],
    ]);
  });

  test('nothing is shared when no file is on the core, and a failed fetch reaches the caller', () async {
    final actions = _RecordingActions();

    await actions.shareReady([attachment('b', 'importing')], (id) async => File('/cache/$id'));
    expect(actions.shared, isEmpty);

    expect(
      actions.shareReady([attachment('a', 'ready')], (id) async => throw const FileSystemException('gone')),
      throwsA(isA<FileSystemException>()),
    );
  });
}
