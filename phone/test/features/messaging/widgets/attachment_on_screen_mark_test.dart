import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_on_screen_mark.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

void main() {
  final at = DateTime(2026, 12, 19, 12);
  AttachmentOnScreen tile(String id, {String status = 'ready'}) => AttachmentOnScreen(
    attachment: MessageAttachment(id: id, position: 0, kindName: 'image', statusName: status),
    conversation: ConversationKind.chat,
    sentAt: at,
  );

  late AttachmentsOnScreenRepositoryInMemoryImpl repository;

  setUp(() => repository = AttachmentsOnScreenRepositoryInMemoryImpl());

  Widget mark(AttachmentOnScreen? entry) => RepositoryProvider<AttachmentsOnScreenRepository>.value(
    value: repository,
    child: AttachmentOnScreenMark(entry: entry, child: const SizedBox()),
  );

  testWidgets('an update of its attachment never tells a state without it', (tester) async {
    final told = <AttachmentsOnScreen>[];
    final listening = repository.stateUpdates().listen(told.add);
    addTearDown(listening.cancel);

    await tester.pumpWidget(mark(tile('a', status: 'importing')));
    await tester.pumpWidget(mark(tile('a')));
    await tester.pump();

    expect(told, isNotEmpty);
    expect(told.where((state) => !state.attachments.containsKey('a')), isEmpty);
    expect(repository.getState().attachments['a'], tile('a'));

    await tester.pumpWidget(const SizedBox());
    expect(repository.getState().attachments, isEmpty);
  });

  testWidgets('a change to another attachment shows the new one and hides the old', (tester) async {
    await tester.pumpWidget(mark(tile('a')));
    await tester.pumpWidget(mark(tile('b')));

    expect(repository.getState().attachments.keys, ['b']);

    await tester.pumpWidget(mark(null));
    expect(repository.getState().attachments, isEmpty);
  });
}
