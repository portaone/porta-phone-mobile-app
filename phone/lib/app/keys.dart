import 'package:flutter/foundation.dart';

// Each widget key is paired with a String constant that doubles as the
// accessibility identifier (`Semantics.identifier`) of the same control.
// The key is always built from the constant, so the widget-test anchor and
// the accessibility tree anchor cannot drift apart.

const String loginModeScreenSignUpButtonId = 'loginModeScreenSignUpButton';
const loginModeScreenSignUpButtonKey = Key(loginModeScreenSignUpButtonId);
const String loginModeScreenUrlButtonId = 'loginModeScreenUrlButton';
const loginModeScreenUrlButtonKey = Key(loginModeScreenUrlButtonId);
const String loginModeScreenGreetingId = 'loginModeScreenGreeting';
const loginModeScreenGreetingKey = Key(loginModeScreenGreetingId);

const String coreUrlInputId = 'coreUrlInput';
const coreUrlInputKey = Key(coreUrlInputId);
const String coreUrlButtonId = 'coreUrlButton';
const coreUrlButtonKey = Key(coreUrlButtonId);

const String signupEmailInputId = 'signupEmailInput';
const signupEmailInputKey = Key(signupEmailInputId);
const String signupVerifyInputId = 'signupVerifyInput';
const signupVerifyInputKey = Key(signupVerifyInputId);
const String signupEmailButtonId = 'signupEmailButton';
const signupEmailButtonKey = Key(signupEmailButtonId);
const String signupVerifyButtonId = 'signupVerifyButton';
const signupVerifyButtonKey = Key(signupVerifyButtonId);

const String otpInputId = 'otpInput';
const otpInputKey = Key(otpInputId);
const String otpVerifyInputId = 'otpVerifyInput';
const otpVerifyInputKey = Key(otpVerifyInputId);
const String otpButtonId = 'otpButton';
const otpButtonKey = Key(otpButtonId);
const String otpVerifyButtonId = 'otpVerifyButton';
const otpVerifyButtonKey = Key(otpVerifyButtonId);

const String passwordUserInputId = 'passwordUserInput';
const passwordUserInputKey = Key(passwordUserInputId);
const String passwordPasswordInputId = 'passwordPasswordInput';
const passwordPasswordInputKey = Key(passwordPasswordInputId);
const String passwordButtonId = 'passwordButton';
const passwordButtonKey = Key(passwordButtonId);

const String loginTypeSegmentOtpSigninId = 'loginTypeSegmentOtpSignin';
const loginTypeSegmentOtpSigninKey = Key(loginTypeSegmentOtpSigninId);
const String loginTypeSegmentPasswordSigninId = 'loginTypeSegmentPasswordSignin';
const loginTypeSegmentPasswordSigninKey = Key(loginTypeSegmentPasswordSigninId);
const String loginTypeSegmentSignupId = 'loginTypeSegmentSignup';
const loginTypeSegmentSignupKey = Key(loginTypeSegmentSignupId);
const String loginTypeSegmentQrSigninId = 'loginTypeSegmentQrSignin';
const loginTypeSegmentQrSigninKey = Key(loginTypeSegmentQrSigninId);

const String contactsAgreementCheckboxId = 'contactsAgreementCheckbox';
const contactsAgreementCheckboxKey = Key(contactsAgreementCheckboxId);
const String contactsAgreementAcceptButtonId = 'contactsAgreementAcceptButton';
const contactsAgreementAcceptButtonKey = Key(contactsAgreementAcceptButtonId);

const String userAgreementCheckboxId = 'userAgreementCheckbox';
const userAgreementCheckboxKey = Key(userAgreementCheckboxId);
const String userAgreementAcceptButtonId = 'userAgreementAcceptButton';
const userAgreementAcceptButtonKey = Key(userAgreementAcceptButtonId);
const String userAgreementTermsLinkId = 'userAgreementTermsLink';
const userAgreementTermsLinkKey = Key(userAgreementTermsLinkId);

const String permissionsInitButtonId = 'permissionsProcessButton';
const permissionsInitButtonKey = Key(permissionsInitButtonId);
const String permissionTipsButtonId = 'permissionTipsButton';
const permissionTipsButtonKey = Key(permissionTipsButtonId);
const String permissionTipsSettingsButtonId = 'permissionTipsSettingsButton';
const permissionTipsSettingsButtonKey = Key(permissionTipsSettingsButtonId);

const String accountButtonId = 'mainAppBar';
const accountButtonKey = Key(accountButtonId);

/// Whether the session is up, on every main tab: exactly one of the two is on
/// screen - connected once the session is ready, connecting before that - so
/// a flow can wait for the app to be ready without reading the translated
/// status line.
///
/// The state is the id itself, on a node with nothing to say. Any text on a
/// node - a value included - is also what a screen reader speaks, and an
/// untranslated "connected" would be read out ahead of the screen's name.
const String mainAppBarConnectionStatusConnectedId = 'mainAppBarConnectionStatusConnected';
const String mainAppBarConnectionStatusConnectingId = 'mainAppBarConnectionStatusConnecting';

/// The session state that says the phone service cannot serve the account
/// right now, in place of [mainAppBarConnectionStatusConnectingId]: the app is
/// not waiting for a connection of its own, the service refused or never
/// answered.
const String mainAppBarConnectionStatusServiceUnavailableId = 'mainAppBarConnectionStatusServiceUnavailable';
const String settingsLogoutButtonId = 'settingsLogoutButton';
const settingsLogoutButtonKey = Key(settingsLogoutButtonId);

const String confirmDialogYesButtonId = 'confirmDialogYesButton';
const confirmDialogYesButtonKey = Key(confirmDialogYesButtonId);
const String confirmDialogNoButtonId = 'confirmDialogNoButton';
const confirmDialogNoButtonKey = Key(confirmDialogNoButtonId);

/// The OK that closes an acknowledgement on a watch.
const String acknowledgeDialogOkButtonId = 'acknowledgeDialogOkButton';
const acknowledgeDialogOkButtonKey = Key(acknowledgeDialogOkButtonId);

/// The answers of the dialog that asks before an auto-provision link signs
/// another account in over the one signed in now.
const String autoprovisionReloginConfirmButtonId = 'autoprovisionReloginConfirmButton';
const String autoprovisionReloginDeclineButtonId = 'autoprovisionReloginDeclineButton';

const String actionPadVideoCallId = 'actionPadVideoCall';
const actionPadVideoCallKey = Key(actionPadVideoCallId);
const String actionPadBackspaceId = 'actionPadBackspace';
const actionPadBackspaceKey = Key(actionPadBackspaceId);

