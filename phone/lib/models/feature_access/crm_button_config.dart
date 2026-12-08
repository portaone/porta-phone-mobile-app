import 'package:flutter/widgets.dart';

import 'package:equatable/equatable.dart';

import '../embedded/embedded.dart';

/// Which way a call went, as the CRM page is told in `{direction}`.
enum CrmCallDirection {
  /// The call came in to this user.
  inbound,

  /// The call was placed by this user.
  outbound,
}

/// The CRM button of the call screen, resolved from the app configuration
/// (`callConfig.crmButton`) and the embedded resource it names.
///
/// The page address is kept as the configuration wrote it, in [uriTemplate],
/// rather than taken from [page]: a parsed address has its `{` and `}` already
/// percent-encoded, and the placeholders would be found only in that form.
class CrmButtonConfig extends Equatable {
  const CrmButtonConfig({
    required this.page,
    required this.uriTemplate,
    this.icon,
    this.titleL10n,
    this.minNumberDigits = defaultMinNumberDigits,
  });

  /// Five digits and more: shorter numbers are extensions of the same
  /// PBX, whose calls have no customer record behind them.
  static const int defaultMinNumberDigits = 5;

  /// Replaced by the remote number of the call.
  static const String numberPlaceholder = '{number}';

  /// Replaced by `inbound` or `outbound`.
  static const String directionPlaceholder = '{direction}';

  /// The embedded page the button opens: its payload, reconnect and result
  /// strategies. Its address is [uriTemplate] with the placeholders filled in.
  final EmbeddedData page;

  /// The page address as configured, placeholders included.
  final String uriTemplate;

  /// The configured icon; null means the app's own.
  final IconData? icon;

  /// The configured name of the button and title of the page: a localization
  /// key or the text itself; null means the app's own wording.
  final String? titleL10n;

  /// How many digits the remote number must have for the button to show.
  final int minNumberDigits;

  /// The digits of [number], whatever else it carries: `+`, spaces, dashes,
  /// brackets, a `sip:` prefix or a domain.
  static int digitCount(String number) => _digit.allMatches(number).length;

  static final _digit = RegExp('[0-9]');

  /// Whether the button is offered for a call with [number] on the other end.
  bool appliesTo(String number) => digitCount(number) >= minNumberDigits;

  /// The page address for a call with [number] going [direction]; both values
  /// are URL-encoded, so a `+` or a space in the number cannot change the
  /// meaning of the address.
  Uri uriFor({required String number, required CrmCallDirection direction}) {
    final filled = _replace(
      _replace(uriTemplate, numberPlaceholder, Uri.encodeComponent(number)),
      directionPlaceholder,
      Uri.encodeComponent(direction.name),
    );
    return Uri.parse(filled);
  }

  /// The page to open for a call with [number] going [direction].
  EmbeddedData pageFor({required String number, required CrmCallDirection direction}) {
    return EmbeddedData(
      id: page.id,
      uri: uriFor(number: number, direction: direction),
      reconnectStrategy: page.reconnectStrategy,
      resultStrategy: page.resultStrategy,
      titleL10n: titleL10n ?? page.titleL10n,
      payload: page.payload,
      enableConsoleLogCapture: page.enableConsoleLogCapture,
    );
  }

  /// Replaces [placeholder] as written and in its percent-encoded form, which
  /// a configuration copied from a browser's address bar carries instead.
  static String _replace(String template, String placeholder, String value) {
    final encoded = placeholder.replaceAll('{', '%7B').replaceAll('}', '%7D');
    return template
        .replaceAll(placeholder, value)
        .replaceAll(RegExp(RegExp.escape(encoded), caseSensitive: false), value);
  }

  @override
  List<Object?> get props => [page, uriTemplate, icon, titleL10n, minNumberDigits];
}
