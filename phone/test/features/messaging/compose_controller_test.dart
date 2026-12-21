import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_controller.dart';

void main() {
  late ComposeController compose;

  setUp(() => compose = ComposeController());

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
}
