enum CallProcessingStatus {
  incomingFromPush,
  incomingFromOffer,
  incomingSubmittedAnswer,
  incomingPerformingStarted,
  incomingInitializingMedia,
  incomingRestoringMedia,
  incomingAnswering,

  outgoingCreated,
  outgoingCreatedFromRefer,
  outgoingConnectingToSignaling,
  outgoingInitializingMedia,
  outgoingRestoringMedia,
  outgoingOfferPreparing,
  outgoingOfferSent,
  outgoingRinging,

  connected,
  disconnecting;

  bool get isPreOfferSent => const {
    CallProcessingStatus.outgoingCreated,
    CallProcessingStatus.outgoingCreatedFromRefer,
    CallProcessingStatus.outgoingConnectingToSignaling,
    CallProcessingStatus.outgoingInitializingMedia,
    CallProcessingStatus.outgoingOfferPreparing,
  }.contains(this);

  /// An incoming call ringing, or with its answer submitted to the platform: an answer the
  /// platform performed for it is taken up. At any later step it is a repeat of one taken up
  /// already - the platform's own answer and the one a registration that found the call answered
  /// passes on can both arrive.
  bool get takesPerformedAnswer => const {
    CallProcessingStatus.incomingFromPush,
    CallProcessingStatus.incomingFromOffer,
    CallProcessingStatus.incomingSubmittedAnswer,
  }.contains(this);

  bool get hasPeerConnectionReady => const {
    CallProcessingStatus.outgoingOfferSent,
    CallProcessingStatus.outgoingRinging,
    CallProcessingStatus.connected,
  }.contains(this);
}
