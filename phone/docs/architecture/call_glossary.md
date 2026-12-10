# Call - glossary

The one place where the words of the call feature (`lib/features/call/`) are agreed: what
each one means, what it is not to be confused with, where the word comes from, and the
type or field that carries it. Code, tests, docs and commit messages use them in this sense
and no other.

How the parts work is elsewhere: the bloc in [call_arch.md](../features/call_arch.md), the
room in [call_conference.md](../features/call_conference.md), the screens in
[call_ux.md](../features/call_ux.md), the wire in
[conference_protocol.md](../../packages/signaling/docs/conference_protocol.md).

## Changing the words

- A new name is checked here first. A word already defined is used in its sense; a word
  that is not here is added in the same commit that brings it in.
- A rename of a concept changes its row here in the same commit, and the code, tests and
  docs with it.
- A word Core or the protocol already has is taken as they have it (see "Where the words
  come from"); a word of SIP or WebRTC keeps its standard sense.
- Two things are never named with one word, and one thing never with two. A pair that is
  easy to confuse gets a row in "Pairs kept apart".
- A question not settled yet goes to "Open questions" with the options, and leaves it with
  the decision.

## Naming patterns

| Shape | Means | Examples |
|---|---|---|
| an imperative | a request of the user, or of the owner | `merge`, `addCall`, `setSelfMuted`, `video.setCamera` |
| `on<What>` | something that happened outside: the server, the session, the app, the calls | `onOffer`, `onParticipants`, `video.onEvent` |
| `_on<What>` | a handler of what a part it holds reports | `_onPublication`, `_onScreenLost`, `_onPublisherLimit` |
| `_on<EventClass>` | the bloc's handler registered for an event class, named for the class | `_onCallStarted`, `_onRegistrationChanged`, `_onCallConfigEvent` |
| `__on<EventClass><Variant>` | the bloc's handler of one variant of an event family; the mutations drop the class prefix (`__onMutation<Variant>`) | `__onCallControlEventCameraEnabled`, `__onMutationPerformSetHeld` |
| `_follow<What>` | the bloc reacting in `onChange` to one part of the state changing; the other reactions there are named for what they do | `_followRegistration`, `_followLinkedCall` |
| `_<what happened>` | the room's handler of one of its own steps, named for the step | `VideoDisabledStep` -> `_videoDisabled`, `AnswerTakenStep` -> `_answered` |
| `...Command` | something only the owner can do, asked for by the room (`RoomCodecsCommand` is the codec part asking the room: see Open questions) | `SetCallCameraCommand`, `EndLegCommand` |
| `...Step` | a continuation of the room's own, named for what happened, taken in its turn in the bloc's queue | `AnswerTakenStep`, `VideoDisabledStep` |
| `...Notice` | something the user is to be told; the bloc words it as a notification, or acts on it (a screen the room lost is stopped) | `CameraLimitNotice`, `RoomRefusedNotice`, `ScreenShareLostNotice` |
| `...Notification` | the app's own message, worded for the screen | `ConferenceCameraLimitNotification` |
| `...Update` | one change of the owner's state the room asks for, applied as a whole | `ConferenceUpdate` |

A name says what the thing is, not where it was first needed: a command that goes to any
call is not named for legs, and a plan that also keeps an invitation is not named for the
camera alone.

`ConferenceVideo...` names the protocol's own types (the signalling package:
`ConferenceVideoPublishRequest`, `ConferenceVideoParticipant`) and the session that speaks
it (`ConferenceVideoSession`); what the app keeps above the protocol is named for the room
(`RoomVideo`, `RoomVideoPlan`, `RoomVideoParticipant`); the app types that still carry the
protocol's prefix are listed in Open questions. A value that comes from Core as it is keeps
Core's name: `conferenceVideo` from Core's `conference_video`.

## Calls

