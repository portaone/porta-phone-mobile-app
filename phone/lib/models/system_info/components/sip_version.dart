import 'package:equatable/equatable.dart';
import 'package:pub_semver/pub_semver.dart';

class SipVersion with Equatable {
  SipVersion({this.version});

  final String? version;

  /// Whether this SIP plugin of the gateway resumes a call whose audio the
  /// far end had narrowed: from 0.0.11 its unhold offers sendrecv and it
  /// renegotiates this side. An older one offers the narrowed direction
  /// again, which leaves the far end on hold for good.
  bool get resumesNarrowedCalls {
    final version = this.version;
    if (version == null) return false;
    try {
      return Version.parse(version) >= Version(0, 0, 11);
    } on FormatException {
      return false;
    }
  }

  @override
  List<Object?> get props => [version];

  @override
  bool get stringify => true;
}
