import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/models/outbox_attempts.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_state_mark.dart';
import 'package:webtrit_phone/l10n/app_localizations_en.g.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  test('the seventh failed send is the last one by default', () {
    const attempts = OutboxAttempts();
    final error = Exception('refused');

    expect(
      [for (var failedBefore = 0; failedBefore < 7; failedBefore++) attempts.isLast(failedBefore, error)],
      [false, false, false, false, false, false, true],
    );
  });

  test('a limit of one makes the first failure the last', () {
    expect(const OutboxAttempts(limit: 1).isLast(0, Exception('refused')), isTrue);
  });

  test('an answer no retry changes makes the first failure the last', () {
    const attempts = OutboxAttempts();

    for (final code in ['forbidden', 'message_not_found', 'chat_not_found']) {
      final error = MessagingSocketException('refused', details: {'code': code}, topic: 'chat:7');
      expect(attempts.isLast(0, error), isTrue, reason: code);
    }
  });

  test('an SMS from a sender the core does not allow fails at once and keeps its code', () {
    const attempts = OutboxAttempts();
    final error = MessagingSocketException('refused', details: {'code': 'sms_toll_free'}, topic: 'sms:7');

    expect(attempts.isLast(0, error), isTrue);
    expect(attempts.refusalCode(error), 'sms_toll_free');
    // The rules can change on the core, so a retry by the user is offered.
    expect(OutboxAttempts.canRetry('sms_toll_free'), isTrue);
  });

  test('a server error or a lost answer is retried', () {
    const attempts = OutboxAttempts();

    for (final code in ['internal_server_error', 'timeout']) {
      final error = MessagingSocketException('failed', details: {'code': code}, topic: 'chat:7');
      expect(attempts.isLast(0, error), isFalse, reason: code);
    }
  });

  test('a send the connection took away is lost, not failed; one with no answer in time is failed', () {
    const attempts = OutboxAttempts();
    MessagingSocketException error(String code) =>
        MessagingSocketException('failed', details: {'code': code}, topic: 'chat:7');

    expect(attempts.isLost(error('socket_closed')), isTrue);
    expect(attempts.isLost(error('channel_closed')), isTrue);
    expect(attempts.isLost(error('timeout')), isFalse);
    expect(attempts.isLost(error('internal_server_error')), isFalse);
    expect(attempts.isLost(Exception('failed')), isFalse);
  });

  test('a failed message keeps the code of a refusal, not of a failure the outbox gave up on', () {
    const attempts = OutboxAttempts();
    MessagingSocketException error(String code) =>
        MessagingSocketException('failed', details: {'code': code}, topic: 'chat:group_mms:7');

    expect(attempts.refusalCode(error('group_mms_too_large')), 'group_mms_too_large');
    expect(attempts.refusalCode(error('internal_server_error')), equals(null));
    expect(OutboxAttempts.canRetry('group_mms_not_supported'), isTrue);
    expect(OutboxAttempts.canRetry('idempotency_key_reused'), isFalse);
    expect(OutboxAttempts.canRetry(null), isTrue);
  });

  group('after a failure', () {
    const attempts = OutboxAttempts(limit: 2);
    MessagingSocketException error(String code) =>
        MessagingSocketException('failed', details: {'code': code}, topic: 'chat:7');

    Future<List<String>> run(int failedBefore, Object e) async {
      final done = <String>[];
      await attempts.afterFailure(
        failedBefore,
        e,
        retryLater: () async => done.add('retry'),
        giveUp: () async => done.add('give up'),
        reportGiveUp: () => done.add('report'),
      );
      return done;
    }

    test('a send the connection took away changes nothing', () async {
      expect(await run(1, error('socket_closed')), isEmpty);
    });

    test('a failure with attempts left is counted', () async {
      expect(await run(0, error('internal_server_error')), ['retry']);
    });

    test('the last attempt gives up and is reported', () async {
      expect(await run(1, error('internal_server_error')), ['give up', 'report']);
    });

    test('a refusal gives up at once and is not reported: it is the core\'s answer, not a fault', () async {
      expect(await run(0, error('forbidden')), ['give up']);
    });
  });

  test('every refusal of the files of a message fails it at once, and each but one says why', () {
    const attempts = OutboxAttempts();
    final l10n = AppLocalizationsEn();
    // The core's refusals of files, each with whether "Not sent" words it: an
    // instance with no file store has nothing an Edit can put right.
    const worded = {
      'attachments_not_supported': false,
      'too_many_attachments': true,
      'attachment_kind_not_allowed': true,
      'attachment_too_large': true,
      'mms_not_supported': true,
      kFilesTooLargeCode: true,
    };

    for (final MapEntry(key: code, value: says) in worded.entries) {
      final error = MessagingSocketException('refused', details: {'code': code}, topic: 'sms:7');
      expect(attempts.isLast(0, error), isTrue, reason: code);
      expect(attempts.refusalCode(error), code, reason: code);
      expect(OutboxAttempts.canRetry(code), isTrue, reason: code);
      for (final kind in ConversationKind.values) {
        final text = sendingFailureText(l10n, NotSent(code), kind: kind);
        expect(text, says ? isNotNull : isNull, reason: '$code in ${kind.name}');
      }
    }
  });

  test('a message whose upload the core did not take for now can be sent again, and "Not sent" says why', () {
    const code = OutboxAttachment.pendingUploadsFailure;

    expect(OutboxAttempts.canRetry(code), isTrue);
    for (final kind in ConversationKind.values) {
      expect(sendingFailureText(AppLocalizationsEn(), const NotSent(code), kind: kind), isNotNull);
    }
  });
}
