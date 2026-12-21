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

class _MockPlaybackController extends Mock implements AttachmentPlaybackController {}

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
  testWidgets('a call that starts stops the player of the screen, which goes with the screen', (tester) async {
    final callBloc = _MockCallBloc();
    final controller = _MockPlaybackController();
    when(() => controller.stop()).thenAnswer((_) async {});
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
    verifyNever(() => controller.stop());

    // A state that brings no call changes nothing.
    calls.add(const CallState());
    await tester.pump();
    verifyNever(() => controller.stop());

    calls.add(_inCall());
    await tester.pump();
    verify(() => controller.stop()).called(1);
    expect(created, 1);

    // The call going on is not a new one.
    calls.add(_inCall());
    await tester.pump();
    verifyNever(() => controller.stop());

    await tester.pumpWidget(const SizedBox());
    verify(() => controller.dispose()).called(1);
    expect(created, 1);
  });
}
