import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/features/conversation_media/widgets/conversation_media_tab_view.dart';
import 'package:webtrit_phone/models/models.dart';

ConversationAttachment _item(String id, DateTime at) => ConversationAttachment(
  messageId: 1,
  createdAt: at,
  attachment: MessageAttachment(id: id, position: 0, kindName: 'image', statusName: 'ready'),
);

void main() {
  test('items that come newest first are cut into runs of one month, in the same order', () {
    final months = monthsOf([
      _item('a', DateTime(2026, 12, 18, 10)),
      _item('b', DateTime(2026, 12, 1)),
      _item('c', DateTime(2026, 11, 30, 23, 59)),
      _item('d', DateTime(2025, 11, 30)),
    ]);

    expect([for (final month in months) month.map((item) => item.attachment.id).join()], ['ab', 'c', 'd']);
  });

  test('nothing gives no month', () {
    expect(monthsOf(const []), isEmpty);
  });
}
