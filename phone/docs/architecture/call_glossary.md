# Call - glossary

The words the call feature (`lib/features/call/`) is written in: what each one means, and
the type or field that carries it. Code, tests, docs and commit messages use them in this
sense and no other. A new name is checked against this page first; a change that renames a
concept or brings in a new one changes this page in the same commit.

How the parts work is elsewhere: the bloc in [call_arch.md](../features/call_arch.md), the
room in [call_conference.md](../features/call_conference.md), the screens in
[call_ux.md](../features/call_ux.md).

## Naming patterns

| Shape | Means | Examples |
|---|---|---|
| an imperative | a request of the user, or of the owner | `merge`, `addCall`, `setSelfMuted`, `video.setCamera` |
| `on<What>` | something that happened outside: the server, the session, the app, the calls | `onOffer`, `onParticipants`, `video.onEvent` |
| `_on<What>` | a handler of what a part it holds reports | `_onPublication`, `_onScreenLost`, `_onPublisherLimit` |
| `_<what happened>` | the room's handler of one of its own steps, named for the step | `VideoDisabledStep` -> `_videoDisabled`, `AnswerTakenStep` -> `_answered` |
| `...Command` | something only the owner can do, asked for by the room | `SetCallCameraCommand`, `EndLegCommand` |
| `...Step` | a continuation of the room's own, named for what happened, taken in its turn in the bloc's queue | `AnswerTakenStep`, `VideoDisabledStep` |
| `...Notice` | something the user is to be told; the bloc words it as a notification | `CameraLimitNotice`, `RoomRefusedNotice` |
| `...Notification` | the app's own message, worded for the screen | `ConferenceCameraLimitNotification` |
| `...Update` | one change of the owner's state the room asks for, applied as a whole | `ConferenceUpdate` |

A name says what the thing is, not where it was first needed: a command that goes to any
call is not named for legs, and a plan that also keeps an invitation is not named for the
camera alone.

`ConferenceVideo...` names the protocol's own types (the signalling package:
`ConferenceVideoPublishRequest`, `ConferenceVideoParticipant`) and the session that speaks
it (`ConferenceVideoSession`); what the app keeps above the protocol is named for the room
(`RoomVideo`, `RoomVideoPlan`, `RoomVideoParticipant`).

## Calls

| Term | Meaning | In code |
|---|---|---|
| call | one call of this client with one far end, from the offer or the push to the hangup | `ActiveCall` |
| call id | the call's id, the same in signalling, in callkeep and on every device of the account | `ActiveCall.callId` |
| line | the slot of the account a call is on; the handshake says how many there are | `ActiveCall.line`, `CallState.linesCount` |
| processing status | where a call stands in its life: incoming, outgoing, connected, disconnecting | `CallProcessingStatus` |
| held | this client put the call on hold | `ActiveCall.held` |
| muted | the call's own microphone is off | `ActiveCall.muted` |
| video | the user wants this client's camera in the call; a wish of this side, never read from the far end's offer | `ActiveCall.video` |
| remote camera | whether the far end says it sends a picture | `ActiveCall.remoteCameraEnabled` |
| camera track | the one camera track every call of the client shares; turning a call's camera off disables the track without a new offer | `ActiveCall.localStream`, `hasLocalVideoTrack` |
| transition | an operation on one call the server has not answered yet | `CallTransition` (`leavingRoom`, `releasedFromRoom`) |
| focused call | the call the screen acts on: the user's selection, clamped to the rules | `CallState.focusedCall`, `selectedCallId` |
| placed call focus | a call the user just placed holds the focus, and gives the old selection back when it ends or joins the room | `CallState.placedCallFocus` |
| linked call | a call placed on behalf of a conversation already up, tied to it while it is placed | `LinkedCall`, `LinkedCallPurpose` (`attendedTransfer`, `join`) |
| anchor call | the call a linked call was placed for | `LinkedCall.anchorCallId` |
| blind transfer | the call handed to a number without talking to it first (SIP REFER) | `Transfer.blindTransferTransferSubmitted` |
| attended transfer | the call handed to a second call the user talked to first (REFER with Replaces) | `Transfer.attendedTransferTransferSubmitted` |
| hand over | the attended transfers the transfer menu offers: each entry names the two calls a pick connects | `HandOver`, `HandOverEntry` |
| Call Pull | taking over a call of the account that runs on another device | `CallPullCubit` |
| early media | audio the far end sends before the answer: a network ringback, an announcement | `ActiveCall.earlyMedia` |
| ringback | the tone the caller hears while the far end rings, the local one when no early media comes | `OutgoingRingbackController` |

## The room this client hosts

