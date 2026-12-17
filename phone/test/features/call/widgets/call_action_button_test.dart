import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/widgets/call_action_button.dart';

import '../../../helpers/helpers.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );
  }

  group('CallActionMenuButton', () {
    testWidgets('the built-in "Show menu" tooltip does not leak into the node or the long press', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        wrap(
          CallActionMenuButton<int>(
            label: 'Change audio device',
            identifier: 'callActionsAudioDevice',
            items: const [PopupMenuItem(value: 1, child: Text('Speaker'))],
            child: const Icon(Icons.volume_up),
          ),
        ),
      );

      // The trigger carries its own name only: the popup button's default
      // tooltip is spoken on top of the label (appended to it on iOS).
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier('callActionsAudioDevice'),
        label: 'Change audio device',
        isButton: true,
      );

      // ... and the visual long press shows that name too, not "Show menu".
      final gesture = await tester.startGesture(tester.getCenter(find.byIcon(Icons.volume_up)));
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pump();
      expect(find.text('Change audio device'), findsOneWidget);

      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('a trigger with an empty menu advertises no action', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        wrap(
          const CallActionMenuButton<int>(
            label: 'Transfer',
            identifier: 'callActionsTransferMenu',
            items: [],
            child: Icon(Icons.phone_forwarded),
          ),
        ),
      );

      final node = tester.getSemantics(find.bySemanticsIdentifier('callActionsTransferMenu'));
      expect(node, isSemantics(label: 'Transfer', hasTapAction: false));

      handle.dispose();
    });
  });
}