const String callActionsMuteId = 'callActionsMute';
const callActionsMuteKey = Key(callActionsMuteId);

/// An empty node beside the Mute button while the microphone is muted; absent
/// otherwise. The button keeps [callActionsMuteId] in both states.
const String callActionsMuteOnId = 'callActionsMuteOn';
const String callActionsCameraId = 'callActionsVideoCall';
const callActionsCameraKey = Key(callActionsCameraId);
const String callActionsSpeakerId = 'callActionsSpeaker';
const callActionsSpeakerKey = Key(callActionsSpeakerId);
const String callActionsHoldId = 'callActionsHold';
const callActionsHoldKey = Key(callActionsHoldId);

/// An empty node beside the Hold button while the call is on hold; absent
/// otherwise. The button keeps [callActionsHoldId] in both states.
const String callActionsHoldOnId = 'callActionsHoldOn';
const String callActionsKeypadId = 'callActionsKeypad';
const callActionsKeypadKey = Key(callActionsKeypadId);
const String callActionsHangupId = 'callActionsHangup';
const callActionsHangupKey = Key(callActionsHangupId);
const String callActionsHideKeypadId = 'callActionsHideKeypad';
const callActionsHideKeypadKey = Key(callActionsHideKeypadId);
const String callActionsTransferMenuId = 'callActionsTransferMenu';
const callActionsTransferMenuKey = Key(callActionsTransferMenuId);
const String callActionsTransferMenuBlindInitId = 'callActionsTransferMenuBlindInit';
const callActionsTransferMenuBlindInitKey = Key(callActionsTransferMenuBlindInitId);
const String callActionsTransferMenuAttendedInitId = 'callActionsTransferMenuAttendedInit';
const callActionsTransferMenuAttendedInitKey = Key(callActionsTransferMenuAttendedInitId);
const String callActionsTransferMenuHandOverId = 'callActionsTransferAttendedNumber';
const callActionsTransferMenuHandOverKey = Key(callActionsTransferMenuHandOverId);
const String callActionsTransferMenuAddParticipantId = 'callActionsTransferMenuAddParticipant';
const String callActionsTransferMenuCancelInviteId = 'callActionsTransferMenuCancelInvite';
const String callFrontCameraPreviewId = 'callFrontCameraPreview';
const callFrontCameraPreviewKey = Key(callFrontCameraPreviewId);

/// The frame round the host's camera preview while his room shows him as speaking.
const String callCameraPreviewSpeakingId = 'callFrontCameraPreviewSpeaking';
const String callActiveThumbnailId = 'callActiveThumbnail';
const String callControlsToggleId = 'callControlsToggle';

/// The toolbar menu's entry that starts or stops showing the phone's screen in the call.
const String callActionsScreenShareId = 'callActionsScreenShare';

/// The toolbar button that opens the caller's record in the CRM page the brand configured.
const String callActionsCrmId = 'callActionsCrm';
const callActionsCrmKey = Key(callActionsCrmId);

/// The tile that stands in for the camera preview while the screen is shown, and its Stop.
const String callScreenShareTileId = 'callScreenShareTile';
const String callScreenShareStopId = 'callScreenShareStop';
const String callRowId = 'callRow';

/// The state of a row of the list of calls: exactly one of the three is a
/// child of each row (`callRow`, `callRow2`, ...), so a flow can pick the call
/// that rings or the one on hold without reading the translated badge. As with
/// the connection status of the main screen, the state is the id itself, on a
/// node with nothing to say.
const String callRowStateRingingId = 'callRowStateRinging';
const String callRowStateOnHoldId = 'callRowStateOnHold';
const String callRowStateOnCallId = 'callRowStateOnCall';
const String callMergeButtonId = 'callMergeButton';
const String callAddToConferenceButtonId = 'callAddToConferenceButton';
const String conferenceSelfMuteId = 'conferenceSelfMute';
const String conferenceParkedNoteId = 'conferenceParkedNote';

/// The line under the header of a room somebody else holds that says what stands of this
/// client's own call in it: held, being transferred, muted by the host, the host away.
const String conferenceCallNoteId = 'conferenceCallNote';
const String conferenceParticipantMuteId = 'conferenceParticipantMute';
const String conferenceParticipantHangupId = 'conferenceParticipantHangup';
const String conferenceEndId = 'conferenceEnd';
const String conferenceFullScreenId = 'conferenceFullScreen';
const String conferenceFullScreenBackId = 'conferenceFullScreenBack';
const String conferenceTileId = 'conferenceTile';
const String conferenceTileMuteId = 'conferenceTileMute';
const String conferenceTileMenuId = 'conferenceTileMenu';
const String conferenceTileEndId = 'conferenceTileEnd';

/// The entry of a participant's tile menu on the conference full screen that shows him large.
const String conferenceTileOpenId = 'conferenceTileOpen';

/// The three dots at the top right corner of a participant's tile on the conference full screen:
/// they open the same menu as the tile.
const String conferenceTileMoreId = 'conferenceTileMore';

/// The sign on a participant's tile that his microphone is off for the room.
const String conferenceTileMutedId = 'conferenceTileMuted';

/// The notice on a participant's tile that his video comes in a format this phone cannot decode:
/// his picture is shown with it, not a camera; numbered as his tile.
const String conferenceTileVideoUndecodableId = 'conferenceTileVideoUndecodable';

/// The frame round a participant's tile on the conference full screen while the room shows him as
/// speaking - a big tile, a thumbnail or his shared screen; numbered as his tile.
const String conferenceTileSpeakingId = 'conferenceTileSpeaking';
const String conferenceParticipantMenuId = 'conferenceParticipantMenu';

/// A participant's row of the room's panel on the call screen: a tap opens the room in full screen
/// (back into the room while it stands aside for a call outside it).
const String conferenceParticipantRowId = 'conferenceParticipantRow';

/// The frame round a participant's row of the room's panel while the room shows him as speaking;
/// numbered as his row.
const String conferenceParticipantSpeakingId = 'conferenceParticipantSpeaking';
const String conferenceFullScreenCameraId = 'conferenceFullScreenCamera';
const String conferenceFullScreenSpeakerId = 'conferenceFullScreenSpeaker';
const String conferenceFullScreenMoreId = 'conferenceFullScreenMore';
const String conferenceFullScreenKeypadId = 'conferenceFullScreenKeypad';
const String conferenceFullScreenSwitchCameraId = 'conferenceFullScreenSwitchCamera';
const String conferenceFullScreenHoldId = 'conferenceFullScreenHold';

