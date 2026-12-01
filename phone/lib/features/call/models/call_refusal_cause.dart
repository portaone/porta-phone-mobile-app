/// Why the server refused an outgoing call, for the causes this app has a message for.
///
/// The server names the cause in the hangup; which response code stands for which cause is the
/// server's knowledge, agreed with the operator there, and never reaches the app. The set is
/// open: the server may name a cause this build does not know, and [named] answers null for it.
enum CallRefusalCause {
  /// The account has not enough funds for the call.
  paymentRequired('payment_required'),

  /// The tariff has no rate for the dialed number.
  destinationNotCovered('destination_not_covered');

  const CallRefusalCause(this.wireName);

  /// The name the server sends for this cause.
  final String wireName;

  /// The cause the server calls [wireName], or null when it names none or one this build has
  /// no message for.
  static CallRefusalCause? named(String? wireName) {
    if (wireName == null) return null;
    for (final cause in values) {
      if (cause.wireName == wireName) return cause;
    }
    return null;
  }
}
