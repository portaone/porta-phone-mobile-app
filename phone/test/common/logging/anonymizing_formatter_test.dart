import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:logging_appenders/base_remote_appender.dart';

import 'package:webtrit_phone/common/logging/anonymizing_formatter.dart';
import 'package:webtrit_phone/common/logging/logging.dart';

class _CapturingAppender extends RemoteLogAppender {
  _CapturingAppender(AnonymizingFormatter formatter)
    : super(formatter: formatter, url: 'https://core.example.com/mobile-logs', minLevel: Level.ALL);

  final capturedLabels = <Map<String, String>>[];

  @override
  Future<void> log(Level logLevel, DateTime time, String line, Map<String, String> lineLabels) async {
    capturedLabels.add(lineLabels);
  }

  @override
  Future<void> sendLogEventsWithHttp(
    List<LogEntry> entries,
    Map<String, String> userProperties,
    Future<void> cancelToken,
  ) async {}
}

void main() {
  const formatter = AnonymizingFormatter(wrappedFormatter: RemoteFormatter());

  String format(AnonymizingFormatter formatter, LogRecord record) =>
      formatter.formatToStringBuffer(record, StringBuffer()).toString();

  group('SIP URIs', () {
    test('lose their user part and keep the host', () {
      expect(
        AnonymizingFormatter.sanitize('INVITE sip:1234@pbx.example.com SIP/2.0'),
        'INVITE sip:[REDACTED]@pbx.example.com SIP/2.0',
      );
      expect(
        AnonymizingFormatter.sanitize('<sips:alice.smith@example.org;transport=tls>'),
        '<sips:[REDACTED]@example.org;transport=tls>',
      );
      expect(
        AnonymizingFormatter.sanitize('From: "Bob" <SIP:+380441234567@sbc.example.com>'),
        contains('SIP:[REDACTED]@sbc.example.com'),
      );
    });

    test('without a user part stay as they are', () {
      expect(AnonymizingFormatter.sanitize('Route: <sip:proxy.example.com;lr>'), 'Route: <sip:proxy.example.com;lr>');
    });
  });

  // Coloured output once hid these: the escape before a WARNING, SEVERE or
  // FINE message ends in a word character, and the rules anchored at a word
  // boundary did not see a number or an address that opens the message.
  group('personal data that opens the message', () {
    for (final level in [Level.FINE, Level.WARNING, Level.SEVERE, Level.SHOUT]) {
      test('is masked at $level', () {
        expect(format(formatter, LogRecord(level, '380501234567 dialed', 'test')), '[REDACTED_PHONENUMBER] dialed');
        expect(format(formatter, LogRecord(level, '10.0.0.1 unreachable', 'test')), '[REDACTED_IPADDRESS] unreachable');
        expect(format(formatter, LogRecord(level, 'port=5060 closed', 'test')), '[REDACTED_PORT] closed');
        expect(
          format(formatter, LogRecord(level, 'sip:alice@example.com rang', 'test')),
          'sip:[REDACTED]@example.com rang',
        );
      });
    }

    test('carries no colour codes', () {
      expect(format(formatter, LogRecord(Level.SEVERE, 'boom', 'test')), isNot(contains('\x1B')));
    });
  });

  group('tokens', () {
    test('a Core session token is masked in a JSON body and in a session dump', () {
      expect(
        AnonymizingFormatter.sanitize('response body: {"token":"XCP.aB3_x-Q.9zZ.k1","user_id":"555001"}'),
        'response body: {"token":"[REDACTED_TOKEN]",[REDACTED_USERID]}',
      );
      expect(
        AnonymizingFormatter.sanitize('Session(coreUrl: null, token: XCP.aB3_x-Q.9zZ.k1, tenantId: )'),
        'Session(coreUrl: null, token: [REDACTED_TOKEN], tenantId: )',
      );
    });

    test('a signed Phoenix token and the access and refresh token fields are masked', () {
      expect(AnonymizingFormatter.sanitize('token SFMyNTY.g2gDbQ.Zk9-x_1'), 'token [REDACTED_TOKEN]');
      expect(
        AnonymizingFormatter.sanitize('{"access_token":"opaque-1","refresh_token":"opaque-2"}'),
        '{"access_token":"[REDACTED_TOKEN]","refresh_token":"[REDACTED_TOKEN]"}',
      );
    });

    test('a conference guest link PIN is masked, an escaped quote in it too', () {
      expect(
        AnonymizingFormatter.sanitize('{"request":"join","transaction":"j1","name":"Ann","pin":"blue \\"door\\""}'),
        '{"request":"join","transaction":"j1","name":"Ann","pin":"[REDACTED_PIN]"}',
      );
      expect(
        AnonymizingFormatter.sanitize('{"event":"conference_guest_link","token":"SFMyNTY.g2gDbQ.Zk9","pin":"0042"}'),
        '{"event":"conference_guest_link","token":"[REDACTED_TOKEN]","pin":"[REDACTED_PIN]"}',
      );
    });

    test('a word that only starts like a token stays', () {
      expect(AnonymizingFormatter.sanitize('XCPU load and XCP alone'), 'XCPU load and XCP alone');
    });
  });

  group('a record', () {
    test('has its error text masked', () {
      final record = LogRecord(
        Level.SEVERE,
        'call failed',
        'test',
        Exception('cannot reach sip:5551234@pbx.example.com from 192.168.1.10, mail bob@example.com'),
      );

      final text = format(formatter, record);

      expect(text, contains('call failed'));
      expect(text, contains('sip:[REDACTED]@pbx.example.com'));
      expect(text, contains('[REDACTED_IPADDRESS]'));
      expect(text, contains('[REDACTED_EMAIL]'));
      expect(text, isNot(contains('5551234')));
      expect(text, isNot(contains('192.168.1.10')));
      expect(text, isNot(contains('bob@example.com')));
    });

    test('has its stack trace masked', () {
      final record = LogRecord(
        Level.SEVERE,
        'boom',
        'test',
        StateError('x'),
        StackTrace.fromString('#0 handle (package:app/a.dart:1) user 380441234567'),
      );

      final text = format(formatter, record);

      expect(text, contains('[REDACTED_PHONENUMBER]'));
      expect(text, isNot(contains('380441234567')));
    });
  });

  test('a line for a crash report loses the token of a failed connection and of a sign-in answer', () {
    expect(
      AnonymizingFormatter.sanitize(
        '[WARNING] SignalingHubModule: hub event: connection failed isRepeated=false -- HttpException: '
        'Connection closed before full header was received, uri = https://core.example.com/signaling/v1?token=XCP.aB3_x-Q.9zZ.k1&force=false',
      ),
      '[WARNING] SignalingHubModule: hub event: connection failed isRepeated=false -- HttpException: '
      'Connection closed before full header was received, uri = https://core.example.com/signaling/v1?token=[REDACTED_TOKEN]&force=false',
    );
    expect(
      AnonymizingFormatter.sanitize('response body: {"token":"opaque","pending_login_token":"p1","user_id":"7"}'),
      'response body: {"token":"[REDACTED_TOKEN]",[REDACTED_PENDINGLOGINTOKEN],[REDACTED_USERID]}',
    );
  });

  test('a credential is masked in every form it is printed in', () {
    for (final (input, expected) in [
      ('{"refreshToken":"s3cret"}', '{"refreshToken":"[REDACTED_TOKEN]"}'),
      ('{"token": "s3cret"}', '{"token":"[REDACTED_TOKEN]"}'),
      ('{"config_token": "s3cret"}', '{[REDACTED_CONFIGTOKEN]}'),
      (r'{"password": "a\"s3cret","x":1}', '{[REDACTED_PASSWORD],"x":1}'),
      ('{"username":"u","credential":"s3cret="}', '{"username":"u","credential":"[REDACTED_CREDENTIAL]"}'),
      ('{refreshToken: s3cret, expiresAt: null}', '{refreshToken: [REDACTED_TOKEN], expiresAt: null}'),
      ('https://h/a?config_token=s3cret&x=1#y', 'https://h/a?config_token=[REDACTED_TOKEN]&x=1#y'),
      ('authorization: Bearer s3cret-value', 'authorization: Bearer [REDACTED_TOKEN]'),
      ('fcm dAbc_1:APA91bs3cret-x', 'fcm dAbc_1:[REDACTED_PUSHTOKEN]'),
      ('apns ${'0aF9' * 16}', 'apns [REDACTED_PUSHTOKEN]'),
    ]) {
      expect(AnonymizingFormatter.sanitize(input), expected, reason: input);
      expect(AnonymizingFormatter.sanitize(expected), expected, reason: 'a second pass over $input');
    }
  });

  test('a text that only speaks of a token stays', () {
    for (final text in [
      'delta: token changed',
      'Failed to fetch external page token: RequestFailure(statusCode: 500)',
      'Session(coreUrl: null, token: null)',
      '{"token":null,"externalPageToken":{"expires_at":"2026"}}',
      'PushTokensState(errorMessage: null, pushToken: null)',
    ]) {
      expect(AnonymizingFormatter.sanitize(text), text);
    }
  });

  test('a record loses the values of an SQL statement and keeps its stack trace', () {
    const error =
        'SqliteException(5): locked\n  Causing statement: INSERT INTO m VALUES (?), parameters: 1, see you\nat five';
    final record = LogRecord(
      Level.SEVERE,
      '[ctx] An error occurred: $error',
      'test',
      Exception(error),
      StackTrace.fromString('#0 handle (package:app/a.dart:1)'),
    );

    final text = format(formatter, record);

    expect(text, isNot(contains('see you')));
    expect(text, isNot(contains('at five')));
    expect('parameters: <removed>'.allMatches(text), hasLength(2));
    expect(text, contains('#0 handle (package:app/a.dart:1)'));
    expect(AnonymizingFormatter.sanitize(record.toString()), isNot(contains('see you')));
  });

  test('the error label sent beside the message is masked too', () {
    final appender = _CapturingAppender(formatter);

    appender.handle(LogRecord(Level.SEVERE, 'failed', 'test', Exception('user bob@example.com at 10.1.2.3')));

    final label = appender.capturedLabels.single['e']!;
    expect(label, isNot(contains('bob@example.com')));
    expect(label, isNot(contains('10.1.2.3')));
    expect(appender.capturedLabels.single['eType'], '_Exception');
  });
}