/// The room's More entry that starts or stops showing the phone's screen to the room.
const String callScreenShareConferenceId = 'callScreenShareConference';

/// The screen a participant shares in the room, in the main place of the room's tiles.
const String callScreenShareConferenceScreenId = 'callScreenShareConferenceScreen';

/// The line above that screen saying who shares it.
const String callScreenShareConferenceLabelId = 'callScreenShareConferenceLabel';

/// The badge on the room's More control while the host shares his screen to the room.
const String callScreenShareConferenceBadgeId = 'callScreenShareConferenceBadge';
const String callActionsScreenShareBadgeId = 'callActionsScreenShareBadge';
const String conferenceParticipantPageId = 'conferenceParticipantPage';
const String conferenceFullScreenMicId = 'conferenceFullScreenMic';
const String conferenceFullScreenAddId = 'conferenceFullScreenAdd';
const String conferenceFullScreenEndId = 'conferenceFullScreenEnd';

/// The notice over the tiles of the full screen that somebody has left the
/// room: its words carry the name, so a flow finds it by this id.
const String conferenceFullScreenNoticeId = 'conferenceFullScreenNotice';

/// The camera of a participant on their row of the conference, numbered as
/// the row's other parts are.
const String conferenceParticipantCameraId = 'conferenceParticipantCamera';

/// The badge on a participant's picture on their row of the conference that their video comes
/// in a format this phone cannot decode, numbered as the row's other parts are.
const String conferenceParticipantVideoUndecodableId = 'conferenceParticipantVideoUndecodable';

// Bottom navigation of the main screen: which tabs are there and what they are
// called both come from the server-side menu configuration, so the entry is
// addressed by the section it opens.
const String favoritesNavBarId = 'favoritesNavBar';
const favoritesNavBarKey = Key(favoritesNavBarId);
const String recentsNavBarId = 'recentsNavBar';
const recentsNavBarKey = Key(recentsNavBarId);
const String contactsNavBarId = 'contactsNavBar';
const contactsNavBarKey = Key(contactsNavBarId);
const String keypadNavBarId = 'keypadNavBar';
const keypadNavBarKey = Key(keypadNavBarId);
const String messagingNavBarId = 'messagingNavBar';
const messagingNavBarKey = Key(messagingNavBarId);
const String voicemailNavBarId = 'voicemailNavBar';
const voicemailNavBarKey = Key(voicemailNavBarId);
const String callCenterNavBarId = 'callCenterNavBar';
const callCenterNavBarKey = Key(callCenterNavBarId);
const String embeddedNavBarIdPrefix = 'embeddedNavBar';

/// Id of the bottom navigation entry that opens the embedded section [id].
///
/// There can be several embedded sections, all of them announced by whatever
/// caption the install configures, so the id they are configured with is the
/// only thing that tells one entry from another.
String embeddedNavBarId(String id) => '$embeddedNavBarIdPrefix${_capitalize(id)}';

/// Key of the same entry, built from [embeddedNavBarId] so the widget-test
/// anchor and the accessibility anchor cannot drift apart.
Key embeddedNavBarKey(String id) => Key(embeddedNavBarId(id));

const String callCenterMasterSwitchId = 'callCenterMasterSwitch';
const callCenterMasterSwitchKey = Key(callCenterMasterSwitchId);
const String callCenterQueueSwitchIdPrefix = 'callCenterQueueSwitch';

/// Id of the control that takes this agent on or off the queue [queueId].
///
/// Every row is the same control over a different queue, and the queue number
/// is what tells them apart to a reader and to an automated run alike.
String callCenterQueueSwitchId(String queueId) => '$callCenterQueueSwitchIdPrefix${_capitalize(queueId)}';

/// Key of the same control, built from [callCenterQueueSwitchId] so the widget
/// test anchor and the accessibility anchor cannot drift apart.
Key callCenterQueueSwitchKey(String queueId) => Key(callCenterQueueSwitchId(queueId));

// Screen anchors: identify the screen itself, so a flow can tell where it is
// before touching a control. Login needs them because the visible captions
// repeat - "Proceed" names the button on four different screens.
const String callerIdScreenId = 'callerIdScreen';
const String chatConversationScreenId = 'chatConversationScreen';
const String contactScreenId = 'contactScreen';
const String destinationNumberPickerId = 'destinationNumberPicker';

String destinationNumberOptionId(int index) => 'destinationNumberOption-$index';
const String loginCoreUrlScreenId = 'loginCoreUrlScreen';
const String loginDeviceLimitScreenId = 'loginDeviceLimitScreen';
const String loginModeScreenId = 'loginModeScreen';
const String loginOtpRequestScreenId = 'loginOtpRequestScreen';
const String loginOtpVerifyScreenId = 'loginOtpVerifyScreen';
const String loginPasswordScreenId = 'loginPasswordScreen';
const String loginQrScreenId = 'loginQrScreen';
const String loginSignupEmbeddedErrorScreenId = 'loginSignupEmbeddedErrorScreen';
const String loginSignupRequestScreenId = 'loginSignupRequestScreen';
const String loginSignupVerifyScreenId = 'loginSignupVerifyScreen';
const String smsConversationScreenId = 'smsConversationScreen';

/// The notice in place of the message field of an SMS conversation whose
/// number of the user's may not send texts (a toll-free one, where the core
/// says so), so a flow can tell it from one it can write to.
const String smsReadOnlyNoticeId = 'smsReadOnlyNotice';

/// A group MMS conversation and its info sheet. The notice in place of the
/// reply field of a group too big to reply to carries an id of its own, so a
/// flow can tell such a group from one it can write to.
const String groupMmsConversationScreenId = 'groupMmsConversationScreen';
const String groupMmsInfoScreenId = 'groupMmsInfoScreen';
const String groupMmsReadOnlyNoticeId = 'groupMmsReadOnlyNotice';
const String groupMmsInfoOpenId = 'groupMmsInfoOpen';
const String groupMmsInfoDeleteId = 'groupMmsInfoDelete';

/// The retry of a group conversation that could not be opened.
const String groupMmsConversationRetryId = 'groupMmsConversationRetry';

/// The new SMS sheet where several recipients may be picked: the button that
/// adds the typed number, the one that goes on to the conversation, and one
/// chip per recipient, named by its number - the number is what a flow knows.
const String smsBuilderCreateGroupId = 'smsBuilderCreateGroup';
const String smsBuilderBackId = 'smsBuilderBack';
const String smsBuilderAddRecipientId = 'smsBuilderAddRecipient';
const String smsBuilderWriteToNumberId = 'smsBuilderWriteToNumber';
const String smsBuilderNextId = 'smsBuilderNext';
const String smsBuilderRecipientIdPrefix = 'smsBuilderRecipient';

