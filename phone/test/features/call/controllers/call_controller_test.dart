import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/features/call/call.dart';

class _MockCallBloc extends MockBloc<CallEvent, CallState> implements CallBloc {}

void main() {
  late _MockCallBloc callBloc;
  late CallController controller;

  setUpAll(() {
    registerFallbackValue(const CallControlEvent.started(video: false));
  });

  setUp(() {
    callBloc = _MockCallBloc();
    when(() => callBloc.add(any())).thenReturn(null);
    controller = CallController(callBloc: callBloc);
  });

  group('CallController.createCall', () {
    test('debounces a second tap within kDebounceDuration', () {
      controller.createCall(destination: '222');
      controller.createCall(destination: '222');

      verify(() => callBloc.add(any())).called(1);
    });

    test('allows a second tap after the debounce window has elapsed', () async {
      controller.createCall(destination: '222');
      // Wait past kDebounceDuration without exposing its value.
      await Future<void>.delayed(kDebounceDuration + const Duration(milliseconds: 10));
      controller.createCall(destination: '222');

      verify(() => callBloc.add(any())).called(2);
    });
  });
}
