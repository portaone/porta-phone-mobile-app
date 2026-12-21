import 'package:logging/logging.dart';
import 'package:logging_appenders/logging_appenders.dart';

enum AnonymizationType { none, full }

/// Masks sign-in credentials in the text a record is formatted to, always,
/// and personal data too when [anonymizationType] asks for it.
///
/// A credential - a session token, a config token, a password - lets whoever
/// reads the log sign in as the user, so it is masked wherever the text
/// leaves the app: the receiver of remote logs, the log file a user sends, a
/// crash report. Personal data is masked only for a receiver that asked.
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
  AnonymizingFormatter({
    this.wrappedFormatter = const DefaultLogRecordFormatter(),
    this.anonymizationType = AnonymizationType.none,
  });

  final LogRecordFormatter wrappedFormatter;

  AnonymizationType anonymizationType;

  @override
  StringBuffer formatToStringBuffer(LogRecord rec, StringBuffer sb) {
    final formatted = wrappedFormatter.formatToStringBuffer(rec, StringBuffer()).toString();
    return sb..write(sanitize(formatted));
  }

  static final _credentialRules = <(RegExp, String Function(Match))>[
    // A session token of WebTrit Core is a Phoenix token: `XCP.` and
    // base64url segments when encrypted, `SFMyNTY.` when signed. It runs
    // first, so no other rule takes a piece of it for a number or an address.
    (RegExp(r'\b(?:XCP|SFMyNTY)\.[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*'), (Match _) => '[REDACTED_TOKEN]'),
    (RegExp(r'"((?:access_|refresh_)?token)":"[^"]+"'), (Match m) => '"${m[1]}":"[REDACTED_TOKEN]"'),
    (RegExp(r'eyJ[a-zA-Z0-9._-]+'), (Match _) => '[REDACTED_TOKEN]'),
    (RegExp(r'"config_token":"[^"]+"'), (Match _) => '[REDACTED_CONFIGTOKEN]'),
    (RegExp(r'"pending_login_token":"[^"]+"'), (Match _) => '[REDACTED_PENDINGLOGINTOKEN]'),
    (RegExp(r'"password":"[^"]+"'), (Match _) => '[REDACTED_PASSWORD]'),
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

  /// [input] with sign-in credentials masked: for a text that leaves the app
  /// outside a formatter, such as a line of a crash report's log.
  static String maskCredentials(String input) => _apply(_credentialRules, input);

  /// [input] with credentials masked, and personal data too unless
  /// [anonymizationType] is [AnonymizationType.none].
  String sanitize(String input) {
    final masked = maskCredentials(input);
    return anonymizationType == AnonymizationType.none ? masked : _apply(_personalRules, masked);
  }
}
