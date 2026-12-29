# Voicemail

The mailbox: what the backend recorded for this account, and everything the
person can do with one message - hear it, keep it, throw it away, call back,
open the caller's card, pass it to a colleague.
Last reviewed: 2026-12-29.

## Where it lives

```
lib/features/voicemail/
  bloc/        VoicemailCubit + VoicemailState (one screen), VoicemailPlaybackController
  cubits/      VoicemailSessionCubit (what the whole session shares)
  models/      ForwardVoicemailPurpose, VoicemailForward, VoicemailForwardOutcome, VoicemailScreenContext
  utils/       VoicemailForwarding (saying how a forward went), media headers
  view/        the router page, the two hosts, the screen
  widgets/     the list body, a tile, playback, filters, header actions
lib/repositories/voicemail/   VoicemailRepository - the only thing that talks to the backend and the database
```

## Two hosts, one screen

The same list is reached two ways, and each brings its own chrome:

| Host | File | Where it appears |
|---|---|---|
| A section of the bottom menu | `view/voicemail_tab_page.dart` -> `voicemail_tab_screen.dart` | when the brand's `app.config.json` configures a voicemail tab |
| A sub-screen of settings | `view/voicemail_screen_host.dart` | always, under Settings |

Both wrap `VoicemailScreen` in `VoicemailScreenHost`, which builds
`VoicemailCubit`, the playback controller and `VoicemailScreenContext` (the
media cache path, the date format and the headers an authenticated media
request needs).

## Who holds what

Two cubits, split by how long what they hold has to live, and no copy of either
in the other.

| | `VoicemailSessionCubit` | `VoicemailCubit` |
|---|---|---|
| Lives | the whole session, provided eagerly in `main_shell_blocs.dart` | one screen, built by `VoicemailScreenHost` |
| Holds | the stored mailbox, the count of waiting messages, the forwarders' names, how the last read of the mailbox went, where each forward stands | which view is on, what is picked, the trash and how its read went, whether an action of this screen is in progress |
| Does | reads the mailbox when asked, passes a message to a colleague | everything the person does to a message, and says what came of it |

The mailbox is the session's because it outlives any one screen: voicemail is
shown from two places and counted on a third, and the screen reached from
settings is torn down and built again as the person moves about. A copy held by
each screen is a copy that can disagree with the badge beside it.

A widget needs both - the list is the session's, the filter over it the
screen's - and reads them together as a `VoicemailView`
(`bloc/voicemail_view.dart`), built by `VoicemailViewBuilder` from the two
states each time either changes and stored nowhere. Every answer the old state
used to carry - `visibleItems`, `isRefreshing`, `isLoadedWithError`,
`forwarderOf` - is worked out there. Nothing is mirrored, so no field has two
owners: the read of the mailbox and the read of the trash are two statuses in
two places, and one finishing cannot end the other.

The session cubit follows the count from the start, because a badge reads it,
and the mailbox only while a screen is showing it: `VoicemailCubit` calls
`attach()` when it is built and `detach()` when it closes. The query behind the
list joins the address book and runs again on every write to either, which is
not a cost to carry for somebody who never opens voicemail.

It never reads the mailbox on its own. The repository is registered for polling
and for refresh on connectivity recovery. Its `status` starts as
`VoicemailStatus.initial` - nobody has asked yet, which is not the same as
having been answered with nothing - and a screen decides from that state alone
whether to ask (`VoicemailCubit._readOnOpening`):

- **a mailbox still `initial`**, which is what the first screen of a session
  finds - and it says so if the read fails;
- **a mailbox whose last read left an `error`**, and then quietly: a poll that
  finds an empty mailbox writes nothing, so nothing else would clear the
  failure, but the person has been told once already;
- **on a pull to refresh**, always.

A screen does not read on every visit. The screen reached from settings is
built each time, and with the connection down each of those reads would fail
the same way, its sentence pushing aside whatever else the person was just
told.

A list arriving from the store says nothing about how the read of it went, so
it changes neither `status` nor `error`. The store emits for reasons that are
not a read - a write to the address book the query is joined with, the cached
copy the repository shows before it asks - and one of those must not end the
progress of a read still out or pass a failed one off as good.

A failed read stands in for the list (`VoicemailView.isLoadedWithError`) only
when the list that was read is empty - the whole mailbox, or the trash while it
is shown. A view that matches none of a mailbox's messages is an empty view.

