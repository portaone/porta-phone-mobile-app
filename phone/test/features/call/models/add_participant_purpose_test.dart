import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/call/bloc/call_bloc.dart';
import 'package:webtrit_phone/features/call/controllers/call_controller.dart';
import 'package:webtrit_phone/features/call/models/models.dart';
import 'package:webtrit_phone/models/models.dart';

class _MockCallBloc extends Mock implements CallBloc {}

// Choosing somebody to call into a conversation: offered where a transfer is,
// since both need nothing but a number, and ended by the choice, since nothing
// about the call changes until the new call is placed.
void main() {
  late _MockCallBloc callBloc;
  late CallController controller;

  setUpAll(() {
    registerFallbackValue(const CallControlEvent.ended(''));
  });

  setUp(() {
    callBloc = _MockCallBloc();
    when(() => callBloc.add(any())).thenReturn(null);
    controller = CallController(callBloc: callBloc);
  });

  AddParticipantPurpose purpose() => AddParticipantPurpose(
    announcement: 'Choose who to add to the call',
    pickLabel: (number) => 'Add $number to the call',
    controller: controller,
    anchorCallId: 'b',
  );

  test('is offered by the sections a number can be picked or dialled from, and nowhere else', () {
    for (final flavor in MainFlavor.values) {
      final expected = [
        MainFlavor.favorites,
        MainFlavor.recents,
        MainFlavor.contacts,
        MainFlavor.keypad,
      ].contains(flavor);
      expect(purpose().offeredBy(flavor), expected, reason: flavor.name);
    }
  });

  test('takes anything with a number, and opens a chooser for a contact with several numbers', () {
    final cases = <(DestinationCandidate, bool, bool)>[
      // candidate, accepts, acceptsFallback
      (const DestinationCandidate(), false, false),
      (const DestinationCandidate(number: '200'), true, false),
      (const DestinationCandidate(number: '200', numbers: ['200', '201']), false, true),
      (const DestinationCandidate(number: '200', numbers: ['200']), true, false),
    ];
    for (final (candidate, accepts, acceptsFallback) in cases) {
      expect(purpose().accepts(candidate), accepts, reason: '$candidate');
      expect(purpose().acceptsFallback(candidate), acceptsFallback, reason: '$candidate');
    }
  });

  test('names the number the control would call in, or a contact with several numbers', () {
    expect(purpose().pickLabel(const DestinationCandidate(number: '200')), 'Add 200 to the call');

    final candidate = DestinationCandidate(number: '200', numbers: const ['200', '201'], contact: _clara());
    expect(purpose().pickLabel(candidate), 'Add ${_clara().displayTitle} to the call');
  });

  test('a choice places the call into the conversation it was asked for, with the name of a contact', () {
    purpose().submit(const DestinationCandidate(number: '200'));

    verify(() => callBloc.add(const CallControlEvent.participantCallPlaced(anchorCallId: 'b', number: '200')))
        .called(1);

    final contact = _clara();
    purpose().submit(DestinationCandidate(number: '200', contact: contact));

    verify(
      () => callBloc.add(
        CallControlEvent.participantCallPlaced(anchorCallId: 'b', number: '200', displayName: contact.displayTitle),
      ),
    ).called(1);
    expect(contact.displayTitle, contains('Clara'));
  });

  // The consultation before a transfer shares every rule above (LinkedCallPickPurpose); only the
  // call it places is its own.
  test('a choice for a transfer places the second call for the call it was asked for', () {
    AttendedTransferPurpose(
      announcement: 'Choose who to consult before transferring',
      pickLabel: (number) => 'Consult $number before transferring the call',
      controller: controller,
      anchorCallId: 'b',
    ).submit(const DestinationCandidate(number: '300'));

    verify(() => callBloc.add(const CallControlEvent.attendedTransferCallPlaced(anchorCallId: 'b', number: '300')))
        .called(1);
  });
}

Contact _clara() => Contact(
  id: 1,
  sourceType: ContactSourceType.external,
  sourceId: 'contact-1',
  kind: ContactKind.visible,
  firstName: 'Clara',
  lastName: 'Diaz',
);
