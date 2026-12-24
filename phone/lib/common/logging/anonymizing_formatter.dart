import 'package:logging/logging.dart';
import 'package:logging_appenders/logging_appenders.dart';

import 'sql_values.dart';

/// Masks sign-in credentials and personal data in the text a record is
/// formatted to. There is no way to turn it off.
///
/// A credential - a session token, a config token, a password, a TURN one - lets whoever
/// reads the log sign in as the user. Both are masked wherever the text leaves
/// the app: the receiver of remote logs, the log file a user sends, a crash
/// report.
///
/// The whole output of the wrapped formatter is masked - the message, the
/// error, the stack trace and any cause - because an exception text carries
/// the same addresses, numbers and URIs as a message does: a connection that
/// failed names its URL, and the URL of a socket carries the session token.
///
/// The text carries no colour codes: they are of no use off the device, and
/// an escape sequence such as `ESC[35m` ends in a word character, so a rule
/// anchored at a word boundary would miss a number or an address that opens
/// the message.
class AnonymizingFormatter extends LogRecordFormatter {
  const AnonymizingFormatter({this.wrappedFormatter = const DefaultLogRecordFormatter()});

  final LogRecordFormatter wrappedFormatter;

  @override
  StringBuffer formatToStringBuffer(LogRecord rec, StringBuffer sb) {
    var formatted = wrappedFormatter.formatToStringBuffer(rec, StringBuffer()).toString();
    // Part by part: the values of a statement run to the end of the error text, and in the whole
    // record the stack trace stands behind it.
    for (final part in [rec.message, if (rec.error != null) '${rec.error}']) {
      final cleaned = withoutSqlValues(part);
      if (cleaned != part) formatted = formatted.replaceAll(part, cleaned);
    }
    return sb..write(_mask(formatted));
  }

  /// The rest of a JSON string field after its name, an escaped quote in the value included.
  static const _jsonValue = r'\s*:\s*"(?:[^"\\]|\\.)+"';

  static final _credentialRules = <(RegExp, String Function(Match))>[
    // A session token of WebTrit Core is a Phoenix token: `XCP.` and
    // base64url segments when encrypted, `SFMyNTY.` when signed. It runs
    // first, so no other rule takes a piece of it for a number or an address.
    (RegExp(r'\b(?:XCP|SFMyNTY)\.[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*'), (Match _) => '[REDACTED_TOKEN]'),
    (RegExp(r'eyJ[a-zA-Z0-9._-]+'), (Match _) => '[REDACTED_TOKEN]'),
    (RegExp('"config_token"$_jsonValue'), (Match _) => '[REDACTED_CONFIGTOKEN]'),
    (RegExp('"pending_login_token"$_jsonValue'), (Match _) => '[REDACTED_PENDINGLOGINTOKEN]'),
    (RegExp('"password"$_jsonValue'), (Match _) => '[REDACTED_PASSWORD]'),
    (RegExp('"credential"$_jsonValue'), (Match _) => '"credential":"[REDACTED_CREDENTIAL]"'),
    // Any other field named as a token, in either spelling: `refresh_token`, `refreshToken`.
    (RegExp('"(\\w*token)"$_jsonValue', caseSensitive: false), (Match m) => '"${m[1]}":"[REDACTED_TOKEN]"'),
    // The same field in a printed Dart map or object, only where the name cannot be a word of a sentence.
    (
      RegExp(r'\b(\w+(?:Token|_token)|credential): (?!null\b|[\[{])[^\s,})\]]+'),
      (Match m) => '${m[1]}: [REDACTED_TOKEN]',
    ),
    // A parameter of a URL.
    (
      RegExp(r'([?&#](?:\w*token|password)=)(?!\[)[^&#\s"<>,)]+', caseSensitive: false),
      (Match m) => '${m[1]}[REDACTED_TOKEN]',
    ),
    (RegExp(r'\bBearer (?!\[)[A-Za-z0-9._~+/=-]{8,}'), (Match _) => 'Bearer [REDACTED_TOKEN]'),
    // A push token: the secret half of an FCM one, and an APNs one, which is hex.
    (RegExp(r':APA91[A-Za-z0-9_-]+'), (Match _) => ':[REDACTED_PUSHTOKEN]'),
    (RegExp(r'\b[0-9a-fA-F]{64,}\b'), (Match _) => '[REDACTED_PUSHTOKEN]'),
  ];

  // The SIP URI rule runs before the e-mail one: `sip:1234@example.com` would
  // otherwise be taken for an address and lose its host, which is not personal
  // and is what a reader of the log needs.
  static final _personalRules = <(RegExp, String Function(Match))>[
    (RegExp(r'\b(sips?):[^@\s;>"<,]+@', caseSensitive: false), (Match m) => '${m[1]}:[REDACTED]@'),
    (RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b'), (Match _) => '[REDACTED_EMAIL]'),
    (RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b'), (Match _) => '[REDACTED_IPADDRESS]'),
    (RegExp(r'\bport\s*=\s*\d+\b'), (Match _) => '[REDACTED_PORT]'),
    (RegExp(r'\b\d{10,15}\b'), (Match _) => '[REDACTED_PHONENUMBER]'),
    (RegExp(r'"(first_name|last_name|alias_name|company_name)":"[^"]+"'), (Match _) => '[REDACTED_PERSONALINFO]'),
    (RegExp(r'"identifier":"[^"]+"'), (Match _) => '[REDACTED_IDENTIFIER]'),
    (RegExp(r'"user_id":"[^"]+"'), (Match _) => '[REDACTED_USERID]'),
    (RegExp(r'"tenant_id":"[^"]+"'), (Match _) => '[REDACTED_TENANTID]'),
    (RegExp(r'"balance":\{[^}]+\}'), (Match _) => '[REDACTED_BALANCE]'),
    (RegExp(r'"bundle_id":"[^"]+"'), (Match _) => '[REDACTED_BUNDLEID]'),
    (RegExp(r'"login":"[^"]+"'), (Match _) => '[REDACTED_LOGIN]'),
    // A conference guest link PIN, in the link's events and requests and in a
    // guest's knock. It is free text and may carry an escaped quote.
    (RegExp(r'"pin":"(?:[^"\\]|\\.)*"'), (Match _) => '"pin":"[REDACTED_PIN]"'),
    (RegExp(r'"otp_id":"[^"]+"'), (Match _) => '[REDACTED_OTPID]'),
    (RegExp(r'"user_ref":"[^"]+"'), (Match _) => '[REDACTED_USERREF]'),
    (RegExp(r'"code":"[^"]+"'), (Match _) => '[REDACTED_CODE]'),
  ];

  static String _apply(List<(RegExp, String Function(Match))> rules, String input) {
    var masked = input;
    for (final (pattern, replace) in rules) {
      masked = masked.replaceAllMapped(pattern, replace);
    }
    return masked;
  }

  /// [text] - one message or the text of one error - as it may leave the app: without credentials,
  /// personal data and the values an SQL statement was run with.
  static String sanitize(String text) => _mask(withoutSqlValues(text));

  static String _mask(String input) => _apply(_personalRules, _apply(_credentialRules, input));
}