The selection follows the list it was made over: the visible one. A picked
message that is deleted, or stops matching the view - marked heard from the
menu while New is showing, or let go of by New after being listened to there -
leaves the selection. A read of the trash that lands after the person
left the trash is dropped whole.

Whether the backend serves voicemail at all is asked of the repository every
time it could have changed - when a screen attaches, around a read, when the
list arrives - not once. The repository learns it from its own first read,
keeps it as a plain flag, and from then on answers every read with nothing
rather than an error; a flag read once at the start of the session would be
read before that.

The tab is a **router**, not the screen (`view/voicemail_router_page.dart`): a
message names the person who left it, and opening that person's card is a
screen of its own. A route lives in exactly one place in the tree, so every tab
that can reach a contact declares that route as its own child - otherwise
opening a card would carry the person into somebody else's tab.

## Capabilities the deployment declares

Nothing here is assumed. `FeatureAccess` reads the adapter's capabilities and
the screen offers only what is there (`lib/data/feature_access.dart`):

| Capability | What it adds |
|---|---|
| `voicemail` | the section itself |
| `voicemailSave` | the Keep action and the Saved filter |
| `voicemailTrash` | the Trash filter, Move to trash, Restore, Delete for good |
| `voicemailForward` | the Forward action |

A filter the mailbox cannot serve is absent rather than greyed out: nothing
promises a list that would come back empty for a reason the person cannot see.
Without the trash, a delete is final and the dialog says so.

On the wire the two read the other way round from their names: a plain `DELETE`
deletes for good, and `trash=true` is what moves a message to the trash. A client
that offers no trash controls therefore deletes by saying nothing, instead of
filling a mailbox it gives its user no way to empty (see `deleteUserVoicemail`).

## The list and its filters

The screen shows one filtered view (`VoicemailFilter`) of the session's mailbox,
or what the trash returned:

- **all** and **unheard** - local, over the stored mailbox;
- **saved** - local, the kept ones;
- **trash** - remote: the trash is asked for when the filter is chosen, not
  carried with the mailbox.

`refresh()` therefore means different things per filter, which is why it asks
the filter rather than the caller.

**unheard** also shows what was heard by listening to it from New
(`VoicemailState.heardByListening`). Playing a new message is what marks it
heard, so without this it left New the moment it started and the player, which
is stopped when its message is no longer listed, stopped with it: a new message
could not be listened to from New at all. The cubit notes the message when the
mark comes from playback (`markHeardByListening`) and not when it comes from
the menu (`toggleSeenStatus`): a message marked heard by hand is done with and
leaves at once. The rows stay - without the dot, and not counted as new -
through any number of messages listened to one after another.

They are let go of (`forgetHeardByListening`) when the filter changes, when
the person asks for the list again - a pull to refresh or a retry, not the
re-read an action falls back on when its message turned out to be gone - and
once nobody is looking at the list and nobody is in the middle of a message
(`_HeardByListeningRelease` in `widgets/voicemail_body.dart`). A message the
menu marks, heard or new, is let go of by itself: what is said by hand is the
last word on it.

The last of the three is for the section of the bottom menu, which is never
torn down: without it the rows would still be under New the next day. Not
looking is the app in the background or, for the section, another section
shown. Which place the list is in is asked of the router - the bottom menu's
`TabsRouter` above it, if there is one, and whether the section this route is
in is its current one - so a host has nothing to pass and nothing to forget.

A message that was started and has not played to the end holds the rows
(`VoicemailPlaybackController.isMidMessage`): playing from another section,
paused for a look at the keypad, or cut short by the screen locking - the app
stops the sound in the background. The person comes back to it where they left
it. The rows go when it has played out, and a message left paused keeps them
for as long as it stays paused. The player itself knows nothing of the rows:
it is stopped, as before, when its message is not in the list on screen.

## One message, and several at once

| Action | Where | Note |
|---|---|---|
| Play | `VoicemailPlaybackController` + `widgets/audio_view.dart` | one player for the whole list; the file is cached under `mediaCacheBasePath` |
| Mark heard / new | `toggleSeenStatus` | the patch is awaited and reverted if the backend refuses |
| Keep / stop keeping | `toggleSavedStatus` | `voicemailSave` only |
| Call back | `startCall` | dials the number that left the message |
| Open contact | `Voicemail.senderContact`, `callerOf` + `widgets/voicemail_body.dart` | offered when the message carries the address book's card for its sender (`isFromContact`) - not when the shown name differs from the number, which hid it for a contact without a name. The card comes with its numbers, and the sender is shown under the card's `displayTitle`, so a contact without a name reads as it does in Contacts: by its extension or main number, not necessarily the number the message came from. The card is looked up again on the tap, because the one on the message is as old as the list, and a caller who has left the address book since is said to be gone |
| Move to trash, restore, delete for good | `removeVoicemail`, `restoreVoicemail`, `removeVoicemailPermanently` | |
| Forward | see below | `voicemailForward` only |