| Term | Meaning | In code |
|---|---|---|
| call | one call of this client with one far end, from the offer or the push to the hangup | `ActiveCall` |
| call id | the call's id, the same in signalling, in callkeep and on every device of the account | `ActiveCall.callId` |
| line | the slot of the account a call is on; the handshake says how many there are | `ActiveCall.line`, `CallState.linesCount` |
| guest line | the one call the server carries beyond the account's lines, with no line index | `StateHandshake.guestLine` |
| processing status | where a call stands in its life: incoming, outgoing, connected, disconnecting | `CallProcessingStatus` |
| held | this client put the call on hold | `ActiveCall.held` |
| muted | the call's own microphone is off; on a leg it mirrors the room's self mute as the operating system reports it | `ActiveCall.muted` |
| video | this side's camera intent. On an incoming call it starts from the offer and what the caller says of its camera, as the answer's default; once the call is accepted only this side changes it | `ActiveCall.video` |
| remote camera | whether the far end says it sends a picture | `ActiveCall.remoteCameraEnabled` |
| camera track | the one camera track every call of the client shares; turning a call's camera off disables the track without a new offer | `ActiveCall.localStream`, `hasLocalVideoTrack` |
| transition | an operation on one call the server has not answered yet | `CallTransition` (`leavingRoom`, `releasedFromRoom`) |
| focused call | the call the screen acts on: the user's selection, clamped to the rules | `CallState.focusedCall`, `selectedCallId` |
| placed call focus | a call the user just placed holds the focus, and gives the old selection back when it ends or joins the room | `CallState.placedCallFocus` |
| linked call | a call placed on behalf of a conversation already up, tied to it while it is placed | `LinkedCall`, `LinkedCallPurpose` (`attendedTransfer`, `join`) |
| anchor call | the call a linked call was placed for | `LinkedCall.anchorCallId` |
| blind transfer | the call handed to a number without talking to it first (SIP REFER) | `Transfer.blindTransferSubmitted` |
| attended transfer | the call handed to a second call the user talked to first (REFER with Replaces) | `Transfer.attendedTransferSubmitted` |
| transfer states | a blind transfer being picked, a blind or attended transfer submitted, the server transferring, the transferor asked to confirm, this client asked to take part in somebody's attended transfer | `Transfer.blindTransferInitiated`, `blindTransferSubmitted`, `attendedTransferSubmitted`, `transferring`, `attendedTransferConfirmationRequested`, `inviteToAttendedTransfer` |
| referrer call, replaced call | in an attended transfer, the call handed over (it sends the REFER) and the call it is connected to | `HandOverEntry.referrerCall`, `replacedCall` |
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
| membership | which calls are legs, as the server's list says; what changes in it is a plan the room acts on | `ConferenceMembershipPlan`, `membershipFrom` |
| merge | making a room of answered calls of this client, on numbered lines and not in a transfer | `merge`, `canMerge`, `mergeableCallIds` |
| add | bringing one more call into a room that is up | `addCall`, `canAdd` |
| phase | where the room stands: `none`, `assembling`, `active`, `rejoining` | `ConferencePhase` |
| self mute | the host's microphone off towards the room | `ConferenceState.selfMuted` |
| participant mute | one participant muted for everybody, by the server | `muteParticipant`, `participants[].muted` |
| call outside the room | a call of the host that is not a leg (`!isLeg`) | - |
| live call outside the room | a call outside the room that parks it: answered, not held, not ending, with no transition | `CallState.liveCallsOutsideRoom` |
| parked room | while a live call outside the room stands, nothing of the host goes to the mix and nothing of the mix is heard; the room speaks again when that call ends or is held | `CallState.conferenceMustPark` |
| host away | what the legs' far ends are told of a parked room, by a peer message; it changes nothing on their side | `ConferenceHostAwayPeerMessageRequest`, `ActiveCall.peerReportedConferenceHostAway` |
| call group | the operating system's grouping of the legs (a `Conference` on Android, a call group on iOS); a member of it cannot be held on its own | `setCallGroup('room-<room>', legs)` |
| commands to calls | what the room asks the owner to do to a call: hold or resume it, hold it again after a codec move, renegotiate it, turn its camera; to a leg only, end it with the room | `SetCallHeldCommand`, `RestoreCallHoldCommand`, `RenegotiateCallCommand`, `SetCallCameraCommand`, `EndLegCommand` |
| conversation | one of the two things the room's screen shows: the room, or one call outside it | `ConversationTarget` (`room`, `outside`) |
| leaving the room | a leg the server dropped, on its way to being an ordinary held call | `CallTransition.leavingRoom` |
| released from the room | a leg that came back as an ordinary call while the host was outside the room; silent until a resume is answered | `CallTransition.releasedFromRoom` |