| Term | Meaning | In code |
|---|---|---|
| room (conference) | the server's mixer room that the calls of this client were merged into; everybody in it hears everybody | `ConferenceState`, `ConferenceRoom` |
| host | this client, when the room is its own | - |
| leg | a call of this client that is in the room; its own connection stays open and carries no audio | `ConferenceState.legs`, `isLeg` |
| participant | a person in the room, as the server lists them: in the audio list the far ends, never the host; in the video list everyone but this client, the host too when it is somebody else | `ConferenceState.participants`, `isReady`; `RoomVideoParticipant`, `InvitedParticipant` |
| mixer connection | the host's one connection to the room, next to the legs: the microphone up, the mix down; not a call | `ConferencePeerConnection` |
| merge | making a room of calls the client holds | `merge`, `canMerge`, `mergeableCallIds` |
| add | bringing one more call into a room that is up | `addCall`, `canAdd` |
| phase | where the room stands: `none`, `assembling`, `active`, `rejoining` | `ConferencePhase` |
| self mute | the host's microphone off towards the room | `ConferenceState.selfMuted` |
| participant mute | one participant muted for everybody, by the server | `muteParticipant`, `participants[].muted` |
| call outside the room | a call of the host that is not a leg; while one is live the room stands aside | `CallState.liveCallsOutsideRoom` |
| commands to calls | what the room asks the owner to do to a call: hold or resume it, hold it again after a codec move, renegotiate it, turn its camera; to a leg only, end it with the room | `SetCallHeldCommand`, `RestoreCallHoldCommand`, `RenegotiateCallCommand`, `SetCallCameraCommand`, `EndLegCommand` |
| conversation | one of the two things the room's screen shows: the room, or one call outside it | `ConversationTarget` (`room`, `outside`) |
| leaving the room | a leg the server dropped, on its way to being an ordinary held call | `CallTransition.leavingRoom` |
| released from the room | a leg that came back as an ordinary call while the host was outside the room; silent until a resume is answered | `CallTransition.releasedFromRoom` |

## The room's video

| Term | Meaning | In code |
|---|---|---|
| room's video | the cameras and screens of a room, next to its audio; the host's room or a room this client was invited to | `RoomVideo`, `ConferenceVideoSession` |
| room calls | the calls the room's video stands on: the legs of the host's room, or the call an invitation came through | `RoomVideo._roomCalls` |
| feed | one camera or screen the room sends, by its number | `ConferenceVideoFeed` |
| subscriber | the connection that receives the room's feeds | `ConferenceVideoPc.subscriber` |
| publisher | the connection that sends this client's camera or screen to the room | `ConferenceVideoPc.publisher` |
| publication | the camera or the screen put in the room, and what became of it: made, refused with a reason, not opened, not made | `PublicationOutcome` (`PublicationMade`, `PublicationRefused`, `PublicationNotOpened`, `PublicationNotMade`) |
| want camera | the user's wish for the camera in the room, kept apart from whether it is published; it waits while the app is in the background | `RoomVideoPlan.wantCamera`, `cameraWanted`, `cameraPaused` |
| publisher limit | the number of publications a room takes; past it the room refuses with code 432 | `onPublisherLimit`, `publisherLimitCode` |
| camera limit | what the user is told of the publisher limit | `CameraLimitNotice`, `ConferenceCameraLimitNotification` |
| video disabled | the room takes no video at all; its calls keep their own | `ConferenceState.videoDisabled`, `VideoDisabledStep` |
| video allowed | the server lets this client take part in room video | `RoomVideo(videoAllowed:)` |
| invitation | the host's room asks this client, the far end of one of its calls, to take part in its video | `InvitedConferenceVideo`, `RoomVideoPlan.invitedLine` |
| presenter | whoever shares a screen in the room, as the room names them | `presenter` |
| speaker | the feed the room shows as speaking, held against flicker | `ConferenceState.speaker`, `SpeakerHold` |
| screen share | this client's screen sent to a call or to the room | `ScreenShareState`, `CallScreenShareTarget`, `RoomScreenShareTarget` |

## Words not used

| Not | Use | Reason |
|---|---|---|
| room full | publisher limit, camera limit | the person is in the room by voice; only the camera did not fit |
| leg, for a call that is not in the room | call | a leg is a call in the room and nothing else |
| participant, for a leg | leg | the leg is this client's call, there from the merge's acknowledgement; the participant is the person the server lists, there from its offer and updates. They differ in between, and each question is asked of its own: `isLeg` of the client's record, `isReady` of the server's ([call_conference.md, The state](../features/call_conference.md#the-state)) |
| member, for a person in the room | participant | one word for both lists; "member" is left to a call group of the operating system |
| camera plan | room video plan | it keeps the invitation's line too |
| set, for recording a wish | want | `wantCamera` records and says whether to publish; it sets nothing on the camera |