String smsBuilderRecipientId(String number) => '$smsBuilderRecipientIdPrefix-$number';

/// One of the user's own numbers in the choice of which a new SMS or group is
/// sent from, named by the number; a number that may not send it is listed
/// disabled under the same id.
const String smsSenderNumberIdPrefix = 'smsSenderNumber';

String smsSenderNumberId(String number) => '$smsSenderNumberIdPrefix-$number';

// The rows of the conversation lists the app added with group MMS: a first
// message not sent yet, by its idempotency key, and a group, by its id.
const String conversationsDraftIdPrefix = 'conversationsDraft';
const String conversationsGroupMmsIdPrefix = 'conversationsGroupMms';

String conversationsDraftId(String idKey) => '$conversationsDraftIdPrefix-$idKey';

String conversationsGroupMmsId(int id) => '$conversationsGroupMmsIdPrefix-$id';

// The bottom of a conversation: the field a message is written in, the arrow
// that sends it, and the bar that appears above them while a message is being
// replied to, changed or passed on. The bar carries the id of what it is for,
// because that is the only thing about it that a flow can rely on - its text
// is the message it quotes.
const String messageInputId = 'messageInput';
const String messageSendId = 'messageSend';
// The control that attaches files, the strip of files picked for the message
// being written, and the control on each that takes it off again.
const String messageAttachId = 'messageAttach';
const String messagePickedFilesId = 'messagePickedFiles';
const String messagePickedFileRemoveId = 'messagePickedFileRemove';
// The menu of the attach control and the sources it offers.
const String messageAttachMenuId = 'messageAttachMenu';
const String messageAttachGalleryId = 'messageAttachGallery';
const String messageAttachCameraPhotoId = 'messageAttachCameraPhoto';
const String messageAttachCameraVideoId = 'messageAttachCameraVideo';
const String messageAttachFileId = 'messageAttachFile';
const String messageAttachContactId = 'messageAttachContact';
// The control that starts recording a voice message, the panel the recording
// runs in, and its two controls.
const String messageVoiceRecordId = 'messageVoiceRecord';
const String messageVoicePanelId = 'messageVoicePanel';
const String messageVoiceCancelId = 'messageVoiceCancel';
const String messageVoiceSendId = 'messageVoiceSend';
// A file in a bubble: of a stored message, and of one still being sent; and
// the full-screen viewer a picture opens in.
const String messageAttachmentTileId = 'messageAttachmentTile';
const String messageOutboxAttachmentTileId = 'messageOutboxAttachmentTile';
// A file shown as a row, a contact's card and the control that calls one of
// its numbers.
const String messageAttachmentRowId = 'messageAttachmentRow';
const String messageOutboxAttachmentRowId = 'messageOutboxAttachmentRow';
const String messageAttachmentContactId = 'messageAttachmentContact';
const String messageAttachmentContactCallId = 'messageAttachmentContactCall';
// A voice message and an audio file in a bubble, and the play / pause
// control of either.
const String messageAttachmentVoiceId = 'messageAttachmentVoice';
const String messageAttachmentAudioId = 'messageAttachmentAudio';
const String messageAttachmentPlaybackId = 'messageAttachmentPlayback';
// The speed of the sound the player of a conversation holds, in its row.
const String messageAttachmentSpeedId = 'messageAttachmentSpeed';
const String attachmentViewerId = 'attachmentViewer';
const String attachmentViewerCloseId = 'attachmentViewerClose';
const String attachmentViewerRetryId = 'attachmentViewerRetry';
// The viewer's page of a video, and its menu of what is done with the file
// on the page. The play control of a video is [messageAttachmentPlaybackId], as
// of a sound in a bubble.
const String attachmentViewerVideoId = 'attachmentViewerVideo';
// What the page of a video shows in place of the picture when the file turns
// out to be a sound alone.
const String attachmentViewerSoundId = 'attachmentViewerSound';
const String attachmentViewerMenuId = 'attachmentViewerMenu';
const String attachmentViewerDownloadId = 'attachmentViewerDownload';
const String attachmentViewerSaveToGalleryId = 'attachmentViewerSaveToGallery';
const String attachmentViewerShareId = 'attachmentViewerShare';
const String messageEditBarId = 'messageEditBar';
const String messageForwardBarId = 'messageForwardBar';
const String messageReplyBarId = 'messageReplyBar';
const String messageExchangeCancelId = 'messageExchangeCancel';
const String messageExchangeConfirmId = 'messageExchangeConfirm';
const String conversationMenuId = 'conversationMenu';

/// The entry of a conversation's menu or info that opens all its pictures,
/// videos and files, and that screen: its anchor, its two tabs and the retry
/// of a tab that could not be loaded. Its items carry the ids of the tiles
/// and rows of a bubble.
const String conversationMediaOpenId = 'conversationMediaOpen';
const String conversationMediaScreenId = 'conversationMediaScreen';
const String conversationMediaTabMediaId = 'conversationMediaTabMedia';
const String conversationMediaTabFilesId = 'conversationMediaTabFiles';
const String conversationMediaRetryId = 'conversationMediaRetry';

/// Where one of the user's own chat messages stands: exactly one of the four is
/// a child of the bubble, so a flow can wait for a message to go out, or to
/// fail, without reading the translated mark. As with the state of a call row,
/// the state is the id itself, on a node with nothing to say.
const String chatMessageStatePendingId = 'chatMessageStatePending';
const String chatMessageStateSentId = 'chatMessageStateSent';
const String chatMessageStateReadId = 'chatMessageStateRead';
const String chatMessageStateFailedId = 'chatMessageStateFailed';

/// The entries of a chat message's menu. Discard throws a failed send away -
/// an unsent message, a failed edit or a failed delete - whichever word it is
/// shown under; Delete asks the server to delete a sent message.
const String chatMessageMenuCopyId = 'chatMessageMenuCopy';
const String chatMessageMenuReplyId = 'chatMessageMenuReply';
const String chatMessageMenuForwardId = 'chatMessageMenuForward';
const String chatMessageMenuEditId = 'chatMessageMenuEdit';
const String chatMessageMenuShareId = 'chatMessageMenuShare';
const String chatMessageMenuRetryId = 'chatMessageMenuRetry';
const String chatMessageMenuDiscardId = 'chatMessageMenuDiscard';
const String chatMessageMenuDeleteId = 'chatMessageMenuDelete';

/// The entry of the user's own group message that lists who got it and who did not.
const String groupMmsMessageMenuDeliveryId = 'groupMmsMessageMenuDelivery';

