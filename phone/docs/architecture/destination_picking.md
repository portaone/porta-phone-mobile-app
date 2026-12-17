# Sending somebody to the lists to choose a person

How a feature asks the user to pick somebody out of the contacts, recents,
favourites and keypad, and what those lists do while the choice is being made.
Last reviewed: 2026-10-20.

## The three pieces

Some features cannot finish without a person: a call being handed on needs
somewhere to go. Rather than build a picker of its own, the feature sends the
user to the lists the app already has and every row becomes the choice.

The lists know nothing about the features that ask. They know one thing: a
`DestinationPickPurpose` is in force above them, or none is.

| Piece | Where | What it is |
|---|---|---|
| `DestinationPickPurpose` | `lib/models/destination_picking/destination_pick_purpose.dart` | Why somebody is being chosen, and what happens once they are |
| `DestinationCandidate` | `lib/models/destination_picking/destination_candidate.dart` | What one row can hand over |
| `DestinationPicking` | `lib/widgets/destination_picking.dart` | The scope above the sections; what a list asks |
| `DestinationPickingCubit` | `lib/blocs/destination_picking/destination_picking_cubit.dart` | Where a feature leaves its request, and what it has to say afterwards |
| `DestinationPickReport` | `lib/models/destination_picking/destination_pick_report.dart` | What came of a choice, in the feature's own words |
| `DestinationPickOrigin` | `lib/models/destination_picking/destination_pick_origin.dart` | Optional: the screen that asked, for a purpose that wants the person back on it |

```dart
abstract interface class DestinationPickPurpose {
  String get announcement;                       // what the banner says
  DestinationPickPrecedence get precedence;      // who wins if two features ask
  bool get closedByChoice;                       // does a choice end it, or the feature
  bool get cancellable;                          // whether the banner offers a way out
  bool offeredBy(MainFlavor flavor);             // which sections can answer
  bool accepts(DestinationCandidate candidate);  // which rows are answers
  IconData get pickIcon;                         // the mark it carries
  String pickLabel(DestinationCandidate c);      // what the control is called
  void submit(DestinationCandidate candidate);   // what to do with one
}
```

`submit` is never called for a candidate `accepts` refused, and that is enforced
rather than promised: `submitDestination` in `lib/widgets/destination_picking.dart`
asks first and answers whether it went through. Screens do not perform the check
themselves, because a screen that forgets it is the failure this mechanism
exists to remove - and two of them did forget.

Two more things happen there, and for the same reason. A row built for a request
that no longer holds the floor is refused: a live request can take over between
the row being drawn and the tap landing on it, and that tap must not act for
whoever was pushed aside. And the request is closed by the choice only where the
purpose says a choice is what ends it - otherwise by whoever owns the mode. A
transfer does not end when a number is handed to it: the switch may refuse the
REFER, and the call is still looking for a target.

## The candidate's two halves

The lists are not alike. A contact row knows a person; a call-history row knows
a number that may belong to nobody; the keypad knows only what was typed. Each
row offers what it has and the purpose decides whether that is enough:

```dart
class DestinationCandidate {
  final String? number;
  final Contact? contact;
  final List<String>? numbers;
}
```

Handing a call on needs a number and ignores the rest. Something that addresses
an account on the backend rather than dialling it - forwarding a voice message
to a colleague, say - reads the contact and ignores the number.

While somebody is being chosen, a contacts row also gives every distinct
number it has, in `numbers`. Most purposes ignore them and take the number the
row would dial. A purpose that implements `DestinationPickFallbackPurpose` can
refuse a row with several numbers and still let it open
`DestinationNumberPicker`; the number chosen there is handed over through
`pickDestinationLater`, which reads the request and the router while the row is
still there, so the choice is not lost if the row is rebuilt away meanwhile. A
contact with several numbers then neither dials whichever one the row shows nor
goes inert. The chooser belongs to the request it was opened for and closes
when the request goes - the call ended, or another request took over - rather
than taking a number for nobody.

## Adding a purpose

One class, and one place where the feature asks. No list changes. The example
below is the real one, shortened -
`lib/features/voicemail/models/forward_voicemail_purpose.dart`.

