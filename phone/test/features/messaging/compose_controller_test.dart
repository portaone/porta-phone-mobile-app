import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_controller.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  late ComposeController compose;
  late int changes;

  ComposeAttachment picked(String id) => ComposeAttachment(
    id: id,
    kind: AttachmentKind.image,
    fileName: '$id.jpg',
    sourcePath: '$id/source.jpg',
    file: File('/nowhere/$id/source.jpg'),
    size: 1,
  );

  setUp(() {
    changes = 0;
    compose = ComposeController()..addListener(() => changes++);
  });

  tearDown(() => compose.dispose());

  test('the content is the trimmed text, and nothing when the field holds only spaces', () {
    expect(compose.content, isNull);

    compose.input.text = '  \n ';
    expect(compose.content, isNull);

    compose.input.text = '  hello \n';
    expect(compose.content, 'hello');

    compose.clearText();
    expect(compose.content, isNull);
  });

  test('there is a message to send with a text, with files, or with both', () {
    expect(compose.hasSomething, isFalse);

    compose.addAttachment(picked('a'));
    expect(compose.hasSomething, isTrue);

    compose.removeAttachment('a');
    expect(compose.hasSomething, isFalse);

    compose.input.text = 'hello';
    expect(compose.hasSomething, isTrue);
  });

  test('picked files keep their order, and one taken out tells the listeners', () {
    compose
      ..addAttachment(picked('a'))
      ..addAttachment(picked('b'))
      ..addAttachment(picked('c'));
    expect(compose.attachments.map((a) => a.id), ['a', 'b', 'c']);

    expect(compose.removeAttachment('b')?.id, 'b');
    expect(compose.attachments.map((a) => a.id), ['a', 'c']);
    expect(changes, 4);

    expect(compose.removeAttachment('nobody'), isNull);
    expect(changes, 4);
  });

  test('the files handed over for sending leave the bar, and the text stays for whoever clears it', () {
    compose
      ..input.text = 'with files'
      ..addAttachment(picked('a'))
      ..addAttachment(picked('b'));

    expect(compose.takeAttachments().map((a) => a.id), ['a', 'b']);
    expect(compose.attachments, isEmpty);
    expect(compose.content, 'with files');

    final before = changes;
    expect(compose.takeAttachments(), isEmpty);
    expect(changes, before);
  });
}