// Identifier-only entries: controls that have no widget-test key.
const String aboutBackendCapabilitiesButtonId = 'aboutBackendCapabilitiesButton';
const String aboutBackendCapabilitiesId = 'aboutBackendCapabilities';
const String actionPadOverflowId = 'actionPadOverflow';

/// The video call entry of the keypad's overflow menu, which takes the place
/// of the video button when the menu is shown.
const String actionPadOverflowVideoCallId = 'actionPadOverflowVideoCall';
const String appSnackBarId = 'appSnackBar';

/// The snack bar saying that the person called into a call - to join it or
/// to take it over - declined; it carries this id instead of [appSnackBarId],
/// so a flow can tell it from any other message.
const String notificationLinkedCallDeclinedId = 'notificationLinkedCallDeclined';

/// The snack bar saying that the conference's video room has reached its camera
/// limit and this client's camera or screen did not get in; it carries this id
/// instead of [appSnackBarId], so a flow can tell it from any other message.
/// The value is the one the flows have looked for since the notice was added.
const String notificationConferenceCameraLimitId = 'notificationConferenceRoomFull';

/// The snack bar saying that an outgoing call could not be completed, the
/// neutral message of a call the server refused; it carries this id instead
/// of [appSnackBarId], so a flow can tell it from any other message.
const String notificationCallUnableToCompleteId = 'notificationCallUnableToComplete';

/// The snack bar saying that the account has not enough funds for the call
/// (the server named that cause in the hangup); it carries this id instead of [appSnackBarId].
const String notificationCallPaymentRequiredId = 'notificationCallPaymentRequired';

/// The snack bar saying that the dialed number is not covered by the tariff
/// (the server named that cause in the hangup); it carries this id instead of [appSnackBarId].
const String notificationCallDestinationNotCoveredId = 'notificationCallDestinationNotCovered';

/// The snack bar saying that the phone service cannot serve the call right
/// now; it carries this id instead of [appSnackBarId], so a flow can tell it
/// from any other message.
const String notificationCallServiceUnavailableId = 'notificationCallServiceUnavailable';
const String actionPadTransferId = 'actionPadTransfer';
const String actionPadVoiceCallId = 'actionPadVoiceCall';
const String callActionsAcceptId = 'callActionsAccept';
const String callActionsAudioDeviceId = 'callActionsAudioDevice';
const String callActionsOptionsId = 'callActionsOptions';
const String callPullBadgeId = 'callPullBadge';
const String callPullDialogId = 'callPullDialog';
const String callPullPickupId = 'callPullPickup';

/// The number a call goes out with unless a dial code rule says otherwise.
const String callerIdDefaultNumberId = 'callerIdDefaultNumber';

/// The two halves of a new dial code rule: which code it matches, and the
/// number to show for it.
const String callerIdMatchPrefixId = 'callerIdMatchPrefix';
const String callerIdMatchNumberId = 'callerIdMatchNumber';

const String callerIdAddMatchId = 'callerIdAddMatch';
const String callerIdRemoveMatchId = 'callerIdRemoveMatch';
const String callTileDialId = 'callTileDial';
const String callTileMenuId = 'callTileMenu';

/// The Contact action of an opened row: the way from the row to the card of
/// the person.
const String callTileViewContactId = 'callTileViewContact';
const String chatInfoCallId = 'chatInfoCall';
const String chatInfoVideoCallId = 'chatInfoVideoCall';

/// The Notifications row of a conversation's info (and the same entry in a
/// text conversation's menu), and the sheet it opens with one id per choice -
/// built from the choice's name, so a flow asks for "forever", not for the
/// fourth row.
const String chatInfoNotificationsId = 'chatInfoNotifications';
const String notificationMuteSheetId = 'notificationMuteSheet';
const String notificationMuteOptionIdPrefix = 'notificationMuteOption';
const String contactChatId = 'contactChat';
const String contactDialogsSubscriptionId = 'contactDialogsSubscription';
const String contactDialogsSubscriptionInfoId = 'contactDialogsSubscriptionInfo';
const String contactEmailSendId = 'contactEmailSend';
const String contactPhoneChatId = 'contactPhoneChat';
const String contactPhoneMenuId = 'contactPhoneMenu';
const String contactPhoneTransferId = 'contactPhoneTransfer';
const String contactPhoneVideoCallId = 'contactPhoneVideoCall';
const String contactPhoneVoiceCallId = 'contactPhoneVoiceCall';

/// The call to a contact's main number along the bottom of its page on a
/// watch, and the row there that opens that number's call history.
const String contactWatchCallId = 'contactWatchCall';
const contactWatchCallKey = Key(contactWatchCallId);
const String contactWatchCallLogId = 'contactWatchCallLog';
const String contactPresenceLegendId = 'contactPresenceLegend';
const String contactPresenceSubscriptionId = 'contactPresenceSubscription';
const String contactPresenceSubscriptionInfoId = 'contactPresenceSubscriptionInfo';
const String conversationsNewId = 'conversationsNew';
const String diagnosticNetworkTestId = 'diagnosticNetworkTest';
const String diagnosticNetworkTestRefreshId = 'diagnosticNetworkTestRefresh';
const String favoritesReorderId = 'favoritesReorder';
const String loginQrAllowCameraButtonId = 'loginQrAllowCameraButton';
const String loginQrOpenSettingsButtonId = 'loginQrOpenSettingsButton';
const String loginSignupEmbeddedRetryButtonId = 'loginSignupEmbeddedRetryButton';
const String otpVerifyResendButtonId = 'otpVerifyResendButton';
const String passwordObscureToggleId = 'passwordObscureToggle';
const String presenceSettingsActivityId = 'presenceSettingsActivity';
const String presenceSettingsActivityInfoId = 'presenceSettingsActivityInfo';
const String presenceSettingsAvailabilityId = 'presenceSettingsAvailability';
const String presenceSettingsAvailabilityInfoId = 'presenceSettingsAvailabilityInfo';
const String presenceSettingsConfigSectionId = 'presenceSettingsConfigSection';
const String presenceSettingsDndId = 'presenceSettingsDnd';
const String presenceSettingsDndInfoId = 'presenceSettingsDndInfo';
const String presenceSettingsNoteId = 'presenceSettingsNote';
const String presenceSettingsNoteInfoId = 'presenceSettingsNoteInfo';
const String presenceSettingsPresetId = 'presenceSettingsPreset';
const String presenceSettingsScreenId = 'presenceSettingsScreen';
const String presenceSettingsStatusIconClearId = 'presenceSettingsStatusIconClear';
const String presenceSettingsStatusIconPickId = 'presenceSettingsStatusIconPick';
const String registerStatusSwitchId = 'registerStatusSwitch';
const String sessionStatusTileId = 'sessionStatusTile';

