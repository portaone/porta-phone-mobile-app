import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';

final _t0 = DateTime(2026, 12, 14, 12);

SmsListConversation _sms(int id, {required int minute, bool withMessage = true}) {
  final at = _t0.add(Duration(minutes: minute));
  return SmsListConversation(
    SmsConversation(id: id, firstPhoneNumber: '+1202', secondPhoneNumber: '+1303$id', createdAt: _t0, updatedAt: at),
    withMessage
        ? SmsMessage(
            id: id,
            idKey: 's$id',
            externalId: null,
            conversationId: id,
            fromPhoneNumber: '+1202',
            toPhoneNumber: '+1303$id',
            sendingStatus: SmsSendingStatus.values.first,
            content: 'sms $id',
            createdAt: at,
            updatedAt: at,
            deletedAt: null,
          )
        : null,
  );
}

SmsListGroup _group(int id, {required int minute}) {
  final at = _t0.add(Duration(minutes: minute));
  return SmsListGroup(
    GroupMmsConversation(id: id, phoneNumbers: ['+1202', '+1404$id'], readOnly: false, createdAt: _t0, updatedAt: _t0),
    GroupMmsMessage(
      id: id,
      idKey: 'g$id',
      externalId: null,
      conversationId: id,
      fromPhoneNumber: '+1404$id',
      sendingStatus: SmsSendingStatus.values.first,
      content: 'group $id',
      createdAt: at,
      updatedAt: at,
      deletedAt: null,
    ),
  );
}

String _name(SmsListItem item) => switch (item) {
  SmsListConversation(:final conversation) => 'sms${conversation.id}',
  SmsListGroup(:final conversation) => 'group${conversation.id}',
};

void main() {
  test('conversations and groups are listed together, newest first', () {
    final state = SmsConversationsState(
      conversations: [_sms(1, minute: 10), _sms(2, minute: 30)],
      groups: [_group(1, minute: 20), _group(2, minute: 40)],
    );

    expect(state.itemsMatching(ConversationsSearchState.none).map(_name), ['group2', 'sms2', 'group1', 'sms1']);
  });

  test('a conversation without a message is sorted by when it changed', () {
    final state = SmsConversationsState(
      conversations: [_sms(1, minute: 50, withMessage: false)],
      groups: [_group(1, minute: 20)],
    );

    expect(state.itemsMatching(ConversationsSearchState.none).map(_name), ['sms1', 'group1']);
  });

  test('a first message with no conversation for its numbers is a draft, on top until one is stored', () {
    final sms = SmsOutboxMessageEntry(idKey: 's', fromPhoneNumber: '+1202', toPhoneNumber: '+19999', content: 'hi');
    const group = GroupMmsOutboxMessageEntry(
      idKey: 'g',
      fromPhoneNumber: '+1202',
      toPhoneNumbers: ['+14041'],
      content: 'hey',
    );
    final state = SmsConversationsState(smsOutbox: [sms], groupOutbox: const [group]);

    expect(state.draftsMatching(ConversationsSearchState.none), [SmsListSmsDraft(sms), const SmsListGroupDraft(group)]);
    // The group of those numbers is stored now: the message is in it instead.
    expect(state.copyWith(groups: [_group(1, minute: 20)]).draftsMatching(ConversationsSearchState.none), [
      SmsListSmsDraft(sms),
    ]);
    expect(state.draftsMatching(ConversationsSearchState(query: 'hey')), [const SmsListGroupDraft(group)]);
  });

  test('an unsent message to a group the user cleared is a draft, as the group is not listed', () {
    final cleared = SmsListGroup(_group(1, minute: 20).conversation, null);
    final reply = GroupMmsOutboxMessageEntry(
      idKey: 'r',
      fromPhoneNumber: '+1202',
      toPhoneNumbers: const ['+14041'],
      content: 'still there?',
      conversationId: 1,
    );
    final state = SmsConversationsState(groups: [cleared], groupOutbox: [reply]);

    expect(state.draftsMatching(ConversationsSearchState.none), [SmsListGroupDraft(reply)]);
  });

  test('a group cleared with nothing written since is not listed', () {
    final state = SmsConversationsState(groups: [SmsListGroup(_group(1, minute: 20).conversation, null)]);

    expect(state.itemsMatching(ConversationsSearchState.none), isEmpty);
  });

  test('a conversation is found by the name of the contact with its number', () {
    final state = SmsConversationsState(conversations: [_sms(1, minute: 10)], groups: [_group(2, minute: 20)]);
    final search = ConversationsSearchState(contactNamesByNumber: const {'14042': 'alice'}).withQuery('Ali');

    expect(state.itemsMatching(search).map(_name), ['group2']);
  });

  test('the search narrows both, by number or text', () {
    final state = SmsConversationsState(conversations: [_sms(1, minute: 10)], groups: [_group(2, minute: 20)]);

    expect(state.itemsMatching(ConversationsSearchState(query: 'GROUP')).map(_name), ['group2']);
    expect(state.itemsMatching(ConversationsSearchState(query: '13031')).map(_name), ['sms1']);
  });
}