```dart
class ForwardVoicemailPurpose extends Equatable implements DestinationPickPurpose {
  const ForwardVoicemailPurpose({required this.announcement, required this.messageId});

  @override
  final String announcement;
  final String messageId;

  /// Nobody is on the line waiting for this, so it stands aside for a call.
  @override
  DestinationPickPrecedence get precedence => DestinationPickPrecedence.ordinary;

  /// There is no other way out of it: the screen that started this is two
  /// sections away by now.
  @override
  bool get cancellable => true;

  @override
  bool offeredBy(MainFlavor flavor) => flavor == MainFlavor.contacts;

  @override
  bool accepts(DestinationCandidate candidate) => candidate.contact?.canReceiveForwardedVoicemail ?? false;

  @override
  IconData get pickIcon => Icons.forward_to_inbox;

  @override
  String pickLabel(DestinationCandidate candidate) => 'Forward to ${candidate.contact!.displayTitle}';

  @override
  void submit(DestinationCandidate candidate) => _forward(messageId, candidate.contact!.sourceId!);

  @override
  List<Object?> get props => [announcement, messageId];
}
```

What to get right:

- **Value equality.** The scope is rebuilt with the shell. A purpose compared by
  identity alone would notify every row on the screen on every frame.
- **`announcement` arrives localized.** It is built where a context is at hand,
  so nothing below needs strings of its own.
- **`offeredBy` decides every section**, with no default arm. A section added to
  `MainFlavor` later then fails to compile rather than quietly answering false.
- **`pickLabel` and `pickIcon` are how the control presents itself.** Left to the
  screen it can only say and draw one purpose's gesture, and it would be the
  wrong one for every other: handing a call on is not passing a message along.
- **`precedence` is the feature's own statement**, not the shell's knowledge of
  which features exist: a transfer says somebody is on the line, and that is
  why it cannot be pushed aside.
- **`closedByChoice` says who decides when it is over.** True where the feature
  owns the request outright - it asked, the choice answers it, done. False where
  the request mirrors a mode kept elsewhere, and the answer may still be
  refused; then whoever owns that mode takes the request back.

Then ask, wherever the feature decides it wants somebody, and send the person to
the lists yourself:

```dart
final asked = context.read<DestinationPickingCubit>().ask(
  SomePurpose(announcement: context.l10n.some_key, ...),
);
if (!asked) return;      // somebody is already choosing for something that outranks this

context.router.navigate(<wherever the person should choose>);
```

Nothing is added to the shell. It reads the one state and never learns which
features put anything in it:

```dart
final pickPurpose = context.select<DestinationPickingCubit, DestinationPickPurpose?>(
  (cubit) => cubit.state.purpose,
);
```

Only one purpose can be in force: somebody cannot be choosing for two things at
once. `ask` answers `false` rather than queueing, and `precedence` decides which
of the two it is - equal ranks leave the first one standing.

## Saying what came of it

By the time a forward has an answer the person is wherever the lists left them,
so the feature cannot say it on the screen that asked. It announces instead, in
its own words:

```dart
picking.announce(DestinationPickReport(
  message: l10n.voicemail_Snackbar_forwardTooLarge,
  isFailure: true,
  retryLabel: l10n.voicemail_Label_retry,   // only where trying again could end differently
  onRetry: () => _send(message, recipient),
));
```

`DestinationPickReportPresenter`, mounted once above the sections, puts it on screen. What
a backend refusal means is the feature's business; which snackbar it becomes is
not the feature's problem.

## The row contract

One question, asked once per row:

```dart
final pick = context.pickOfferFor(DestinationCandidate(number: number, contact: contact));

onTap: pick != null ? pick.onPressed : onToggleExpanded,
expanded: expanded && pick == null,
onDialPressed: pick == null && number != null ? () => call(number) : null,
```

`pickOfferFor` answers both halves of the contract and the row reads them off
the one object:

- **its presence** means a choice is being made, so no row does what it
  normally does - expanding, dialling, offering to hand a call over - whether or
  not it can be chosen;
- **`onPressed`** is null on a row the purpose refuses, which stays in the list,
  inert. A person looking for somebody not eligible should see that they are
  there and not pickable, rather than wonder where they went.

Written out by hand this is four lines, and it was written out once per list -
five copies, each a place to ask one half and forget the other.

Contacts also pass `onFallbackPressed`. It is used only when the purpose
implements `DestinationPickFallbackPurpose` and takes the row as a fallback,
and it is handed that purpose, so the choice goes back to the request the offer
was made for; for every other purpose a refused row stays inert.