/// Around the connection row while it shows a side issue: this prefix and the
/// issue, capitalised - `sessionStatusIssuePushDeliveryUnavailable`.
const String sessionStatusIssueIdPrefix = 'sessionStatusIssue';
const String settingsUserInfoEditId = 'settingsUserInfoEdit';

/// The account number shown under the name at the top of the settings.
const String settingsUserInfoNumberId = 'settingsUserInfoNumber';

/// The About row of the settings list.
const String settingsAboutTileId = 'settingsAboutTile';

/// The Media settings row of the settings list.
const String settingsMediaTileId = 'settingsMediaTile';

/// The Network row of the settings list: how incoming calls arrive, by push or
/// over a connection the app keeps open.
const String settingsNetworkTileId = 'settingsNetworkTile';

/// The Language row of the settings list.
const String settingsLanguageTileId = 'settingsLanguageTile';

/// The Theme row of the settings list.
const String settingsThemeModeTileId = 'settingsThemeModeTile';

/// The Attachments row of the settings list: what of the files of messages is fetched ahead and
/// kept on the device.
const String settingsAttachmentsTileId = 'settingsAttachmentsTile';

/// The rows of the Recents list (all calls and missed ones), one per call
/// record, numbered by position ([numberedId]) on the row's own node, the one
/// that carries its press.
const String recentsCdrItemId = 'recentsCdrItem';

/// The play button of a recorded call's player in its opened row, and the
/// same button while it offers to try a failed recording again.
const String callRecordingPlaybackId = 'callRecordingPlayback';
const String callRecordingRetryId = 'callRecordingRetry';

/// The header of the audio processing section of the media settings.
const String mediaSettingsAudioProcessingSectionId = 'mediaSettingsAudioProcessingSection';

/// Values on the About screen: the Core address the app is connected to and
/// the identifier of this app's session.
const String aboutCoreUrlId = 'aboutCoreUrl';
const String aboutAppSessionIdentifierId = 'aboutAppSessionIdentifier';

/// The edge button of the watch page that sends a page it cannot show to the
/// paired phone: Open on phone, and its Try again once no phone took it.
const String watchOpenOnPhoneId = 'watchOpenOnPhone';
const String watchOpenOnPhoneRetryId = 'watchOpenOnPhoneRetry';

/// The number of the other party on the call screen, whether or not a name
/// is shown above it.
const String callPeerNumberId = 'callPeerNumber';
const String callToolbarNoiseReductionOffId = 'callToolbarNoiseReductionOff';

/// The media state of the call on the call screen's status line: the media
/// connection failed, or the call's audio or video is weak or has recovered.
/// Which of them, its words say.
const String callScreenQualityStatusId = 'callScreenQualityStatus';
const String signupVerifyResendButtonId = 'signupVerifyResendButton';
const String statusIconPickerId = 'statusIconPicker';
const String statusIconPickerSearchId = 'statusIconPickerSearch';
const String statusIconPickerSearchCloseId = 'statusIconPickerSearchClose';
const String statusIconPickerSearchInputId = 'statusIconPickerSearchInput';
const String systemNotificationsBadgeId = 'systemNotificationsBadge';
const String systemNotificationsDeleteAllId = 'systemNotificationsDeleteAll';
const String voicemailFilterPickerId = 'voicemailFilterPicker';
const voicemailFilterPickerKey = Key(voicemailFilterPickerId);
const String voicemailForwardingId = 'voicemailForwarding';
const voicemailForwardingKey = Key(voicemailForwardingId);
const voicemailForwardFailedBadgeKey = Key('voicemailForwardFailedBadge');
const String voicemailMenuId = 'voicemailMenu';
const String voicemailPlaybackId = 'voicemailPlayback';
const String voicemailRetryId = 'voicemailRetry';
const String voicemailTranscriptionCopyId = 'voicemailTranscriptionCopy';
const voicemailTranscriptionLoadingKey = Key('voicemailTranscriptionLoading');
const String voicemailTranscriptionToggleId = 'voicemailTranscriptionToggle';
const String audioClipSpeedId = 'audioClipSpeed';
const String audioClipSpeakerId = 'audioClipSpeaker';
const String nowPlayingBarId = 'nowPlayingBar';
const String nowPlayingPlayPauseId = 'nowPlayingPlayPause';
const String nowPlayingCloseId = 'nowPlayingClose';

/// The voicemail list on a watch: the filter pill, the Try again of a failed
/// read and the Refresh of an empty mailbox; the message's page: the player,
/// its rows and Call back.
const String voicemailWatchFilterId = 'voicemailWatchFilter';
const voicemailWatchFilterKey = Key(voicemailWatchFilterId);
const String voicemailWatchRetryId = 'voicemailWatchRetry';
const String voicemailWatchRefreshId = 'voicemailWatchRefresh';
const String voicemailWatchPlayId = 'voicemailWatchPlay';
const voicemailWatchPlayKey = Key(voicemailWatchPlayId);
const String voicemailWatchHeardId = 'voicemailWatchHeard';
const String voicemailWatchSaveId = 'voicemailWatchSave';
const String voicemailWatchDeleteId = 'voicemailWatchDelete';
const String voicemailWatchRestoreId = 'voicemailWatchRestore';
const String voicemailWatchCallId = 'voicemailWatchCall';
const voicemailWatchCallKey = Key(voicemailWatchCallId);

const String scrollToBottomId = 'scrollToBottomButton';
const scrollToBottomKey = Key(scrollToBottomId);
const String scrollToTopId = 'scrollToTopButton';
const scrollToTopKey = Key(scrollToTopId);
const String webViewReloadId = 'webViewReload';

// Rows of a list of choices: the visible titles are translated, so the option
// itself has to be identified by what it stands for.
const String settingsLanguageOptionIdPrefix = 'settingsLanguageOption';
const String settingsThemeModeOptionIdPrefix = 'settingsThemeModeOption';
const String settingsIncomingCallTypeOptionIdPrefix = 'settingsIncomingCallTypeOption';

/// A type's item in the Network settings list; a tap opens the screen of that type.
const String settingsIncomingCallTypeRowIdPrefix = 'settingsIncomingCallTypeRow';

/// Around a type's item while it shows the warning sign about that type.
const String settingsIncomingCallTypeWarningIdPrefix = 'settingsIncomingCallTypeWarning';

