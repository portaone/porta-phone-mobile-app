import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';

class _MockCallBloc extends MockBloc<CallEvent, CallState> implements CallBloc {}

class _MockPlaybackController extends Mock implements AttachmentPlaybackController {
  /// What the scope said of the sound, in order.
  final taken = <bool>[];

  @override
  set soundTaken(bool value) => taken.add(value);
}

CallState _inCall() => CallState(
  activeCalls: [
    ActiveCall(
      direction: CallDirection.outgoing,
      line: 0,
      callId: 'c1',
      handle: const CallkeepHandle.number('1123'),
      createdTime: DateTime(2026, 12, 17),
      video: false,
      processingStatus: CallProcessingStatus.connected,
    ),
  ],
);

void main() {
  testWidgets('a call that starts takes the sound from the player of the screen, and one that ends gives it back', (
    tester,
  ) async {
    final callBloc = _MockCallBloc();
    final controller = _MockPlaybackController();
    final calls = StreamController<CallState>();
    addTearDown(calls.close);
    whenListen(callBloc, calls.stream, initialState: const CallState());
    var created = 0;

    await tester.pumpWidget(
      BlocProvider<CallBloc>.value(
        value: callBloc,
        child: AttachmentPlaybackScope(
          create: (_) {
            created++;
            return controller;
          },
          child: const SizedBox(),
        ),
      ),
    );

    // A state that brings no call changes nothing.
    calls.add(const CallState());
    await tester.pump();
    expect(controller.taken, isNot(contains(true)));

    calls.add(_inCall());
    await tester.pump();
    expect(controller.taken.last, isTrue);
    expect(created, 1);

    // The call going on is not a new one.
    final said = controller.taken.length;
    calls.add(_inCall());
    await tester.pump();
    expect(controller.taken, hasLength(said));

    calls.add(const CallState());
    await tester.pump();
    expect(controller.taken.last, isFalse);

    await tester.pumpWidget(const SizedBox());
    verify(() => controller.dispose()).called(1);
    expect(created, 1);
  });

  testWidgets('a screen opened during a call has a player that starts nothing', (tester) async {
    final callBloc = _MockCallBloc();
    final controller = _MockPlaybackController();
    whenListen(callBloc, const Stream<CallState>.empty(), initialState: _inCall());

    await tester.pumpWidget(
      BlocProvider<CallBloc>.value(
        value: callBloc,
        child: AttachmentPlaybackScope(
          create: (_) => controller,
          // The player is made when it is first asked for.
          child: Builder(
            builder: (context) {
              context.read<AttachmentPlaybackController>();
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    expect(controller.taken, [true]);
  });
}