## The room's video

| Term | Meaning | In code |
|---|---|---|
| room's video | the cameras and screens of a room, next to its audio; the host's room or a room this client was invited to | `RoomVideo`, `ConferenceVideoSession` |
| video feeds, screens | the feeds this client receives, kept apart: the participants' cameras (Core's feeds) and their shared screens | `ConferenceState.videoFeeds`, `screens`, `videoOfLine` |
| room calls | the calls the room's video stands on: the legs of the host's room, or the call an invitation came through | `RoomVideo._roomCalls` |
| feed | one camera or screen the room sends, by its number | `ConferenceVideoFeed` |
| subscriber | the connection that receives the room's feeds | `ConferenceVideoPc.subscriber` |
| publisher | the connection that sends this client's camera or screen to the room | `ConferenceVideoPc.publisher` |
| publication | the camera or the screen put in the room, and what became of it: made, refused with a reason, not opened, not made | `PublicationOutcome` (`PublicationMade`, `PublicationRefused`, `PublicationNotOpened`, `PublicationNotMade`) |
| want camera | the user's wish for the camera in the room, kept apart from whether it is published; it waits while the app is in the background | `RoomVideoPlan.wantCamera`, `cameraWanted`, `cameraPaused` |
| publisher limit | the number of publications a room takes; past it the room refuses with code 432 | `onPublisherLimit`, `publisherLimitCode` |
| camera limit | what the user is told of the publisher limit | `CameraLimitNotice`, `ConferenceCameraLimitNotification` |
| video disabled | the room takes no video at all; its calls keep their own | `ConferenceState.videoDisabled`, `VideoDisabledStep` |
| conference video | the deployment's conferences carry video and screen sharing (Core's `conference_video`); the room's video runs only then. The app's capability `isConferenceVideoEnabled` carries it in | `CallState.conferenceVideo`, `RoomVideo(conferenceVideo:)` |
| invitation | the host's room asks this client, the far end of one of its calls, to take part in its video | `InvitedConferenceVideo`, `RoomVideoPlan.invitedLine` |
| presenter | whoever shares a screen in the room, as the room names them | `presenter` |
| speaking | the feeds the room shows as speaking: its `talking` list, or from a Core that sends none its `speaker`, held against flicker | `ConferenceState.speaking`, `InvitedConferenceVideo.speaking`, `SpeakingChangedStep`, `SpeakerHold` |
| screen share | this client's screen sent to a call or to the room | `ScreenShareState`, `CallScreenShareTarget`, `RoomScreenShareTarget` |

## Pairs kept apart