Several messages are selected in the list and acted on from the header
(`widgets/voicemail_delete_action.dart`): in the trash that means restoring them
or deleting them for good, everywhere else moving them to the trash. The three
bulk paths share one loop and one policy - a message the server refuses does not
stop the rest, the first refusal is what the caller is told about, and a
condition that will hold for every message stops the loop rather than being
asked a hundred times.

What a bulk delete asks first follows where the messages go
(`_onDeleteSelected`): in the trash, whether to delete them for good, with their
count; in the mailbox of a backend without a trash, whether to delete them
permanently, because there they are. In the mailbox of a backend that has a
trash it asks nothing - the messages can be had back, as one message deleted
from its menu can - and the mailbox then says "Moved to trash" with Undo, which
puts back the messages that were deleted, not whatever is picked by then
(`VoicemailCubit._putBack`).

The questions that carry a count have a form for every plural category of their
language. In Ukrainian `one` is every number ending in 1 except 11, so that form
names the number too: without it 21 messages were asked about as "the message".
An exact `=1` form does not get round that - the generator folds it into `one`.
`test/l10n/voicemail_plural_test.dart` pins the forms.

While messages are being picked, each row tells a screen reader whether it is
selected (`Semantics(selected:)` in `widgets/voicemail_tile.dart`, on the
tile's explicit `selecting`); the tinted background alone said it only to the
eye. Outside picking the rows say nothing about selection, so an ordinary list
is not read as "not selected" throughout. A message on its way to somebody
cannot be picked, so its row neither says "not selected" nor offers the press.

That state is read when focus comes to the row - "selected. <name>" - and not at
the moment of the press: TalkBack then says nothing, or the row's name again
with no word of selection (Redmi A5, Android 15, TalkBack 17.1, 2026-10-07). So
the number picked is announced whenever it changes (`_announcePicked` in
`widgets/voicemail_body.dart`): "1 message selected", "2 messages selected",
"Nothing selected". It listens to the selection, not to the press, because what
is picked also changes without one - a message deleted elsewhere drops out, a
bulk action or another filter clears it. It is said only where the platform
takes announcements (`MediaQuery.supportsAnnounceOf`); Android has deprecated
them, and where it reports no support nothing is said at the moment of the
press. A live region on the header's count was tried first and was not read out.

## How long a message is

Each message is listed with its length, and the player shows it before anybody
presses play: `0:00` and `0:10` on the idle slider (`_InactiveAudioView` in
`widgets/audio_view.dart`, given `Voicemail.length`). That is the moment a
person decides what to listen to; until the recording was loaded the player
used to draw `0:00` on both sides. Once it is loaded the player has measured
the recording itself, and that length stands in place of the listed one
(`AudioPlayerInterface`: `player.duration ?? listedLength`).

The length is optional on the backend - the PBX adapter passes on what the
mailbox reports - so the list item's `duration` is nullable. A message listed
without one is stored with zero, and `Voicemail.length` is the one place that
reads zero as "not known". The player then draws no time at all, neither
`0:00` nor a dash, until the recording is loaded.

A screen reader is told the length in words. `0:10` read aloud is a time of
day, so the drawn times are hidden from it (`AudioSlider`) and two things speak
instead, both through `spokenDuration` (`utils/spoken_duration.dart`):

- the message's row says the length - "10 seconds" - whatever the player is
  doing (`Semantics` around the player in `AudioView`);
- the slider, which exists only once playback has started, says where it is:
  "5 seconds of 10 seconds" (`semanticFormatterCallback`) in place of a
  percentage.

The idle slider stays hidden from assistive technology as a control: it
neither moves nor takes input.

## The text of a message

A backend that transcribes its messages says so in the list
(`transcription_available`), and the text itself is in the details of one
message (`transcription`). The row then has it under the player
(`widgets/voicemail_transcription.dart`), and on a watch the message's page has.

- **Closed** it is one line, cut with an ellipsis, whether the message is new or
  heard. `Show more` is under every text, a short one too.
- **Opened** it is whole, with `Show less` and `Copy`; a watch has no `Copy`. A
  short text gets an empty line, so the press is always answered. What is open
  is the screen's (`VoicemailState.openedTranscriptions`), because the rows are
  built anew as the list scrolls.
- **Opening marks the message heard**, as playing it does and by the same rule:
  New goes on listing it. A text that is merely on screen marks nothing, and
  neither does opening one in the trash. A message marked new again closes.
- **No text, no trace**: a message without one looks as it did before, with an
  older backend too.

The lines the recogniser breaks are joined, on screen and in the copy
(`Voicemail.transcriptionText`): they mark pauses, not sentences.

A text is asked for when its row comes on screen (`loadTranscription`), not with
the list, which stays one request. It is stored with the message, so it is asked
for once; a listing carries no text and leaves the stored one alone
(`VoicemailDao.insertOrUpdateVoicemail`). The trash is not stored, so there the
text is put on the message the screen holds. While it is on its way its place is
kept. One that cannot be read gives the place up without a word. A stored
message gets its text after all with the next read of the mailbox that goes
through, a poll too (`VoicemailRepositoryImpl._readFailedTranscriptions`); in the
trash it takes a refresh or another filter.

What the caller said is never logged: the details of a message are read with
`ResponseOptions.privateBody`.

## A message that is not where the list has it

The list is drawn from what was true when it was read, and a mailbox moves on:
deleted from another device or from the IVR, emptied out of the trash, acted on
twice. Every action over one message can meet that, and each one answers it for
itself:

| What the backend said | What happens here |
|---|---|
| it did what was asked | the state is put where the action left it, and a move to the trash carries the way back |
| the message is not there any more | the list is read again, the row goes with it, and the person is told why |
| anything else | nothing here is touched |

Nothing of this is decided on screen. The row that was tapped is usually gone by
the time there is anything to say - the list has been re-read and the message is
no longer in it - so the mailbox says it through the app's notifications channel
(`models/notifications.dart`), which is also where the way back after a move to
the trash is offered. That one is a confirmation, not a refusal, so it leaves on
its own after three seconds like a deleted recent or favorite (`persist` false;
a bar with an action would otherwise wait to be answered, see
`docs/guides/accessibility.md`). The list only asks.

The line between the last two is the point. A refusal that names the message
tells us something about the state and the list can be put right. A server that
broke tells us nothing - the write did not happen, and what is on the server now
is exactly as unknown as it was before the call - so re-reading would be
inventing an answer the backend did not give.

Which refusal is which is not read here at all: the api names it. A
`message_not_found` from the voicemail endpoints arrives as
`VoicemailMessageGoneException`, declared as a rule on those endpoints and keyed
on the code rather than the status - these calls are optional, so a bare 404 is
how a deployment says it has no such route, and a mailbox that was never
configured has a name of its own too.

A backend that broke needs no exclusion there: the api names that case itself.
Any 5xx no rule claimed arrives as `ServerFailureException`, which is a name for
"nothing follows from this" rather than a status for a feature to read.

## Saying that something did not happen

Every refusal other than `gone` used to be logged, recorded and never
mentioned: the message stayed on screen exactly as it was, so a tap that came
to nothing looked like a tap that was never made. They now go to the app's
notifications bloc through `onSubmitNotification`, which the shell turns into a
snackbar (`app/router/app_shell.dart`).

| What did not happen | What is said |
|---|---|
| a delete, one message or a selection | the message(s) could not be deleted |
| a restore out of the trash | the message(s) could not be restored |
| marking read/unread, keeping/unkeeping | the message could not be updated |
| emptying the trash | the trash could not be emptied |
| a read that left a list on screen | the list could not be refreshed |

An answer is about the write and nothing else. Some of these actions are
followed by a read - the trash keeps no stored copy, so it is asked for again -
and that read is not part of the answer: a restore that happened followed by a
list that would not load is a restore that happened, and the read says the rest
in its own words. Reporting it the other way told the person the opposite of
what the backend did, and offered to put back a message that was already back.

Several messages restored together are all put back first and the mailbox is
read once after the last: a read after every restore cost the whole mailbox
again per message selected. The read still follows a batch that was cut short,
as long as something was put back, and it is one of its own - a read polling
started in the middle of the batch listed the mailbox before the last message
came back, so it is waited out rather than joined.

### What a read costs

A read is one list request, for the mailbox and for the trash alike. Who left a
message is on the list item (`UserVoicemailSummary.sender`, `receiver`), and the
request for a single message, which a read used to make for every one of them -
about two seconds each on a real PBX, one after another - is not made at all.

A message listed without a sender is kept all the same: stored with an empty
one and shown under the app's name for an unknown caller
(`Voicemail.hasSender`). It can be played, kept, trashed and forwarded; calling
back and opening a contact are not offered.

Two kinds of backend list such messages. One that lists senders may leave a
single message without its own, where it could not read that message's headers,
rather than fail the list. And one too old to list senders at all leaves every
message without: voicemail still runs against it, with every caller unknown.
That was chosen over asking such a backend about each message, which is what
made the mailbox slow, and over withdrawing voicemail there.

Two deliberate silences. A message the backend no longer has has a sentence of
its own, said the same way - the list is already right, and saying it twice in
two wordings is worse than saying it once. And a read that failed with nothing
to show is answered by the retry view standing in place of the list.

The sentences say what did not happen, not what went wrong: the reason is a
status code and a word from another system, and putting it in the sentence
would trade a clear statement for an unreadable one. It is still worth being
able to ask, so each of them carries what the backend answered behind a
`Details` action onto the existing error screen (`app/notifications/view/error_details_screen.dart`) with the status, the
backend's own code and the request id - what a support ticket needs and what
nobody can recover once the snackbar has gone. Which failure it was is the catch clause rather than a
test inside it: a `RequestFailure` carries its answer, and a request that never
arrived carries none and offers no action. Each action says what did
not happen in its own words, and the sentences are `models/notifications.dart`.

## The forwarder's name on a tile

A forwarded message arrives with the id of whoever passed it along and nothing
else about them. `VoicemailSessionCubit` resolves those ids against the address
book, matched on the id the backend issued rather than on a number, keeps each
answer, and the tile shows the name on a line of its own under the date. It is not a
replacement for the sender: both names matter and they answer different
questions - who left the recording, and how it got here. A colleague with no
name is shown the way the address book shows them, by extension or else by
number. A colleague the address book does not know falls back to their id,
which is a poor name but a true one.

## Passing a message to a colleague

Forwarding has no picker of its own. The person is sent to the address book -
the app's own, with its presence, its sources and its favourites - through the
destination-picking mechanism: [`../architecture/destination_picking.md`](../architecture/destination_picking.md).

```
menu -> Forward
  voicemail_body.dart          picking.ask(ForwardVoicemailPurpose(..., origin)) + navigate to contacts
  forward_voicemail_purpose    who may be chosen: a contact from the backend, with the
                               server's own id, and not the person forwarding
  a row is tapped              submit -> VoicemailForwarding.send(message, recipient),
                               then pickDestination navigates to the purpose's origin
  voicemail_session_cubit      forward(): marks the message as sending,
                               POST /user/voicemails/{id}/forward, then clears the mark
                               or leaves a VoicemailForwardFailed on the message
  voicemail_tile.dart          sending: a progress indicator in place of the menu;
                               failed: a badge on the avatar, "Not forwarded - <who>",
                               and Forward again in the menu
  voicemail_forwarding.dart    how it went, as a report to the shell's presenter:
                               "Forwarded to <who>", or the refusal with Try again
```

The choice brings the person back to the voicemail screen the forward was asked
from. `origin` is that screen's route, handed to the body by the screen itself
because voicemail is offered from two places: the bottom-menu section
(`MainScreenPageRoute` with `VoicemailRouterPageRoute`) and the settings list
(`SettingsRouterPageRoute` with the settings list and `VoicemailScreenPageRoute`
under it, so closing the page lands on the list as before).

Where a forward stands is the session's (`VoicemailSessionState.forwards`, by
message id), for the same reason the mailbox is: reached from settings, the
screen is torn down on the way to the address book and built again on the way
back. Two states are kept, and a forward that went through is neither:

- **sending** - from the call until the backend answers. The menu is withheld
  and the message cannot be picked for the bulk actions: `toggleSelection`
  refuses it, and one already picked leaves the selection as its forward
  starts.
- **failed** - the outcome and who it was for, kept only where trying again
  could end differently. A recording that is too big stays too big and a
  colleague who is full stays full: those are said once and leave nothing, since
  a mark that nothing could take off would only be a blemish. The mark stays on
  the message until another forward of that message goes through, or the
  message leaves the mailbox: it goes with the message, so one moved to the
  trash carries none there and one restored comes back without it.

Trying again closes a request for a colleague that is still standing for that
message (`VoicemailForwarding._closeChoiceFor`): the lists must not go on
offering to forward a message that is already on its way.

One forward at a time for a message. A refusal can be answered from two places
- the snackbar and the message's menu - and each try carries an idempotency key
of its own, so `forward()` sends nothing while one for that message is out.

A refusal is told twice, on purpose, by two things with different lifetimes:

- **the snackbar** says it at once - "Couldn't forward to <who>" - with Try
  again where trying again could end differently. It is the moment's way out,
  and it passes: a snackbar is replaced by the next one.
- **the mark on the message** is what is still there when the person looks at
  the list later: a badge on the avatar and "Not forwarded - <who>" in the error
  colour. The row grows no buttons for it. Trying again later is the menu's
  **Forward again**, which goes to the same colleague without choosing again;
  it is there exactly when the mark is, which is the same rule as the
  snackbar's retry. **Forward** is always there for choosing somebody else.

