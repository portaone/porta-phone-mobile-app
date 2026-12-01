import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/widgets/app_lifecycle_aware.dart';

import '../mocks/fake_app_lifecycle.dart';

/// A screen that writes down every change it is told of, and what the mixin
/// says about the app when it is told.
class _Probe extends StatefulWidget {
  const _Probe(this.heard);

  final List<String> heard;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with AppLifecycleAware {
  @override
  void onAppLifecycleChanged(AppLifecycleState? state) {
    widget.heard.add('${state?.name} now=${appLifecycleState?.name} front=$isAppInForeground');
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  late FakeAppLifecycle lifecycle;
  late List<String> heard;

  setUp(() {
    lifecycle = FakeAppLifecycle(initial: AppLifecycleState.paused);
    heard = [];
  });

  Future<void> mount(WidgetTester tester) =>
      tester.pumpWidget(Provider<AppLifecycle>.value(value: lifecycle, child: _Probe(heard)));

  _ProbeState probe(WidgetTester tester) => tester.state<_ProbeState>(find.byType(_Probe));

  testWidgets('a screen built while the app is away knows it at once, before any change', (tester) async {
    await mount(tester);

    expect(probe(tester).appLifecycleState, AppLifecycleState.paused);
    expect(probe(tester).isAppInForeground, isFalse);
    expect(heard, isEmpty, reason: 'the state it starts in is not a change');
  });

  testWidgets('every change of the app lifecycle reaches the screen, with the new state', (tester) async {
    await mount(tester);

    lifecycle.current = AppLifecycleState.resumed;
    lifecycle.current = AppLifecycleState.inactive;
    lifecycle.current = AppLifecycleState.hidden;
    lifecycle.current = AppLifecycleState.paused;
    lifecycle.current = AppLifecycleState.detached;
    lifecycle.current = null;

    expect(heard, [
      'resumed now=resumed front=true',
      'inactive now=inactive front=false',
      'hidden now=hidden front=false',
      'paused now=paused front=false',
      'detached now=detached front=false',
      'null now=null front=false',
    ]);
  });

  testWidgets('a screen that is gone hears nothing more', (tester) async {
    await mount(tester);
    await tester.pumpWidget(Provider<AppLifecycle>.value(value: lifecycle, child: const SizedBox()));

    lifecycle.current = AppLifecycleState.resumed;

    expect(heard, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
