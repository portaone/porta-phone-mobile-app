import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  DateTime at(int hour) => DateTime.utc(2026, 12, 3, hour);

  ChatMessage stored(String idKey, String senderId, int hour) => ChatMessage(
    id: hour,
    idKey: idKey,
    senderId: senderId,
    chatId: 7,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: idKey,
    createdAt: at(hour),
    updatedAt: at(hour),
    editedAt: null,
    deletedAt: null,
  );

  ChatOutboxMessageEntry outbox(String idKey, {int? hour}) =>
      ChatOutboxMessageEntry(idKey: idKey, content: idKey, chatId: 7, createdAt: hour == null ? null : at(hour));

  List<String> keys(ChatThread thread) => [
    for (final entry in thread.sending) 'sending:${entry.idKey}',
    for (final row in thread.rows) row.message?.idKey ?? 'failed:${row.outbox!.idKey}',
  ];

  test('a failed message stays at the time it was sent, under what the other side wrote later', () {
    final thread = ChatThread.of(
      messages: [stored('reply', 'peer', 12), stored('question', 'peer', 9)],
      outbox: [outbox('mine', hour: 10).toFailed()],
    );

    expect(keys(thread), ['reply', 'failed:mine', 'question']);
    expect(thread.rows[1].time, at(10));
    expect(thread.rows[1].senderId('me'), 'me');
  });

  test('a message on its way is the newest of all, whatever its time', () {
    final thread = ChatThread.of(
      messages: [stored('reply', 'peer', 12)],
      outbox: [outbox('first', hour: 10), outbox('second', hour: 11)],
    );

    expect(keys(thread), ['sending:second', 'sending:first', 'reply']);
  });

  test('messages on their way are newest first by the time sent, whatever order the outbox is read in', () {
    // The old one was retried: it keeps its row, its time is now the latest.
    final thread = ChatThread.of(
      messages: const [],
      outbox: [outbox('retried', hour: 14), outbox('newer', hour: 13), outbox('untimed')],
    );

    expect(keys(thread), ['sending:retried', 'sending:newer', 'sending:untimed']);
  });

  test('a failed message sent again is on its way and the newest once more', () {
    final failed = outbox('mine', hour: 10).toFailed();
    final retried = failed.retry(at(13));

    expect(retried.isFailed, isFalse);
    expect(retried.createdAt, at(13));
    expect(keys(ChatThread.of(messages: [stored('reply', 'peer', 12)], outbox: [retried])), ['sending:mine', 'reply']);
  });

  test('a failed message with no time, stored before the time was kept, stays the newest', () {
    final thread = ChatThread.of(messages: [stored('reply', 'peer', 12)], outbox: [outbox('old').toFailed()]);

    expect(keys(thread), ['sending:old', 'reply']);
  });

  test('failed messages keep their order among themselves, and one sent at the time of a stored one goes after it', () {
    final thread = ChatThread.of(
      messages: [stored('later', 'peer', 12), stored('same', 'peer', 10)],
      outbox: [outbox('a', hour: 10).toFailed(), outbox('b', hour: 11).toFailed()],
    );

    expect(keys(thread), ['later', 'failed:b', 'failed:a', 'same']);
  });

  test('a stored copy of a message still in the outbox is drawn once, by the outbox entry', () {
    final thread = ChatThread.of(
      messages: [stored('mine', 'me', 10), stored('question', 'peer', 9)],
      outbox: [outbox('mine', hour: 10).toFailed()],
    );

    expect(keys(thread), ['failed:mine', 'question']);
  });
}
