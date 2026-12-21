import '../abstract_requests.dart';

/// The client's SDP answer to a `conference_video_offer`, on the subscriber
/// PeerConnection. Refused with `not_subscribed` without a subscription.
class ConferenceVideoAnswerRequest extends SessionRequest {
  const ConferenceVideoAnswerRequest({required super.transaction, required this.jsep, this.offerSession});

  final Map<String, dynamic> jsep;

  /// The session id of the `o=` line of the offer answered: Core ignores an
  /// answer to an offer other than its last one, of a subscription gone since.
  final String? offerSession;

  @override
  List<Object?> get props => [...super.props, jsep, offerSession];

  static const typeValue = 'conference_video_answer';

  factory ConferenceVideoAnswerRequest.fromJson(Map<String, dynamic> json) {
    final requestTypeValue = json[Request.typeKey];
    if (requestTypeValue != typeValue) {
      throw ArgumentError.value(requestTypeValue, Request.typeKey, 'Not equal $typeValue');
    }

    return ConferenceVideoAnswerRequest(
      transaction: json['transaction'] as String,
      jsep: json['jsep'] as Map<String, dynamic>,
      offerSession: json['offer_session'] as String?,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {Request.typeKey: typeValue, 'transaction': transaction, 'offer_session': ?offerSession, 'jsep': jsep};
  }
}
