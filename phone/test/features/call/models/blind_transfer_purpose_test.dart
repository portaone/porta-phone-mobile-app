import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/call/bloc/call_bloc.dart';
import 'package:webtrit_phone/features/call/controllers/call_controller.dart';
import 'package:webtrit_phone/features/call/models/models.dart';
import 'package:webtrit_phone/models/models.dart';

class _MockCallBloc extends Mock implements CallBloc {}

// Handing a call to somebody else, expressed as one of several things a person
// can be chosen for rather than as the only one. What it accepts and where it
// is offered has to stay exactly what it was: this used to be spelled out in
// each of the lists, and the point of moving it here is that nothing about it
// changed on the way.
void main() {
  late _MockCallBloc callBloc;
  late CallController controller;
  late BlindTransferPurpose purpose;

  setUpAll(() {
    registerFallbackValue(const CallControlEvent.blindTransferSubmitted(number: ''));
  });

  setUp(() {
    callBloc = _MockCallBloc();
    when(() => callBloc.add(any())).thenReturn(null);
    controller = CallController(callBloc: callBloc);
    purpose = BlindTransferPurpose(
      announcement: 'Performing blind transfer',
      pickLabel: (destination) => 'Transfer current call to $destination',
      controller: controller,
    );
  });

  test('is offered by the sections a number can be picked or dialled from, and nowhere else', () {
    // A conversation, an embedded page, a list of voice messages and the call center have
    // nobody to hand a call to. Every section is checked, so a new one must be classified.
    const offered = [MainFlavor.favorites, MainFlavor.recents, MainFlavor.contacts, MainFlavor.keypad];
    for (final flavor in MainFlavor.values) {
      expect(purpose.offeredBy(flavor), offered.contains(flavor), reason: flavor.name);
    }
  });

  test('accepts anything with a number, and nothing without one', () {
    // A transfer dials; a contact with no number on file is somebody it cannot reach.
    expect(purpose.accepts(const DestinationCandidate(number: '1001')), isTrue);
    expect(purpose.accepts(const DestinationCandidate()), isFalse);
  });

  test('picking submits the number to the call', () {
    purpose.submit(const DestinationCandidate(number: '1001'));

    verify(() => callBloc.add(const CallControlEvent.blindTransferSubmitted(number: '1001'))).called(1);
  });

  test('it is not over because a number was handed to it', () {
    // The switch may refuse the REFER, and the call is then still looking for
    // a target. Whoever owns that state takes the request back; the mechanism
    // closing it on the tap would leave the lists normal and the person with
    // no way to choose again.
    expect(purpose.closedByChoice, isFalse);
  });
}
