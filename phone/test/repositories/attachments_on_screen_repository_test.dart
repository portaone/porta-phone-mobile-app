import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

void main() {
  final at = DateTime(2026, 12, 19, 12);
  AttachmentOnScreen tile(String id, {String status = 'ready'}) => AttachmentOnScreen(
    attachment: MessageAttachment(id: id, position: 0, kindName: 'image', statusName: status),
    conversation: ConversationKind.chat,
    sentAt: at,
  );
  const row = (kind: ConversationKind.sms, id: 7);

  late AttachmentsOnScreenRepositoryInMemoryImpl repository;
  late List<AttachmentsOnScreen> told;

  setUp(() {
    repository = AttachmentsOnScreenRepositoryInMemoryImpl();
    told = [];
    repository.stateUpdates().listen(told.add);
  });

  test('a tile shown is in the state until it goes', () async {
    repository.showAttachment(tile('a'));
    expect(repository.getState().attachments.keys, ['a']);
    repository.hideAttachment('a');
    expect(repository.getState().attachments, isEmpty);
    await pumpEventQueue();
    expect(told.map((s) => s.attachments.keys.toList()), [
      ['a'],
      <String>[],
    ]);
  });

  test('an attachment shown by two tiles stays until the last of them goes', () async {
    repository
      ..showAttachment(tile('a'))
      ..showAttachment(tile('a'));
    repository.hideAttachment('a');
    expect(repository.getState().attachments.keys, ['a']);
    repository.hideAttachment('a');
    expect(repository.getState().attachments, isEmpty);
    await pumpEventQueue();
    // Told once each way: a second tile of the same changes nothing.
    expect(told, hasLength(2));
  });

  test('a tile shown again with its attachment changed updates the state', () {
    repository
      ..showAttachment(tile('a', status: 'importing'))
      ..hideAttachment('a')
      ..showAttachment(tile('a'));
    expect(repository.getState().attachments['a'], tile('a'));
  });

  test('rows are counted the same way, apart from tiles', () {
    repository
      ..showConversation(row)
      ..showConversation(row)
      ..showAttachment(tile('a'));
    repository.hideConversation(row);
    expect(repository.getState().conversations, {row});
    repository.hideConversation(row);
    expect(repository.getState().conversations, isEmpty);
    expect(repository.getState().attachments.keys, ['a']);
  });

  test('a hide of what was never shown changes nothing', () async {
    repository
      ..hideAttachment('x')
      ..hideConversation(row);
    await pumpEventQueue();
    expect(told, isEmpty);
    expect(repository.getState(), AttachmentsOnScreen.empty);
  });

  test('a late listener gets the state as it is first', () async {
    repository.showAttachment(tile('a'));
    final first = await repository.getStateAndListen().first;
    expect(first.attachments.keys, ['a']);
  });
}
