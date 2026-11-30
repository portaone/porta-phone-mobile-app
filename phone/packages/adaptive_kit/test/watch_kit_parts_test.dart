import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'helpers/screen_presets.dart';

void main() {
  Widget wrap(Widget body) => MaterialApp(home: Scaffold(body: body));

  group('WatchPillButton', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset it is one button by its name, its label set smaller to fit half a row', (tester) async {
        final handle = tester.ensureSemantics();
        preset.apply(tester);
        var taps = 0;
        expect(
          await pumpCollectingOverflows(
            tester,
            wrap(
              Center(
                child: SizedBox(
                  width: 90,
                  child: WatchPillButton(
                    icon: Icons.cloud_outlined,
                    label: 'A long book name',
                    semanticsLabel: 'Source: A long book name',
                    identifier: 'pill',
                    onPressed: () => taps++,
                  ),
                ),
              ),
            ),
          ),
          isEmpty,
        );

        expect(
          tester.getSemantics(find.bySemanticsIdentifier('pill')).getSemanticsData().label,
          'Source: A long book name',
        );
        expect(find.byType(FittedBox), findsOneWidget);
        final small = tester.view.physicalSize.shortestSide / tester.view.devicePixelRatio < 200;
        expect(find.byIcon(Icons.cloud_outlined), small ? findsNothing : findsOneWidget);
        await tester.tap(find.byType(WatchPillButton));
        expect(taps, 1);
        handle.dispose();
      });
    }
  });

  group('WatchListNote', () {
    testWidgets('is a centred line read out when it appears', (tester) async {
      final handle = tester.ensureSemantics();
      watchPresets.first.apply(tester);
      await tester.pumpWidget(wrap(const WatchListNote('No calls')));

      expect(tester.widget<Text>(find.text('No calls')).textAlign, TextAlign.center);
      expect(tester.getSemantics(find.text('No calls')).flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
    });
  });

  group('WatchSpinner', () {
    testWidgets('is the one spinner size, named by the label it is given', (tester) async {
      final handle = tester.ensureSemantics();
      watchPresets.first.apply(tester);
      await tester.pumpWidget(wrap(const Center(child: WatchSpinner(label: 'Loading'))));

      expect(tester.getSize(find.byType(WatchSpinner)), const Size.square(WatchSpinner.size));
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      handle.dispose();
    });
  });

  group('WatchRoundButton', () {
    testWidgets('is one button named by its label, the caption for the eye', (tester) async {
      final handle = tester.ensureSemantics();
      var pressed = 0;
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          Center(
            child: WatchRoundButton(
              icon: const Icon(Icons.mic),
              caption: 'Mute',
              label: 'Mute microphone',
              identifier: 'mute',
              onPressed: () => pressed++,
            ),
          ),
        ),
      );

      expect(find.bySemanticsIdentifier('mute'), findsOneWidget);
      expect(find.bySemanticsLabel('Mute microphone'), findsOneWidget);
      expect(find.bySemanticsLabel('Mute'), findsNothing);
      await tester.tap(find.bySemanticsIdentifier('mute'));
      expect(pressed, 1);
      handle.dispose();
    });

    testWidgets('over the call it is light, solid when on, and the screen\'s style wins', (tester) async {
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          Row(
            children: [
              WatchRoundButton(
                key: const Key('off'),
                icon: const Icon(Icons.mic),
                tone: WatchRoundTone.onDark,
                onPressed: () {},
              ),
              WatchRoundButton(
                key: const Key('on'),
                icon: const Icon(Icons.mic_off),
                tone: WatchRoundTone.onDark,
                emphasis: WatchRoundEmphasis.filled,
                onPressed: () {},
              ),
              WatchRoundButton(
                key: const Key('red'),
                icon: const Icon(Icons.call_end),
                tone: WatchRoundTone.onDark,
                style: IconButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () {},
              ),
            ],
          ),
        ),
      );

      Color? background(String key) => tester
          .widget<IconButton>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(IconButton)))
          .style
          ?.backgroundColor
          ?.resolve(const {});
      final light = Theme.of(tester.element(find.byKey(const Key('off')))).colorScheme.surface;
      expect(background('off'), light.withValues(alpha: 0.28));
      expect(background('on'), light);
      expect(background('red'), Colors.red);
    });

    testWidgets('a long caption is cut to its column', (tester) async {
      watchPresets.first.apply(tester);
      expect(
        await pumpCollectingOverflows(
          tester,
          wrap(
            Center(
              child: WatchRoundButton(
                icon: const Icon(Icons.mic),
                caption: 'A caption far too long for any button',
                onPressed: () {},
              ),
            ),
          ),
        ),
        isEmpty,
      );
      expect(
        tester.getSize(find.byType(WatchRoundButton)).width,
        WatchRoundButton.defaultSize(tester.element(find.byType(WatchRoundButton))) + 8,
      );
    });
  });

  group('WatchEdgeLayout', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset the body ends above the edge button, the backdrop fills the face', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(
          tester,
          wrap(
            WatchEdgeLayout(
              backdrop: const ColoredBox(key: Key('backdrop'), color: Colors.black),
              body: const SizedBox.expand(key: Key('body')),
              edge: (context, overlay) =>
                  ElevatedButton(key: const Key('edge'), style: overlay, onPressed: () {}, child: const Text('Call')),
            ),
          ),
        );

        expect(tester.getSize(find.byKey(const Key('backdrop'))), preset.size);
        final body = tester.getRect(find.byKey(const Key('body')));
        final edge = tester.getRect(find.byKey(const Key('edge')));
        expect(body.bottom, lessThanOrEqualTo(edge.top + 0.01));
        expect(edge.bottom, closeTo(preset.size.height, 6));
      });
    }
  });

  group('WatchKeyGrid', () {
    const dialKeys = [
      WatchKey('1'),
      WatchKey('2'),
      WatchKey('3'),
      WatchKey('4'),
      WatchKey('5'),
      WatchKey('6'),
      WatchKey('7'),
      WatchKey('8'),
      WatchKey('9'),
      WatchKey('*'),
      WatchKey('0', alternate: '+'),
      WatchKey('#'),
    ];

    testWidgets('twelve keys; a held 0 enters +, or 0 with alternates off', (tester) async {
      final handle = tester.ensureSemantics();
      final typed = <String>[];
      watchPresets.first.apply(tester);
      Widget grid({bool alternates = true}) => wrap(
        WatchKeyGrid(keys: dialKeys, onPressed: typed.add, alternates: alternates, identifier: (text) => 'key-$text'),
      );

      await pumpCollectingOverflows(tester, grid());
      for (final key in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#']) {
        expect(find.bySemanticsIdentifier('key-$key'), findsOneWidget);
      }
      await tester.tap(find.text('5'));
      await tester.longPress(find.text('0'));
      expect(typed, ['5', '+']);

      typed.clear();
      await pumpCollectingOverflows(tester, grid(alternates: false));
      await tester.longPress(find.text('0'));
      expect(typed, ['0'], reason: 'without alternates a held key enters itself, as a tone');
      handle.dispose();
    });

    testWidgets('without a callback the keys are disabled', (tester) async {
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(tester, wrap(const WatchKeyGrid(keys: dialKeys, onPressed: null)));
      expect(tester.getSemantics(find.text('5')), matchesSemantics(label: '5', isButton: true, hasEnabledState: true));
    });
  });

  group('WatchScrollList as a page', () {
    testWidgets('a title, a gap between rows, and its own background', (tester) async {
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          const WatchScrollList(
            opaque: true,
            title: 'Audio',
            spacing: 6,
            children: [
              SizedBox(key: Key('a'), height: 30),
              SizedBox(key: Key('b'), height: 30),
            ],
          ),
        ),
      );

      expect(find.widgetWithText(WatchTitle, 'Audio'), findsOneWidget);
      final a = tester.getRect(find.byKey(const Key('a')));
      final b = tester.getRect(find.byKey(const Key('b')));
      expect(b.top - a.bottom, 6);
      expect(find.ancestor(of: find.byType(ListView), matching: find.byType(Material)), findsWidgets);
    });
  });

  group('WatchScrollList.builder', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset the title, the header, then rows built only as they come into view', (tester) async {
        preset.apply(tester);
        final built = <int>{};
        final controller = ScrollController();
        addTearDown(controller.dispose);

        expect(
          await pumpCollectingOverflows(
            tester,
            wrap(
              WatchScrollList.builder(
                title: 'Recents',
                header: const [SizedBox(key: Key('chip'), height: 40)],
                spacing: 4,
                controller: controller,
                itemCount: 500,
                itemBuilder: (context, index) {
                  built.add(index);
                  return SizedBox(key: Key('row $index'), height: 48);
                },
              ),
            ),
          ),
          isEmpty,
        );

        final title = tester.getRect(find.widgetWithText(WatchTitle, 'Recents'));
        final chip = tester.getRect(find.byKey(const Key('chip')));
        final first = tester.getRect(find.byKey(const Key('row 0')));
        final second = tester.getRect(find.byKey(const Key('row 1')));
        expect(title.bottom, lessThanOrEqualTo(chip.top));
        expect(chip.bottom, lessThanOrEqualTo(first.top));
        expect(second.top - first.bottom, 4);
        expect(built.length, lessThan(30), reason: 'every row was built up front');

        // The end of a lazy list is an estimate until it has been reached.
        for (var i = 0; i < 5; i++) {
          controller.jumpTo(controller.position.maxScrollExtent);
          await tester.pump();
        }
        expect(find.byKey(const Key('row 499')), findsOneWidget);
      });

      testWidgets('on $preset with an edge the button sits on the bottom and the last row scrolls clear of it', (
        tester,
      ) async {
        preset.apply(tester);
        var pressed = 0;
        final controller = ScrollController();
        addTearDown(controller.dispose);

        expect(
          await pumpCollectingOverflows(
            tester,
            wrap(
              WatchScrollList.builder(
                title: 'Jane Smith',
                controller: controller,
                itemCount: 40,
                itemBuilder: (context, index) => SizedBox(key: Key('row $index'), height: 24),
                edge: (context, overlay) => TextButton(
                  key: const Key('edge'),
                  style: overlay,
                  onPressed: () => pressed++,
                  child: const Text('Call'),
                ),
              ),
            ),
          ),
          isEmpty,
        );

        final face = tester.getRect(find.byType(WatchScrollList));
        final edge = tester.getRect(find.byKey(const Key('edge')));
        expect(edge.bottom, lessThanOrEqualTo(face.bottom));
        expect(edge.top, greaterThan(face.center.dy));
        await tester.tap(find.byKey(const Key('edge')));
        expect(pressed, 1);

        for (var i = 0; i < 5; i++) {
          controller.jumpTo(controller.position.maxScrollExtent);
          await tester.pump();
        }
        final last = tester.getRect(find.byKey(const Key('row 39')));
        expect(last.bottom, lessThanOrEqualTo(edge.top));
      });

      testWidgets(
        'on $preset an edge that scrolls away is there at the start and the end of a long list, away in between',
        (tester) async {
          preset.apply(tester);
          var pressed = 0;
          final controller = ScrollController();
          addTearDown(controller.dispose);
          // The button's own focus, the one a keyboard or a crown moves.
          FocusNode focus() =>
              Focus.of(tester.element(find.descendant(of: find.byKey(const Key('edge')), matching: find.byType(Text))));
          double opacity() => tester
              .widget<AnimatedOpacity>(
                find.ancestor(of: find.byKey(const Key('edge')), matching: find.byType(AnimatedOpacity)),
              )
              .opacity;

          expect(
            await pumpCollectingOverflows(
              tester,
              wrap(
                WatchScrollList.builder(
                  title: 'Jane Smith',
                  controller: controller,
                  itemCount: 40,
                  itemBuilder: (context, index) => SizedBox(key: Key('row $index'), height: 24),
                  edgeScrollsAway: true,
                  edge: (context, overlay) => TextButton(
                    key: const Key('edge'),
                    style: overlay,
                    onPressed: () => pressed++,
                    child: const Text('Call'),
                  ),
                ),
              ),
            ),
            isEmpty,
          );
          await tester.pump();

          // Opening a long list, it is there: no scrolling to the end to reach it.
          expect(opacity(), 1);
          await tester.tap(find.byKey(const Key('edge')));
          expect(pressed, 1);

          // Scrolled into the middle, it is away, and a tap goes to the row.
          controller.jumpTo(controller.position.maxScrollExtent / 2);
          await tester.pumpAndSettle();
          expect(opacity(), 0);
          expect(focus().canRequestFocus, isFalse);
          await tester.tap(find.byKey(const Key('edge')), warnIfMissed: false);
          expect(pressed, 1);

          for (var i = 0; i < 5; i++) {
            controller.jumpTo(controller.position.maxScrollExtent);
            await tester.pump();
          }
          await tester.pumpAndSettle();
          expect(opacity(), 1);
          expect(focus().canRequestFocus, isTrue);
          final face = tester.getRect(find.byType(WatchScrollList));
          final edge = tester.getRect(find.byKey(const Key('edge')));
          expect(edge.bottom, lessThanOrEqualTo(face.bottom));
          expect(edge.top, greaterThan(face.center.dy));
          final last = tester.getRect(find.byKey(const Key('row 39')));
          expect(last.bottom, lessThanOrEqualTo(edge.top));
          await tester.tap(find.byKey(const Key('edge')));
          expect(pressed, 2);

          final reserved = WatchEdgeButton.reservedHeight(tester.element(find.byType(WatchScrollList)));

          // More than half its room from the end, it goes: the tap at once,
          // while it still fades, goes to the row it is drawn over.
          controller.jumpTo(controller.position.maxScrollExtent - reserved * 3 / 4);
          await tester.pump();
          await tester.tap(find.byKey(const Key('edge')), warnIfMissed: false);
          expect(pressed, 2);
          await tester.pumpAndSettle();
          expect(opacity(), 0);

          // Within half its room it comes back, and takes the taps on it at
          // once, none going through to the row under it.
          controller.jumpTo(controller.position.maxScrollExtent - reserved / 4);
          await tester.pump();
          await tester.tap(find.byKey(const Key('edge')));
          expect(pressed, 3);
          await tester.pumpAndSettle();
          expect(opacity(), 1);
        },
      );

      testWidgets('on $preset an edge that scrolls away is read out at the ends of a long list, not over the rows', (
        tester,
      ) async {
        preset.apply(tester);
        final handle = tester.ensureSemantics();
        var pressed = 0;
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpCollectingOverflows(
          tester,
          wrap(
            WatchScrollList.builder(
              controller: controller,
              itemCount: 40,
              itemBuilder: (context, index) => SizedBox(key: Key('row $index'), height: 24),
              edgeScrollsAway: true,
              edge: (context, overlay) => WatchAction(
                label: 'New',
                semanticsLabel: 'New chat',
                identifier: 'new',
                onPressed: () => pressed++,
              ).buildButton(overlay),
            ),
          ),
        );
        await tester.pump();

        // The nodes a screen reader has now, not the widgets built.
        final read = find.semantics.byPredicate((node) => node.identifier == 'new');

        // On opening the list it is there to be read out.
        expect(read, findsOne);

        // Out of sight in the middle it is not a node over the rows a finger
        // explores.
        controller.jumpTo(controller.position.maxScrollExtent / 2);
        await tester.pumpAndSettle();
        expect(read, findsNothing);

        // Where a screen reader scrolls the list to, its end, it is there.
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final node = tester.getSemantics(find.bySemanticsIdentifier('new'));
        expect(node.getSemanticsData().label, 'New chat');
        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pump();
        expect(pressed, 1);
        handle.dispose();
      });

      testWidgets('on $preset under the chip and the search the first row is in view on opening', (tester) async {
        preset.apply(tester);
        await tester.pumpWidget(
          wrap(
            WatchScrollList.builder(
              title: 'Contacts',
              header: [
                WatchPillButton(
                  label: 'Cloud PBX',
                  semanticsLabel: 'Source',
                  icon: Icons.cloud_outlined,
                  onPressed: () {},
                ),
                WatchSearchRow(
                  initialQuery: '',
                  onChanged: (_) {},
                  searchLabel: 'Search contacts',
                  clearLabel: 'Clear',
                ),
                const WatchSeparator(),
              ],
              itemCount: 10,
              itemBuilder: (context, index) => WatchListTile(key: Key('row $index'), title: 'Row $index'),
            ),
          ),
        );

        // At least the top of it shows above the bottom fade, so the face
        // says there is a list below: on the smallest round face a strip of
        // it, on the larger ones all of it.
        final face = tester.getRect(find.byType(WatchScrollList));
        final row = tester.getRect(find.byKey(const Key('row 0')));
        final fadeStart = face.bottom - 26; // the list's fade band
        expect(fadeStart - row.top, greaterThan(row.height * 0.1));
      });

      testWidgets('on $preset an edge that scrolls away is there at rest under a short list', (tester) async {
        preset.apply(tester);
        var pressed = 0;
        expect(
          await pumpCollectingOverflows(
            tester,
            wrap(
              WatchScrollList.builder(
                title: 'Jane',
                itemCount: 1,
                itemBuilder: (context, index) => const SizedBox(height: 24),
                edgeScrollsAway: true,
                edge: (context, overlay) => TextButton(
                  key: const Key('edge'),
                  style: overlay,
                  onPressed: () => pressed++,
                  child: const Text('Call'),
                ),
              ),
            ),
          ),
          isEmpty,
        );

        // In the list's first frame already, not one frame after it.
        expect(
          tester
              .widget<AnimatedOpacity>(
                find.ancestor(of: find.byKey(const Key('edge')), matching: find.byType(AnimatedOpacity)),
              )
              .opacity,
          1,
        );
        await tester.tap(find.byKey(const Key('edge')));
        expect(pressed, 1);
      });
    }
  });

  group('WatchSeparator', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset it is a short bar in the middle, not read out', (tester) async {
        final handle = tester.ensureSemantics();
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, wrap(const Column(children: [WatchSeparator()]))), isEmpty);

        final bar = tester.getRect(find.descendant(of: find.byType(WatchSeparator), matching: find.byType(Container)));
        final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
        expect(bar.width, WatchSeparator.width);
        expect(bar.height, WatchSeparator.thickness);
        expect(bar.center.dx, moreOrLessEquals(width / 2, epsilon: 0.5));
        expect(tester.getSemantics(find.byType(WatchSeparator)).label, isEmpty);
        handle.dispose();
      });
    }
  });

  group('WatchListTile', () {
    testWidgets('is one button named by its title and subtitle, not by what sits beside them', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          WatchListTile(
            title: 'Jane Smith',
            subtitle: 'Missed, 12:02',
            leading: const CircleAvatar(child: Text('JS')),
            subtitleIcon: const Icon(Icons.call_missed, key: Key('direction'), semanticLabel: 'missed'),
            trailing: const Icon(Icons.chevron_right, semanticLabel: 'more'),
            identifier: 'row',
            onTap: () => taps++,
          ),
        ),
      );

      final row = find.bySemanticsIdentifier('row');
      expect(tester.getSemantics(row).getSemanticsData().label, 'Jane Smith, Missed, 12:02');
      expect(find.bySemanticsLabel(RegExp('JS|missed|more')), findsNothing);
      // The mark sits before the subtitle, on its line.
      final mark = tester.getRect(find.byKey(const Key('direction')));
      final subtitle = tester.getRect(find.text('Missed, 12:02'));
      expect(mark.right, lessThanOrEqualTo(subtitle.left));
      expect((mark.center.dy - subtitle.center.dy).abs(), lessThan(2));
      await tester.tap(find.text('Jane Smith'));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('offers its long press to assistive technology under the hint it is given', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      var holds = 0;
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          WatchListTile(
            title: 'Jane Smith',
            identifier: 'row',
            onTap: () => taps++,
            onLongPress: () => holds++,
            longPressHint: 'Remove',
          ),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsIdentifier('row')),
        isSemantics(hasTapAction: true, hasLongPressAction: true, onLongPressHint: 'Remove'),
      );
      await tester.longPress(find.text('Jane Smith'));
      expect((taps, holds), (0, 1));
      handle.dispose();
    });

    testWidgets('a disabled row offers no long press either', (tester) async {
      final handle = tester.ensureSemantics();
      var holds = 0;
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          WatchListTile(title: 'Jane Smith', identifier: 'row', onLongPress: () => holds++, longPressHint: 'Remove'),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsIdentifier('row')),
        isSemantics(hasTapAction: false, hasLongPressAction: false),
      );
      await tester.longPress(find.text('Jane Smith'));
      expect(holds, 0);
      handle.dispose();
    });

    for (final preset in watchPresets) {
      testWidgets('on $preset a fitted title stays on one line, smaller, and is read whole', (tester) async {
        final handle = tester.ensureSemantics();
        preset.apply(tester);
        // The test font draws every glyph as a square, far wider than the
        // app's: eight of them need a little shrinking here, as a full
        // number does in the app.
        const number = '+3804412';
        expect(
          await pumpCollectingOverflows(
            tester,
            wrap(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: WatchListTile(
                  title: number,
                  subtitle: 'mobile',
                  fitTitle: true,
                  identifier: 'row',
                  onTap: () {},
                ),
              ),
            ),
          ),
          isEmpty,
        );

        final text = tester.getRect(find.text(number));
        final row = tester.getRect(find.byType(WatchListTile));
        expect(text.right, lessThanOrEqualTo(row.right));
        expect(text.height, lessThan(30), reason: 'one line');
        expect(find.byType(FittedBox), findsOneWidget);
        expect(tester.getSemantics(find.bySemanticsIdentifier('row')).getSemanticsData().label, '$number, mobile');
        handle.dispose();
      });

      testWidgets('on $preset a fitted title too long to read when shrunk wraps to two lines instead', (tester) async {
        preset.apply(tester);
        const address = 'a.very.long.address.of.somebody@department.example.com';
        expect(
          await pumpCollectingOverflows(tester, wrap(WatchListTile(title: address, fitTitle: true, onTap: () {}))),
          isEmpty,
        );

        expect(find.byType(FittedBox), findsNothing);
        final text = tester.widget<Text>(find.text(address));
        expect(text.maxLines, 2);
        expect(text.overflow, TextOverflow.ellipsis);
      });
    }

    testWidgets('a name of its own replaces the title and subtitle for assistive technology', (tester) async {
      final handle = tester.ensureSemantics();
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          WatchListTile(
            title: 'Jane Smith',
            subtitle: '12:02',
            semanticsLabel: 'Jane Smith, Missed, 12:02',
            identifier: 'row',
            onTap: () {},
          ),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsIdentifier('row')).getSemanticsData().label,
        'Jane Smith, Missed, 12:02',
      );
      handle.dispose();
    });
  });
}