The sentences are resolved when the person asks for the forward, because there
may be no context left by the time the answer arrives.

What each refusal means is `extensions/request_failure.dart` ->
`VoicemailForwardOutcome`: a recording too large and a colleague who is full are
answers, not faults, and are not worth another try; a backend that does not
forward at all, or a request that never got there, is.

## The badge on the tab

`VoicemailSessionCubit` carries the count of unheard messages for the tab icon
(`widgets/voicemail_flavor_overlay.dart`) and for the settings row
(`lib/features/settings/widgets/unread_voicemail_count_builder.dart`). Both
select the count alone, so a message changing does not rebuild them. The cubit
is eager: a badge that starts counting only once somebody opens the screen it
sits on is of no use there.

## Tests

| File | What it pins |
|---|---|
| `test/features/voicemail/bloc/voicemail_cubit_test.dart` | selection, keeping, the trash, forwarder names, the caller lookup, which refusal re-reads the list, and the read of the trash kept apart from the mailbox's - over a real session cubit |
| `test/features/voicemail/cubits/voicemail_session_cubit_test.dart` | the count, the mailbox followed only while a screen shows it, forwarder names, a backend with no voicemail noticed late, a read asked for and how it can end, a forward marked while out, kept when refused, sent one at a time, dropped with its message |
| `test/features/voicemail/bloc/voicemail_forwarder_names_test.dart` | the forwarder line over a real address book: a name, no name, an extension, nobody |
| `test/features/voicemail/voicemail_filter_test.dart` | which filters a deployment offers, what each one shows, and what New keeps for having been heard by listening: one message and the next, not one marked from the menu or listened to under another filter, gone with the filter, a refresh or when let go of |
| `test/features/voicemail/view/voicemail_screen_playback_stop_test.dart` | when the player is stopped - its message deleted or no longer listed - and not when playing a new message under New marks it heard; when New is told to let go: in the background or behind another section, unless a message is left part-way; and that the player goes with the rows |
| `test/features/voicemail/voicemail_tile_test.dart` | what one row offers, including the actions a capability removes |
| `test/features/voicemail/view/voicemail_selection_test.dart` | the header over the trash: restore, delete for good, and the count in the dialog |
| `test/features/voicemail/view/voicemail_forward_test.dart` | the screen leaving a request that names itself as the way back, the row of a message being forwarded, and a forward that did not go through: marked, forwarded again from the menu, unmarked in the trash |
| `test/features/voicemail/view/voicemail_open_contact_test.dart` | opening the caller, and a caller who is no longer there |
| `test/features/voicemail/utils/voicemail_forwarding_test.dart` | how a forward went, said by name: through, or refused with a retry to the same colleague; nothing said when nothing was sent |
| `test/features/voicemail/forward_voicemail_purpose_test.dart` | who may be chosen, and how much narrower this is than a transfer |
| `test/features/voicemail/bloc/voicemail_transcription_test.dart` | opening a text: heard, but not in the trash and not twice; closed again by marking new; a text that cannot be read |
| `test/repository/voicemail_transcription_test.dart` | which messages have a text, read once each and kept through a refresh |
| `test/repository/voicemail_bulk_remove_test.dart` | the shared bulk loop and its policy |
| `test/repository/voicemail_bulk_restore_test.dart` | a bulk restore: every message put back first, the mailbox read once afterwards |
| `test/repository/voicemail_list_sender_test.dart` | a read is the list alone: the sender comes off the item, a message listed without one is kept |
| `test/repository/voicemail_sender_contact_test.dart` | the sender's card on a message, in the mailbox and in the trash: a named contact, a contact without a name and how it is titled, a stranger |
