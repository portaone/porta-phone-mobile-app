import 'package:intl/intl.dart';

/// Provides shared configuration for the voicemail screen,
/// avoiding the need to pass values through constructors.
///
/// Bundles common dependencies like the date formatter and media request
/// headers to simplify access and avoid repetitive context reads. Where a
/// message's audio is kept is the player's business.
///
/// - [dateFormat]: Formatter for displaying timestamps.
/// - [mediaHeaders]: Headers for authenticated media requests.
class VoicemailScreenContext {
  VoicemailScreenContext({required this.dateFormat, required this.mediaHeaders});

  final DateFormat dateFormat;
  final Map<String, String> mediaHeaders;
}
