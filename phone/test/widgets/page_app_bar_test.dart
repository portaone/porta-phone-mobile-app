import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

import '../helpers/stack_router.dart';

void main() {
  /// Pumps [bar] as the bar of a screen whose body runs under it, under a
  /// theme that sets the title row to [themeHeight]; returns the top padding
  /// the body is handed.
  /// With [strip], the session's strip is provided above the screen.
  Future<double> pumpScreen(
    WidgetTester tester,
    PreferredSizeWidget bar, {
    double? themeHeight,
    SessionAppBarStrip? strip,
  }) async {
    late double bodyTop;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(appBarTheme: AppBarTheme(toolbarHeight: themeHeight)),
        home: ChangeNotifierProvider<SessionAppBarStrip?>.value(
          value: strip,
          child: withRootStackRouter(
            Scaffold(
              extendBodyBehindAppBar: true,
              appBar: bar,
              body: Builder(
                builder: (context) {
                  bodyTop = MediaQuery.paddingOf(context).top;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    return bodyTop;
  }

  const rows = [SizedBox(height: 20)];

  /// What one row takes under the title: the row and the gap under it.
  const row = SessionAppBar.rowHeight + SessionAppBar.rowGap;

  testWidgets('the title row takes the height the theme sets, the body starts under the whole bar', (tester) async {
    final bodyTop = await pumpScreen(tester, const PageAppBar(title: Text('Screen'), rows: rows), themeHeight: 64);

    expect(tester.getSize(find.byType(AppBar)).height, 64 + row);
    expect(bodyTop, 64 + row);
  });

  testWidgets('without a theme height the bar is as tall as a plain AppBar', (tester) async {
    final plainTop = await pumpScreen(
      tester,
      AppBar(
        title: const Text('Screen'),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(row), child: SizedBox()),
      ),
    );
    final plainHeight = tester.getSize(find.byType(AppBar)).height;

    final bodyTop = await pumpScreen(tester, const PageAppBar(title: Text('Screen'), rows: rows));

    expect(tester.getSize(find.byType(AppBar)).height, plainHeight);
    expect(bodyTop, plainTop);
  });

  testWidgets('a height of its own wins over the theme', (tester) async {
    final bodyTop = await pumpScreen(tester, const PageAppBar(toolbarHeight: 48), themeHeight: 64);

    expect(tester.getSize(find.byType(AppBar)).height, 48);
    expect(bodyTop, 48);
  });

  testWidgets('the strip opens under the rows by its extent, and the body follows it', (tester) async {
    const stripKey = Key('strip');
    final strip = SessionAppBarStrip(child: const SizedBox(key: stripKey))..extent = 0.5;
    addTearDown(strip.dispose);

    var bodyTop = await pumpScreen(
      tester,
      const PageAppBar(title: Text('Screen'), rows: rows),
      strip: strip,
    );

    const half = SessionAppBar.stripHeight / 2;
    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight + row + half);
    expect(bodyTop, kToolbarHeight + row + half);
    expect(tester.getTopLeft(find.byKey(stripKey)).dy, kToolbarHeight + row - half);

    strip.extent = 1;
    bodyTop = await pumpScreen(
      tester,
      const PageAppBar(title: Text('Screen'), rows: rows),
      strip: strip,
    );

    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight + row + SessionAppBar.stripHeight);
    expect(bodyTop, kToolbarHeight + row + SessionAppBar.stripHeight);
    expect(tester.getTopLeft(find.byKey(stripKey)).dy, kToolbarHeight + row);
  });

  testWidgets('a closed strip takes no room and is not built', (tester) async {
    const stripKey = Key('strip');
    final strip = SessionAppBarStrip(child: const SizedBox(key: stripKey));
    addTearDown(strip.dispose);

    final bodyTop = await pumpScreen(
      tester,
      const PageAppBar(title: Text('Screen'), rows: rows),
      strip: strip,
    );

    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight + row);
    expect(bodyTop, kToolbarHeight + row);
    expect(find.byKey(stripKey), findsNothing);
  });

  testWidgets('the rows stack under the title, each a row tall with half the gap on either side', (tester) async {
    const first = Key('first');
    const second = Key('second');

    final bodyTop = await pumpScreen(
      tester,
      const PageAppBar(
        title: Text('Screen'),
        rows: [
          SizedBox(key: first, width: 100, height: SessionAppBar.rowHeight),
          SizedBox(key: second, width: 100, height: 20),
        ],
      ),
    );

    expect(tester.getRect(find.byKey(first)).top, kToolbarHeight + SessionAppBar.rowGap / 2);
    expect(tester.getRect(find.byKey(second)).top, kToolbarHeight + row + SessionAppBar.rowGap / 2);
    // A control keeps its own width, as it did in a column of its own.
    expect(tester.getSize(find.byKey(second)).width, 100);
    expect(bodyTop, kToolbarHeight + 2 * row);
  });
}
