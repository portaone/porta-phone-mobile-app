import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  final conversation = GroupMmsConversation(
    id: 31,
    phoneNumbers: const ['+12125550101', '+13105550102', '+14155550103', '+19404060052'],
    readOnly: false,
    createdAt: DateTime.utc(2026, 12, 14),
    updatedAt: DateTime.utc(2026, 12, 14),
  );
  const userNumbers = ['+19404060052'];

  test('the title shows two other numbers and folds the rest, as the core titles its pushes', () {
    expect(conversation.title(userNumbers), '+12125550101, +13105550102 +1');
    expect(
      GroupMmsConversation.numbersTitle(const ['+12125550101', '+13105550102', '+19404060052'], userNumbers),
      '+12125550101, +13105550102',
    );
  });

  test('the user number is the one of the group the user holds', () {
    expect(conversation.userNumber(userNumbers), '+19404060052');
    expect(conversation.userNumber(const ['+10000000000']), isNull);
    expect(conversation.otherNumbers(userNumbers), hasLength(3));
  });

  test('a reply goes from the first of the user numbers that may send, else from the first', () {
    const numbers = ['+12125550101', '+18005550100', '+19404060052'];
    const mine = ['+18005550100', '+19404060052'];
    bool notTollFree(String number) => number != '+18005550100';

    expect(GroupMmsConversation.senderNumber(numbers, mine), '+18005550100');
    expect(GroupMmsConversation.senderNumber(numbers, mine, canSend: notTollFree), '+19404060052');
    expect(GroupMmsConversation.senderNumber(numbers, mine, canSend: (_) => false), '+18005550100');
    expect(GroupMmsConversation.senderNumber(numbers, const ['+10000000000'], canSend: notTollFree), isNull);
  });

  test('a set of numbers has one key whatever the order and repeats', () {
    final key = GroupMmsConversation.numbersKey(const ['+3', '+1', '+2', '+1']);
    expect(key, '+1,+2,+3');
    expect(GroupMmsConversation.numbersFromKey(key), ['+1', '+2', '+3']);
    expect(GroupMmsConversation.numbersFromKey(''), isEmpty);
  });

  test('the user cursor is the one of their tenant, or their only one', () {
    final other = GroupMmsMessageReadCursor(conversationId: 31, tenantId: 't2', userId: 'u1', time: DateTime.utc(2026));
    final own = GroupMmsMessageReadCursor(conversationId: 31, tenantId: 't1', userId: 'u1', time: DateTime.utc(2025));

    expect([other, own].userReadUntil('t1', 'u1'), own.time);
    expect([other].userReadUntil('t1', 'u1'), other.time);
    expect([other, own].userReadUntil('t3', 'u1'), isNull);
  });
}