## Call sites

| Section | File |
|---|---|
| Contacts | `lib/features/contacts/widgets/contact_tile_adapter.dart` |
| Contact card | `lib/features/contact/view/contact_screen.dart` |
| Recents | `lib/features/recents/view/recents_screen.dart` |
| Favourites | `lib/features/favorites/widgets/favorites_list.dart` |
| Call history | `lib/features/cdrs/widgets/full_recent_cdrs_list.dart`, `missed_recent_cdrs_list.dart` |
| Keypad | `lib/features/keypad/view/keypad_view.dart` |
| The reorder button it hides | `lib/features/contacts/view/contacts_filter_screen.dart` |

The banner is drawn once, by `MainScreen`
(`lib/features/main/view/main_screen.dart`), above the navigation bar and under
the same blur - a section drawing its own would put it beneath the bar the
screen floats over, where nobody sees it. It appears only on a section the
purpose says can answer: told on a page of conversations it would announce a
choice that cannot be made there.

## The purposes

**Handing a call over** - `lib/features/call/models/blind_transfer_purpose.dart`.
Accepts anything with a number, is offered by favourites, recents, contacts and
the keypad, and submits through `CallController.submitTransfer`.

**Choosing whom to call for a call on the screen** -
`lib/features/call/models/linked_call_pick_purpose.dart`, `LinkedCallPickPurpose`,
the base of the next two. The same reach as the blind transfer - anything with a
number, from the same four sections - and it names the call the new one is
placed for (`anchorCallId`). A choice from a contact carries its name, so the
ringing call is shown under it. Both are asked for in `CallActiveScaffold`,
which steps the call screen aside (`CallControlEvent.linkedCallPickingStarted`)
only when the request took the floor, and ended by the choice or the banner's
cancel. A contact whose numbers come down to one is taken at once; one with
several opens the number chooser, and its row is announced by the contact's
name rather than by the number it shows.

- **Consulting before a hand-over** -
  `lib/features/call/models/attended_transfer_purpose.dart`, submitting through
  `CallController.placeAttendedTransferCall`, which places the second call as a
  linked call of the first (`LinkedCall`, `lib/features/call/models/linked_call.dart`;
  the words in [`call_glossary.md`](call_glossary.md)).
- **Calling somebody in** -
  `lib/features/call/models/add_participant_purpose.dart`, for a call or a leg
  of the room, submitting through `CallController.placeParticipantCall`, which
  places a linked call with the purpose `join` (see "Calling somebody in" in
  [`features/call_conference.md`](../features/call_conference.md)).

**Passing a voice message on** -
`lib/features/voicemail/models/forward_voicemail_purpose.dart`, and the feature
around it in [`features/voicemail.md`](../features/voicemail.md). Narrower: it
takes only a contact that came from the backend with an id of its own and is
not the person forwarding, because a forward addresses an account rather than
dialling a number. That also keeps it off the keypad, where nothing typed could
be one. It asks in `voicemail_body.dart` and sends the person to the address
book itself; the sending and what came of it are
`VoicemailSessionCubit.forward`, which lives as long as the session does and
keeps what a message shows while its forward is out or after it was refused;
`lib/features/voicemail/utils/voicemail_forwarding.dart` announces the report
of how it went.

### Where a choice leaves the person

`pickDestination` hands the choice over and then leaves the list. For most
purposes that is a step back (`router.maybePop()`): a transfer is brought back
to its call by the call itself, which un-minimises the moment the target is
submitted. A purpose with no such owner implements `DestinationPickOrigin` and
names the route of the screen that asked; the mechanism navigates there
instead, after taking the list it was on back to its root - the choice can be
made on a colleague's card pushed over the list, and a card left there would be
what the section shows on the next visit. The voicemail forward does this, so
the person lands back on the list where the message shows that it is being
forwarded. The interface is separate from `DestinationPickPurpose` because
having a screen to return to is the exception.

### Who owns the mode, and the bridge that follows from it

The forward owns its request outright - it asked, the choice answers it - so
`closedByChoice` is true and the mechanism closes it where the choice is taken.