| These | Apart because | Read |
|---|---|---|
| leg - participant | the leg is this client's call, there from the merge's acknowledgement; the participant is the person the server lists, there from its offer and updates. Between the two they differ, so whether a call is in the room is asked of the legs (`isLeg`), whether the server takes a mute for it of the participants (`isReady`) | call_conference.md, The state |
| self mute - participant mute - parked room | self mute is the host's wish for his own microphone towards the room; participant mute is one far end muted for everybody by the server; parking is the room standing aside for a call outside it. A mute set before parking outlives it; parking restores nothing | call_conference.md, Mute; A call outside the room |
| muted (a call) - self mute | a call's own microphone; a leg has none to silence, so a mute asked for a leg is a mute of the room | call_conference.md, Mute |
| held - parked room | hold is the call's, signalled to the far end; parking is the room's own channel, of which the legs' far ends are only told that the host is away (host away). A leg is never held on its own (call group) | call_conference.md, A call outside the room |
| video - remote camera | `video` is this side's camera intent; `remoteCameraEnabled` is what the far end says of its own. Before the answer the far end's reports set both; after it neither changes the other | active_call.dart |
| want camera - publication | the wish is the user's and outlives the background; the publication is what the room took. A camera wanted and not published waits (background, a shared screen) | call_conference.md, Video |
| feed - video feed - screen | a feed is anything the room sends by number; the video feeds are the participants' cameras, the screens their shared screens, kept in two maps | call_conference.md, Video |
| host's room - invited room | the host's room has legs, a mixer connection and `ConferenceState`; a room this client was invited to has neither, only its video through one call (`InvitedConferenceVideo`) | call_conference.md, Video |
| merge - add - calling somebody in | merge makes a room of established calls (`merge`); add brings one more established call into the room (`conference_add`); calling somebody in places a new call and, once it is answered, merges or adds it (a linked call with the purpose `join`) | conference_protocol.md 4.1, 4.2; call_conference.md, Calling somebody in |
| invitation - calling somebody in | an invitation is the host's room asking the far end of one of its calls into its video (`conference_video_invite`); calling somebody in is this client placing a call | conference_protocol.md 19 |
| linked call: join - attended transfer | both place a call for an anchor and give the anchor back when it fails; join merges with it, attended transfer hands the anchor over | linked_call.dart |
| guest line - conference guest | the guest line is the one call beyond the account's lines (`guest_line` of the handshake); a conference guest comes by public link, with no account and no number, waits until the host lets them in, and is then a participant with no call | Core: signaling_sender.ex, conference_guests.ex |
| transition - processing status | the status is where a call stands in its life; a transition is one request about it the server has not answered yet | call_transition.dart |
| selected call - focused call - placed call focus | the selection is the user's tap (`selectedCallId`); the focused call is what the screen acts on, the selection clamped to the rules; the placed call focus is a call just placed holding the focus and giving the selection back | call_state.dart |
| legs - room calls | the legs are the host's room's; the room calls are the calls the room's video stands on: the legs, or the call an invitation came through | room_video.dart |
| membership - call group | membership is which calls are legs, as the server says; the call group is how the operating system shows them | call_conference.md, Joining and leaving; The operating system |
| Notice - Notification | a notice is what the room tells its owner the user is to know; the notification is the app's message worded for the screen | call_conference.md, The room in CallBloc |
| ConferenceVideo... - Room... | the protocol's types and the session that speaks it; the app's parts above the protocol | this page, Naming patterns |

## Where the words come from

Core (the backend's `WebtritCoreApp.Controller.Conference`, `ConferenceVideo` and
`ConferenceGuests`) and the protocol between it and this client use the same words; a
term that differs is not brought in here. SIP gives the call's own words as they are:
REFER, Replaces, early media, ringback, hold. "Leg" is SIP's call leg narrowed to Core's
leg: a call of the host in the room.

| Term | In Core |
|---|---|
| room | the AudioBridge room `Conference` creates, and the VideoRoom room next to it under the same number |
| host | the subscriber whose conference it is (`host_feed`, `host_joined_mixer`) |
| leg | `@type leg` of `Conference`, `join_leg`, `drop_leg`; `sip_leg` of the video |
| line | the key of a leg (`participant_lines`, `add_line`, `remove_line`) |
| participant | the list `participant_lines` sends (`line`, `call_id`, `muted`, and `display` / `number` of a WebTrit far end), and the `participants` of `conference_video_updated` |
| mixer | AudioBridge |
| feed | `@type feed`: the host is 1, the far end of line N is N + 2 (`host_feed`, `leg_feed`), a conference guest from 100 up, with no line |
| publisher, subscriber | the two handles of a client's `peer` in the video room |
| publisher limit | the VideoRoom's `publishers` (`@max_publishers`, 100); Janus refuses past it with 432, passed on as `conference_video_failed` |
| presenter, speaker | `update_presenter`; `elect_speaker` over who is `talking` |
| invitation | `invitation`, sent as `conference_video_invite` (as `conference_joined` with `video: false` when the room has no video) |
| far end | `far_end?` |
| guest line | `guest_line` of the `state` handshake |
| conference guest | a person who comes by public link, with no account and no number (`ConferenceGuests`); waits at the door until the host lets them in, then a participant (`guest: true`) with no call |
| conference video | `conference_video` of `core` in the system info: conferences are on and Janus loads VideoRoom |

