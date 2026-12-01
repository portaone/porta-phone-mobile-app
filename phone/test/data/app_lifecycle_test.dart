import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/app_lifecycle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  // The lifecycle state is the binding's, shared by every test that runs after this one;
  // paused/detached also stop frames, so a later widget test would never build.
  tearDown(() => WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed));

  group('PlatformAppLifecycle', () {
    testWidgets('a cold start in paused is paused from construction, not in front', (tester) async {
      // What the engine hands over when the platform took the app to the
      // background before the first frame: no change follows for an observer.
      tester.platformDispatcher.initialLifecycleStateTestValue = AppLifecycleState.paused.toString();
      addTearDown(tester.platformDispatcher.resetInitialLifecycleState);
      tester.binding.readTestInitialLifecycleStateFromNativeWindow();

      final lifecycle = await PlatformAppLifecycle.init();
      addTearDown(lifecycle.dispose);

      expect(lifecycle.state.value, AppLifecycleState.paused);
      expect(lifecycle.foreground.value, isFalse);
      expect(await AppLifecycleSnapshot.read(), AppLifecycleState.paused);
    });

    test('a state the binding already holds is taken at construction', () async {
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        WidgetsBinding.instance.handleAppLifecycleStateChanged(state);
      }

      final lifecycle = await PlatformAppLifecycle.init();
      addTearDown(lifecycle.dispose);

      expect(lifecycle.state.value, AppLifecycleState.paused);
      expect(lifecycle.foreground.value, isFalse);
    });

    test('in front only while resumed', () async {
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final lifecycle = await PlatformAppLifecycle.init();
      addTearDown(lifecycle.dispose);
      expect(lifecycle.state.value, AppLifecycleState.resumed);
      expect(lifecycle.foreground.value, isTrue);

      final foreground = <bool>[];
      lifecycle.foreground.addListener(() => foreground.add(lifecycle.foreground.value));

      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        WidgetsBinding.instance.handleAppLifecycleStateChanged(state);
        expect(lifecycle.state.value, state);
        expect(lifecycle.foreground.value, isFalse, reason: '$state is not in front');
      }
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(lifecycle.foreground.value, isTrue);

      expect(foreground, [false, true], reason: 'one change each way, however many states lie between');
    });

    test('an unknown state is not in front, and leaves no snapshot behind', () async {
      SharedPreferences.setMockInitialValues({'app_lifecycle_state': AppLifecycleState.resumed.name});
      // An engine without a view has not reported a state; the binding then
      // reports none.
      final binding = TestWidgetsFlutterBinding.instance;
      binding.resetInternalState();
      expect(binding.lifecycleState, isNull);

      final lifecycle = await PlatformAppLifecycle.init();
      addTearDown(lifecycle.dispose);

      expect(lifecycle.state.value, isNull);
      expect(lifecycle.foreground.value, isFalse);
      expect(await AppLifecycleSnapshot.read(), isNull);
    });

    test('mirrors every state it observes for the background isolates', () async {
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final lifecycle = await PlatformAppLifecycle.init();
      addTearDown(lifecycle.dispose);

      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await pumpEventQueue();

      expect(await AppLifecycleSnapshot.read(), AppLifecycleState.paused);
    });

    test('stops observing once released, so a retired instance records nothing', () async {
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final lifecycle = await PlatformAppLifecycle.init();

      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await pumpEventQueue();
      await lifecycle.dispose();

      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpEventQueue();

      expect(await AppLifecycleSnapshot.read(), AppLifecycleState.inactive);
    });
  });

  group('PlatformAppLifecycle.forProcess', () {
    // A host hands a mounted root new dependencies and releases the old ones;
    // the source must outlive that, or the old run's listeners hang on a
    // released one.
    test('is one source per process that a release of dependencies cannot dispose', () async {
      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final first = await PlatformAppLifecycle.forProcess();
      final second = await PlatformAppLifecycle.forProcess();

      expect(first, isNot(isA<Disposable>()));
      expect(identical(first.state, second.state), isTrue);

      WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(first.state.value, AppLifecycleState.inactive);
      expect(second.foreground.value, isFalse);
    });
  });

  group('AppLifecycleSnapshot', () {
    test('reads nothing when no main isolate wrote a state', () async {
      expect(await AppLifecycleSnapshot.read(), isNull);
    });

    test('reads nothing for a value it does not know', () async {
      SharedPreferences.setMockInitialValues({'app_lifecycle_state': 'gone'});
      expect(await AppLifecycleSnapshot.read(), isNull);
    });
  });
}
