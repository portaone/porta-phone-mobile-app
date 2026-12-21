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
            sendingStatus: SendingStatus.values.first,
            content: 'sms $id',
            createdAt: at,
            updatedAt: at,
            deletedAt: null,
          )
        : null,
  );
}

String _name(SmsListItem item) => switch (item) {
  SmsListConversation(:final conversation) => 'sms${conversation.id}',
};

void main() {
  test('conversations are listed newest first', () {
    final state = SmsConversationsState(conversations: [_sms(1, minute: 10), _sms(2, minute: 30)]);

    expect(state.itemsMatching(ConversationsSearchState.none).map(_name), ['sms2', 'sms1']);
  });

  test('a conversation without a message is sorted by when it changed', () {
    final state = SmsConversationsState(conversations: [_sms(1, minute: 50, withMessage: false), _sms(2, minute: 20)]);

    expect(state.itemsMatching(ConversationsSearchState.none).map(_name), ['sms1', 'sms2']);
  });

  test('a first message with no conversation for its numbers is a draft, on top until one is stored', () {
    final sms = SmsOutboxMessageEntry(idKey: 's', fromPhoneNumber: '+1202', toPhoneNumber: '+13039', content: 'hi');
    final state = SmsConversationsState(smsOutbox: [sms]);

    expect(state.draftsMatching(ConversationsSearchState.none), [SmsListSmsDraft(sms)]);
    // The conversation of those numbers is stored now: the message is in it instead.
    expect(state.copyWith(conversations: [_sms(9, minute: 20)]).draftsMatching(ConversationsSearchState.none), isEmpty);
    expect(state.draftsMatching(ConversationsSearchState(query: 'hi')), [SmsListSmsDraft(sms)]);
    expect(state.draftsMatching(ConversationsSearchState(query: 'hey')), isEmpty);
  });

  test('a conversation is found by the name of the contact with its number', () {
    final state = SmsConversationsState(conversations: [_sms(1, minute: 10), _sms(2, minute: 20)]);
    final search = ConversationsSearchState(contactNamesByNumber: const {'13032': 'alice'}).withQuery('Ali');

    expect(state.itemsMatching(search).map(_name), ['sms2']);
  });

  test('the search narrows the list, by number or text', () {
    final state = SmsConversationsState(conversations: [_sms(1, minute: 10), _sms(2, minute: 20)]);

    expect(state.itemsMatching(ConversationsSearchState(query: 'SMS 2')).map(_name), ['sms2']);
    expect(state.itemsMatching(ConversationsSearchState(query: '13031')).map(_name), ['sms1']);
  });
}
