import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

int _themedPageBuilds = 0;

/// A page that reads the theme, as nearly every Material widget on a page does.
class _ThemedPage extends StatelessWidget {
  const _ThemedPage();

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    _themedPageBuilds++;
    return const SizedBox.expand();
  }
}

void main() {
  const gradient = GradientBackgroundStyle(gradient: LinearGradient(colors: [Color(0xFF0D47A1), Color(0xFF42A5F5)]));
  const nextPageKey = Key('nextPage');
  final navigatorKey = GlobalKey<NavigatorState>();

  // A scaffold whose body is a navigator of transparent pages, as the call screen hosts its
  // rooms: the background lies under the navigator, the pages over it.
  Widget wrap({required BackgroundStyle? background, TargetPlatform platform = TargetPlatform.android}) {
    return ThemeProvider(
      settings: const ThemeSettings(),
      lightDynamic: null,
      darkDynamic: null,
      child: MaterialApp(
        theme: ThemeData(platform: platform),
        home: ThemedScaffold(
          background: background,
          body: Navigator(
            key: navigatorKey,
            onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
          ),
        ),
      ),
    );
  }

  Future<void> pushHalfWay(WidgetTester tester) async {
    navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const SizedBox.expand(key: nextPageKey)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  // The fills a page transition paints inside the scaffold's navigator.
  Iterable<Color> transitionFills(WidgetTester tester) {
    return tester
        .widgetList<ColoredBox>(find.descendant(of: find.byKey(navigatorKey), matching: find.byType(ColoredBox)))
        .map((box) => box.color);
  }

  group('a page transition inside the scaffold', () {
    testWidgets('over a gradient paints no fill over it', (tester) async {
      await tester.pumpWidget(wrap(background: gradient));
      await pushHalfWay(tester);

      expect(find.byKey(nextPageKey), findsOneWidget);
      expect(transitionFills(tester), isNotEmpty);
      expect(transitionFills(tester).where((color) => color.a > 0), isEmpty);
    });

    testWidgets('over a solid background fills with that color', (tester) async {
      const color = Color(0xFF123456);
      await tester.pumpWidget(wrap(background: const SolidBackgroundStyle(color: color)));
      await pushHalfWay(tester);

      final painted = transitionFills(tester).where((fill) => fill.a > 0);
      expect(painted, isNotEmpty);
      expect(painted, everyElement(color));
    });

    testWidgets('without a background keeps the theme fill', (tester) async {
      await tester.pumpWidget(wrap(background: null));
      await pushHalfWay(tester);

      final surface = Theme.of(tester.element(find.byKey(nextPageKey))).colorScheme.surface;
      expect(transitionFills(tester), contains(surface));
    });

    testWidgets('keeps the platform motion on iOS', (tester) async {
      await tester.pumpWidget(wrap(background: gradient, platform: TargetPlatform.iOS));

      final theme = Theme.of(tester.element(find.byKey(navigatorKey)));
      final platformDefault = const PageTransitionsTheme().builders[TargetPlatform.iOS];
      expect(theme.pageTransitionsTheme.builders[TargetPlatform.iOS], same(platformDefault));
    });
  });

  testWidgets('a rebuild of the scaffold does not rebuild the pages that read the theme', (tester) async {
    late StateSetter rebuildScaffold;
    final pages = Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const _ThemedPage()));
    await tester.pumpWidget(
      ThemeProvider(
        settings: const ThemeSettings(),
        lightDynamic: null,
        darkDynamic: null,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuildScaffold = setState;
              return ThemedScaffold(background: gradient, body: pages);
            },
          ),
        ),
      ),
    );

    _themedPageBuilds = 0;
    for (var i = 0; i < 3; i++) {
      rebuildScaffold(() {});
      await tester.pump();
    }

    expect(_themedPageBuilds, 0);
  });
}