A transfer does not. Whether one is looking for a target is one of six
`Transfer` states on `ActiveCall`, set in one place inside `CallBloc` and
cleared in ten - signalling failures, the call ending, the attended-transfer
branches. Asking the call to `ask` and `withdraw` by hand from each of those
would be a second copy of that state machine, one forgotten edge away from a
banner nothing can take off the screen. And a switch that refuses the REFER
leaves the call still looking for a target, so a choice is not the end of it
either: `closedByChoice` is false there, and the request goes when the call
says so.

So the call publishes what it always did, and
`lib/features/call/widgets/blind_transfer_picking.dart` reflects one slice of
it - "is a transfer looking for somebody" - into the request, in one direction.
It is a `BlocListener`, mounted among the call's own in
`lib/features/call/view/call_shell.dart`, which is where the call's
collaborators already live and where the `CallControllerScope` it needs is in
scope. The mechanism learns nothing about calls; the call learns nothing about
the mechanism.

A choice for a call on the screen - a consultation, or somebody to call in -
sits between the two. Its request is made on the call screen where the person
asks for it, and the choice or the banner's cancel ends it (`closedByChoice` and
`cancellable` are true): the call keeps no state saying a choice is pending.
What it does not own is the call going on meanwhile, so
`lib/features/call/widgets/linked_call_picking.dart`, mounted beside the blind
transfer's bridge, only takes the request back - once it has outlived what it
was asked for (`LinkedCallPickPurpose.outlivedIn`: the call it was for ended,
or the room a request for the room was made in), or when the person returns to
the call screen without choosing. It looks
at the calls only while the screen is away: the request is made a moment before
the screen steps aside, and a call update in that moment is not the person
giving up.

A bridge is not what a feature normally needs. It is for a mode that already
lives in somebody else's bloc and is driven from there. A feature that decides
for itself - passing a voice message on - calls `ask` where the person asks for
it, and mounts nothing.

## Known gaps

- **Nothing is said on a section that cannot answer.** The user is still
  choosing there and is not told so.

It predates this mechanism. Closing it is now one place rather than eight: the
banner, at `main_screen.dart`.

## Tests

| File | What it pins |
|---|---|
| `test/features/call/models/blind_transfer_purpose_test.dart` | The transfer policy, walking every `MainFlavor` |
| `test/features/call/models/add_participant_purpose_test.dart` | The consultation policy of an attended transfer and of adding a participant, the chooser for a contact with several numbers, and that a choice places the second call for the call it was asked for |
| `test/widgets/destination_number_picker_semantics_test.dart` | The number chooser: each number an action with its own id, and the sheet closing with its request |
| `test/features/contacts/widgets/contact_tile_adapter_picking_test.dart` | A contacts row: one number called at once, several asking which, the chosen one called |
| `test/features/call/widgets/linked_call_picking_test.dart` | A request for a call on the screen taken back when it has outlived its call or room, or the person returns, and kept through a call update while the screen is still up |
| `test/widgets/destination_picking_test.dart` | The scope, and that an unchanged purpose does not notify |
| `test/features/main/main_screen_test.dart` | The banner, driven by a fake purpose so the screen cannot hardcode wording |
| `test/features/contact/contact_screen_semantics_test.dart` | A card row in picking mode, through `contact_screen_harness.dart` |
| `test/features/contact/widgets/contact_phone_tile_adapter_test.dart` | The card's control: shown only for an accepted number, ungated by transfer, and no other route out while picking |
| `test/features/keypad/keypad_picking_test.dart` | The pad following the typed value, and not needing transfer switched on |
| `test/widgets/call_tile_picking_test.dart` | A list row: the purpose's mark, and no menu left behind it |
| `test/blocs/destination_picking_cubit_test.dart` | The request itself: who wins when two features ask, and that a report outlives the request |
| `test/features/call/widgets/blind_transfer_picking_test.dart` | The bridge, including a transfer that ends without taking somebody else's request with it |
| `test/widgets/destination_pick_report_presenter_test.dart` | What a feature has to say, the retry offered only where one can change the answer, and a report that was waiting before the presenter arrived |
| `test/features/voicemail/forward_voicemail_purpose_test.dart` | The second purpose, and how much narrower it is |
| `test/features/call/models/add_participant_purpose_test.dart` | The add-participant policy, the chooser for a contact with several numbers, and the conversation a choice places the call into |
| `test/features/voicemail/utils/voicemail_forwarding_test.dart` | How a forward went, said by name: through, or refused with a retry to the same colleague |