/// The screen of one type: the screen itself, its state (`...StatusActive` / `...StatusInactive`).
/// The button that turns the type on is `settingsIncomingCallTypeOption<Type>`.
const String settingsIncomingCallTypeScreenIdPrefix = 'settingsIncomingCallTypeScreen';
const String settingsIncomingCallTypeStatusIdPrefix = 'settingsIncomingCallTypeStatus';

/// On the push type's screen while pushes are not delivered: the warning and the way to the check.
const String settingsIncomingCallTypePushWarningId = 'settingsIncomingCallTypePushWarning';
const String pushDeliveryOpenDiagnosticButtonId = 'pushDeliveryOpenDiagnosticButton';

/// Push delivery as a row of the Diagnostic screen; the identifier carries what the row says
/// (`pushDeliveryRowNotDelivered`, `pushDeliveryRowDelivered`, `pushDeliveryRowUnknown`,
/// `pushDeliveryRowRunning`, `pushDeliveryRowOffline`).
const String pushDeliveryRowIdPrefix = 'pushDeliveryRow';

/// The push delivery check inside the sheet that row opens. The verdict and each step carry
/// their state in the identifier (`pushDeliveryVerdictNotDelivered`,
/// `pushDeliveryStepDeliveryChannelFailed`; `pushDeliveryVerdictOffline` while our server does not
/// answer), so a test reads it without words.
const String pushDeliveryVerdictIdPrefix = 'pushDeliveryVerdict';
const String pushDeliveryStepIdPrefix = 'pushDeliveryStep';
const String pushDeliveryCheckButtonId = 'pushDeliveryCheckButton';
const String pushDeliveryDismissButtonId = 'pushDeliveryDismissButton';
const String mediaSettingsOptionIdPrefix = 'mediaSettingsOption';

/// The settings of the attachments of messages: the screen, its rows - how large a file is fetched
/// ahead on Wi-Fi and on the mobile network, how long an unused file is kept, the size of the
/// cache - the sheet each row opens, and Clear of the cache. An option of the sheet is
/// `attachmentsSettingsOption<Row><Value>` (`...OptionWifiLimit25`, `...OptionKeepDays30`,
/// `...OptionSizeLimit0` for no limit). The row that opens the screen is
/// [settingsAttachmentsTileId], with the other rows of the settings list.
const String attachmentsSettingsScreenId = 'attachmentsSettingsScreen';
const String attachmentsSettingsWifiLimitId = 'attachmentsSettingsWifiLimit';
const String attachmentsSettingsMobileLimitId = 'attachmentsSettingsMobileLimit';
const String attachmentsSettingsKeepDaysId = 'attachmentsSettingsKeepDays';
const String attachmentsSettingsSizeLimitId = 'attachmentsSettingsSizeLimit';
const String attachmentsSettingsClearId = 'attachmentsSettingsClear';
const String attachmentsSettingsSheetId = 'attachmentsSettingsSheet';
const String attachmentsSettingsOptionIdPrefix = 'attachmentsSettingsOption';

// Category tabs of the status icon picker: the tabs are bare icons, so the id
// is built from the category each one stands for.
const String statusIconPickerCategoryIdPrefix = 'statusIconPickerCategory';

/// Stable automation id of an option row, built from what the option means
/// rather than from its position or its translated title.
String settingsOptionId(String prefix, String value) => '$prefix${_capitalize(value)}';

String _capitalize(String value) => value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

// Keypad keys: keypadKey1..keypadKey0 for the digits, plus the two symbols.
const String keypadNumberInputId = 'keypadNumberInput';
const String keypadKeyIdPrefix = 'keypadKey';
const String keypadKeyStarId = '${keypadKeyIdPrefix}Star';
const String keypadKeyPoundId = '${keypadKeyIdPrefix}Pound';

/// Stable automation id of the keypad key showing [text].
String keypadKeyId(String text) => switch (text) {
  '*' => keypadKeyStarId,
  '#' => keypadKeyPoundId,
  final digit => '$keypadKeyIdPrefix$digit',
};

/// The rows of the contacts lists, numbered by position ([numberedId]) on the
/// row's own node, the one that carries its press. The keys are the same for
/// every row.
const String contactsExtContactTileId = 'contactsExtContactTile';
const contactsExtContactTileKey = Key(contactsExtContactTileId);
const String contactsLocalContactTileId = 'contactsLocalContactTile';
const contactsLocalContactTileKey = Key(contactsLocalContactTileId);
const String contactsLocalGrantAccessId = 'contactsLocalGrantAccess';
const contactsLocalGrantAccessKey = Key(contactsLocalGrantAccessId);
const String contactsLocalChangeSelectionId = 'contactsLocalChangeSelection';
const contactsLocalChangeSelectionKey = Key(contactsLocalChangeSelectionId);

const String contactsTabExtId = 'contactsTabExt';
const contactsTabExtKey = Key(contactsTabExtId);
const String contactsTabLocalId = 'contactsTabLocal';
const contactsTabLocalKey = Key(contactsTabLocalId);
// The contacts screen of a deployment that offers favourites as a filter.
// Its own ids: the two screens are addressed separately so a flow cannot pass
// against whichever of them happens to be on screen.
const String contactsFavoritesReorderId = 'contactsFavoritesReorder';
const contactsFavoritesReorderKey = Key(contactsFavoritesReorderId);
const String contactsSourceFavoritesId = 'contactsSourceFavorites';
const contactsSourceFavoritesKey = Key(contactsSourceFavoritesId);
const String contactsSourcePickerId = 'contactsSourcePicker';
const contactsSourcePickerKey = Key(contactsSourcePickerId);
const String contactsSearchOpenId = 'contactsSearchOpen';
const contactsSearchOpenKey = Key(contactsSearchOpenId);

/// The one address book chip of a contacts list on a watch, in place of the
/// tabs: a tap shows the next book.
const String contactsWatchSourceId = 'contactsWatchSource';
const contactsWatchSourceKey = Key(contactsWatchSourceId);

/// The edge button of a cloud address book on a watch that came back empty
/// or failed, in place of the phone's pull to refresh.
const String contactsWatchRefreshId = 'contactsWatchRefresh';

const String contactsSearchInputId = 'contactsSearchInput';
const contactsSearchInputKey = Key(contactsSearchInputId);
const String contactsSearchInputClearId = 'contactsSearchInputClear';
const contactsSearchInputClearKey = Key(contactsSearchInputClearId);

