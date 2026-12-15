import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  SmsMessage stored(String key, String from, int hour) => SmsMessage(
    id: hour,
    idKey: key,
    externalId: null,
    conversationId: 7,
    fromPhoneNumber: from,
    toPhoneNumber: '+1',
    sendingStatus: SmsSendingStatus.sent,
    content: key,
    createdAt: DateTime(2026, 9, 1, hour),
    updatedAt: DateTime(2026, 9, 1, hour),
    deletedAt: null,
  );

  SmsOutboxMessageEntry outbox(String key, {int? hour}) => SmsOutboxMessageEntry(
    idKey: key,
    fromPhoneNumber: '+1',
    toPhoneNumber: '+2',
    content: key,
    conversationId: 7,
    createdAt: hour == null ? null : DateTime(2026, 9, 1, hour),
  );

  test('a failed send stays at its time among the stored messages', () {
    final thread = OutboxThread.of(
      messages: [stored('later', '+2', 12), stored('earlier', '+2', 9)],
      outbox: [outbox('mine', hour: 10).toFailed()],
    );

    expect(thread.sending, isEmpty);
    expect(thread.rows.map((r) => r.message?.idKey ?? r.outbox!.idKey), ['later', 'mine', 'earlier']);
  });

  test('a send on its way and a failed one with no time are the newest', () {
    final thread = OutboxThread.of(
      messages: [stored('reply', '+2', 12)],
      outbox: [outbox('old').toFailed(), outbox('new', hour: 13)],
    );

    expect(thread.sending.map((e) => e.idKey), ['new', 'old']);
    expect(thread.rows.map((r) => r.message!.idKey), ['reply']);
  });

  test('sending is newest first by the time sent, whatever order the outbox is read in', () {
    // The old one was retried: it keeps its row, its time is now the latest.
    final thread = OutboxThread.of(
      messages: const <SmsMessage>[],
      outbox: [outbox('retried', hour: 14), outbox('newer', hour: 13), outbox('untimed')],
    );

    expect(thread.sending.map((e) => e.idKey), ['retried', 'newer', 'untimed']);
  });

  test('a stored message whose send is still in the outbox is left to the outbox entry', () {
    final thread = OutboxThread.of(messages: [stored('k1', '+1', 9)], outbox: [outbox('k1')]);

    expect(thread.rows, isEmpty);
    expect(thread.sending.single.idKey, 'k1');
  });
}