## Words not used

| Not | Use | Reason |
|---|---|---|
| room full | publisher limit, camera limit | the person is in the room by voice; only the camera did not fit |
| leg, for a call that is not in the room | call | a leg is a call in the room and nothing else |
| participant, for a leg | leg | the leg is this client's call, there from the merge's acknowledgement; the participant is the person the server lists, there from its offer and updates. They differ in between, and each question is asked of its own: `isLeg` of the client's record, `isReady` of the server's ([call_conference.md, The state](../features/call_conference.md#the-state)) |
| member, for a person in the room | participant | one word for both lists; "member" is left to a call group of the operating system |
| camera plan | room video plan | it keeps the invitation's line too |
| guest, alone | guest line, conference guest | the handshake's guest line and a guest by link are two things |
| park, for an outgoing call waiting for the session | waiting for the session | "parked" is the room's, standing aside for a call outside it |
| set, for recording a wish | want | `wantCamera` records and says whether to publish; it sets nothing on the camera |

## Open questions

Each waits for a decision; the decision moves it into the tables above.

| Question | Options |
|---|---|
| l10n keys named for other things | the keys `notifications_messageSnackBar_conferenceRoomFull` / `..._conferenceRoomFullLimit` (renamed by the camera fix that follows this change), `notifications_messageSnackBar_conferenceVideoLeg` (a call not yet in a room) and `notifications_errorSnackBar_attendedTransferDeclined` / `..._attendedTransferUnanswered` (shown for every linked call) name other things; new keys carry the text to the brands, the catalog keeps the old ones |
| "add participant" | the control, `AddParticipantAvailability`, `placeParticipantCall` and the `invite*` names of the action availability place a linked call with the purpose `join`: keep "add participant" as the name of the control and define it here, or rename to `join` |
| `ParticipantCamera` | it carries the shared screens too: a feed's track (`RoomFeedTrack`), or keep |
| `ConferenceVideoFeed`, `ConferenceVideoFeedsChanged`, `ConferenceVideoSend` | app types with the protocol's prefix: `Room...`, or count them as the session's |
| `LegNegotiation` | it sees calls on their way into the room as well: a call's name, or keep |
| `...Command`, `...Step`, `...Update` outside the room's ports | `RoomCodecsCommand` and its kinds (the codec part asking the room, `AskAgainCommand` a callback), and the utils use them for other roles (`RenegotiationCommand`, `RemoteUpdateStep`, `OfferHoldStep`, `PendingCallUpdate`): rename them, or keep the suffixes to the room's ports |
| `CallUpdate*` - `RemoteUpdate*` | two prefixes for the far end's update: one of them |
| class names that hide the role | `UserMediaBuilder` (a pool), `CallMediaManager` (audio only), `SDPModBuilder` (an editor), `HandshakeProcessor` (a planner), `PushNotificationIsolateManager`, `PeerConnectionPolicyApplier`, `CallErrorReporter` |
| routes, theme keys, screen parameters | `*ScreenPage` against `*Page`; the theme's `callStart` and the unused `swap`; accept against answer; the parameters of `ActiveCallActions`; `hasPeerConnectionReady` |
| dead code | `UncompletedPeerConnectionException`; the events `attendedRequestApproved` / `attendedRequestDeclined`, sent from no code of `lib`: remove, or say what they are kept for |