/// Tabs of the recents section. The same ids serve the local-recents screen
/// and the server-CDRs one: a configuration enables exactly one of them, they
/// draw the same filters under the same captions, and a flow that opens "the
/// missed calls tab" should not have to know which backend answered.
///
/// Both screens currently show `all` and `missed` only - nothing passes a
/// wider filter list yet. The other two are declared so the mapping stays
/// total, and a flow can rely on them the day a build offers them.
const String recentsTabAllId = 'recentsTabAll';
const recentsTabAllKey = Key(recentsTabAllId);
const String recentsTabMissedId = 'recentsTabMissed';
const recentsTabMissedKey = Key(recentsTabMissedId);
const String recentsTabIncomingId = 'recentsTabIncoming';
const recentsTabIncomingKey = Key(recentsTabIncomingId);
const String recentsTabOutgoingId = 'recentsTabOutgoing';
const recentsTabOutgoingKey = Key(recentsTabOutgoingId);
const String recentsTabRecordedId = 'recentsTabRecorded';
const recentsTabRecordedKey = Key(recentsTabRecordedId);

/// The one filter chip of a recents list on a watch, in place of the tabs: a
/// tap moves to the next filter.
const String recentsWatchFilterId = 'recentsWatchFilter';
const recentsWatchFilterKey = Key(recentsWatchFilterId);

/// The edge button of an empty call history on a watch, in place of the
/// phone's pull to refresh.
const String recentsWatchRefreshId = 'recentsWatchRefresh';

/// The call along the bottom of the calls with one number on a watch.
const String callLogWatchCallId = 'callLogWatchCall';
const callLogWatchCallKey = Key(callLogWatchCallId);

/// The video call under the name on the calls with one number on a watch.
const String callLogWatchVideoCallId = 'callLogWatchVideoCall';
const callLogWatchVideoCallKey = Key(callLogWatchVideoCallId);

/// The button that opens the recents actions, and the entry of that menu that
/// clears the whole list. One id each for both recents screens, for the same
/// reason the tabs share theirs.
const String recentsActionsId = 'recentsActions';
const recentsActionsKey = Key(recentsActionsId);
const String recentsClearHistoryActionId = 'recentsClearHistoryAction';
const recentsClearHistoryActionKey = Key(recentsClearHistoryActionId);

/// The filter chooser of the unified recents arrangement, in place of the
/// tabs; its entries carry the tabs' ids.
const String recentsFilterPickerId = 'recentsFilterPicker';
const recentsFilterPickerKey = Key(recentsFilterPickerId);

/// Tabs of the conversations screen; which of them exist depends on what the
/// backend supports, and both carry the same caption style.
const String conversationsTabChatId = 'conversationsTabChat';
const conversationsTabChatKey = Key(conversationsTabChatId);
const String conversationsTabSmsId = 'conversationsTabSms';
const conversationsTabSmsKey = Key(conversationsTabSmsId);

/// The list pill of the conversations on a watch, in place of the tabs.
const String conversationsWatchListId = 'conversationsWatchList';
const conversationsWatchListKey = Key(conversationsWatchListId);

/// The Reply edge button of a conversation on a watch, and the keyboard's
/// field behind it.
const String conversationWatchReplyId = 'conversationWatchReply';
const conversationWatchReplyKey = Key(conversationWatchReplyId);
const conversationWatchReplyInputKey = Key('conversationWatchReplyInput');

const String conversationsSearchInputId = 'conversationsSearchInput';
const conversationsSearchInputKey = Key(conversationsSearchInputId);
const String conversationsSearchInputClearId = 'conversationsSearchInputClear';
const conversationsSearchInputClearKey = Key(conversationsSearchInputClearId);
const String contactPhoneTileId = 'contactPhoneTile';
const contactPhoneTileKey = Key(contactPhoneTileId);
const String contactPhoneTileFavIconId = 'contactPhoneTileFavIcon';
const contactPhoneTileFavIconKey = Key(contactPhoneTileFavIconId);
const String contactEmailTileId = 'contactEmailTile';
const contactEmailTileKey = Key(contactEmailTileId);

// Shown in place of the main screen when its settings could not be loaded from
// the server: load them again, or log out to enter another server.
const String sessionRestartRetryButtonId = 'sessionRestartRetryButton';
const sessionRestartRetryButtonKey = Key(sessionRestartRetryButtonId);
const String sessionRestartLogoutButtonId = 'sessionRestartLogoutButton';
const sessionRestartLogoutButtonKey = Key(sessionRestartLogoutButtonId);

// Dev tools: removes the stored server details and closes the app, so the next
// start runs as the first one after an update.
const String devToolsClearSystemInfoId = 'devToolsClearSystemInfo';
const devToolsClearSystemInfoKey = Key(devToolsClearSystemInfoId);

/// Active sessions: when idle sessions end. The row and the sheet it
/// opens, one id per choice built from what it stands for (`default`, `days7`,
/// `days30`, `days90`, `current`, `other`); the info line shown where the user
/// cannot choose; the back arrow, the number field and the save button of the
/// page "Other" opens in the sheet.
const String sessionsAutoTerminateId = 'sessionsAutoTerminate';
const sessionsAutoTerminateKey = Key(sessionsAutoTerminateId);
const String sessionsAutoTerminateInfoId = 'sessionsAutoTerminateInfo';
const String sessionsAutoTerminateSheetId = 'sessionsAutoTerminateSheet';
const String sessionsAutoTerminateOptionIdPrefix = 'sessionsAutoTerminateOption';
const String sessionsAutoTerminateOtherInputId = 'sessionsAutoTerminateOtherInput';
const String sessionsAutoTerminateOtherSaveId = 'sessionsAutoTerminateOtherSave';
const String sessionsAutoTerminateOtherBackId = 'sessionsAutoTerminateOtherBack';

/// Active sessions and the device limit screen: one row per device other than
/// this one, numbered in the order shown ([numberedId]), and the sign-out
/// button of the row, numbered the same; the row of this device, which has no
/// button, has an id of its own.
const String sessionsTileId = 'sessionsTile';
const String sessionsTileRevokeButtonId = 'sessionsTileRevokeButton';
const String sessionsCurrentTileId = 'sessionsCurrentTile';

/// Active sessions: the button under the list that signs every other device out.
const String sessionsRevokeAllOthersButtonId = 'sessionsRevokeAllOthersButton';

/// Id of the [index]th control in a list of identical ones: the first keeps the
/// plain id, the rest are numbered from two, the way a person would count them.
///
/// A row of a list cannot use the identifier of the thing it shows - a call id
/// is generated at call time and a test cannot know it in advance - so position
/// is what is left to address it by.
String numberedId(String id, int index) => index == 0 ? id : '$id${index + 1}';
