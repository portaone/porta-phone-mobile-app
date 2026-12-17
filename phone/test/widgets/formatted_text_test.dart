import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/widgets/formatted_text.dart';

/// What a message looks like and where a tap on it goes.
///
/// The link preview finds its URL on its own, so these tests are about the tap: a preview can show
/// the right site while the underlined text opens something else.
void main() {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  const style = TextStyle(fontSize: 14, color: Color(0xFF000000));

  late List<String> launched;
  late bool launchThrows;

  setUp(() {
    launched = [];
    launchThrows = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'canLaunch':
          return true;
        case 'launch':
          if (launchThrows) throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
          launched.add((call.arguments as Map)['url'] as String);
          return true;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpMessage(WidgetTester tester, String text, {bool interactive = true, VoidCallback? onRowTap}) async {
    Widget child = FormattedText(
      text: text,
      style: style,
      quoteDecoration: const BoxDecoration(),
      interactive: interactive,
    );
    if (onRowTap != null) child = ListTile(title: child, onTap: onRowTap);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  }

  Future<void> tapOn(WidgetTester tester, String substring) async {
    await tester.tapOnText(find.textRange.ofSubstring(substring));
    await tester.pumpAndSettle();
  }

  RichText outer(WidgetTester tester) => tester.widget<RichText>(find.byType(RichText).first);

  String rendered(WidgetTester tester) => outer(tester).text.toPlainText();

  bool hasWidgetSpan(WidgetTester tester) {
    var found = false;
    outer(tester).text.visitChildren((span) {
      if (span is WidgetSpan) found = true;
      return !found;
    });
    return found;
  }

  /// The style of the leaf span showing exactly [text].
  TextStyle? styleOf(WidgetTester tester, String text) {
    TextStyle? result;
    for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
      richText.text.visitChildren((span) {
        if (span is TextSpan && span.text == text) {
          result = span.style;
          return false;
        }
        return true;
      });
    }
    return result;
  }

  List<GestureRecognizer> recognizers(WidgetTester tester) {
    final result = <GestureRecognizer>[];
    for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
      richText.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer != null) result.add(span.recognizer!);
        return true;
      });
    }
    return result;
  }

  group('a link opens itself', () {
    testWidgets('on its own', (tester) async {
      await pumpMessage(tester, 'see https://example.com/a_b now');
      await tapOn(tester, 'https://example.com/a_b');

      expect(launched, ['https://example.com/a_b']);
    });

    testWidgets('each of two links opens its own address', (tester) async {
      await pumpMessage(tester, 'first.com and second.org');
      await tapOn(tester, 'first.com');
      await tapOn(tester, 'second.org');

      expect(launched, ['https://first.com', 'https://second.org']);
    });

    testWidgets('an email address opens the mail app on that address', (tester) async {
      await pumpMessage(tester, 'write a+tag@gmail.com today');
      await tapOn(tester, 'a+tag@gmail.com');

      expect(launched, ['mailto:a+tag@gmail.com']);
    });

    testWidgets('plain text around a link opens nothing', (tester) async {
      await pumpMessage(tester, 'see https://example.com now');
      await tapOn(tester, 'see');

      expect(launched, isEmpty);
    });

    testWidgets('a failing launch is not raised at the tap', (tester) async {
      launchThrows = true;
      await pumpMessage(tester, 'see https://example.com now');
      await tapOn(tester, 'https://example.com');

      expect(tester.takeException(), isNull);
    });
  });

  group('a link inside formatting', () {
    const cases = {
      'bold': ('*https://example.com*', 'https://example.com'),
      'code': ('`https://example.com`', 'https://example.com'),
    };

    cases.forEach((description, sample) {
      final (text, url) = sample;

      testWidgets('$description: the tap opens the link', (tester) async {
        await pumpMessage(tester, text);
        await tapOn(tester, url);

        expect(launched, [url]);
      });
    });

    testWidgets('bold: the link is drawn bold and underlined', (tester) async {
      await pumpMessage(tester, '*https://example.com*');

      final linkStyle = styleOf(tester, 'https://example.com')!;
      expect(linkStyle.fontWeight, FontWeight.bold);
      expect(linkStyle.decoration, TextDecoration.underline);
    });
  });

  group('a link inside a quote', () {
    testWidgets('stays tappable', (tester) async {
      await pumpMessage(tester, '> quoted https://example.com');
      await tapOn(tester, 'https://example.com');

      expect(launched, ['https://example.com']);
    });

    testWidgets('the text before and after the quote is kept', (tester) async {
      await pumpMessage(tester, 'before\n> quoted\nafter');

      expect(rendered(tester), startsWith('before\n'));
      expect(rendered(tester), endsWith('\nafter'));
      expect(find.text('quoted', findRichText: true), findsOneWidget);

      // A line that starts with the sign is a quote even at the top of the message.
      await pumpMessage(tester, '> quoted text');

      expect(hasWidgetSpan(tester), isTrue);
      expect(find.text('quoted text', findRichText: true), findsOneWidget);
    });
  });

  group('how each entity is drawn', () {
    testWidgets('a link is underlined in the colour of the text', (tester) async {
      await pumpMessage(tester, 'see https://example.com');

      final linkStyle = styleOf(tester, 'https://example.com')!;
      expect(linkStyle.decoration, TextDecoration.underline);
      expect(linkStyle.color, style.color);
    });

    testWidgets('bold, strikethrough, underline, code and italic', (tester) async {
      await pumpMessage(tester, '*b* ~s~ +u+ `c`');

      expect(rendered(tester), 'b s u c');
      expect(styleOf(tester, 'b')?.fontWeight, FontWeight.bold);
      expect(styleOf(tester, 's')?.decoration, TextDecoration.lineThrough);
      expect(styleOf(tester, 'u')?.decoration, TextDecoration.underline);
      expect(styleOf(tester, 'c')?.fontFamily, 'Courier');

      await pumpMessage(tester, 'this is _important_ now');

      expect(rendered(tester), 'this is important now');
      expect(styleOf(tester, 'important')?.fontStyle, FontStyle.italic);
    });

    testWidgets('nested decorations combine', (tester) async {
      await pumpMessage(tester, '~+both+~');

      expect(
        styleOf(tester, 'both')?.decoration,
        TextDecoration.combine([TextDecoration.lineThrough, TextDecoration.underline]),
      );
    });
  });

  group('when the text is not interactive', () {
    testWidgets('a link is still drawn as a link, but a tap on it opens nothing and reaches the row underneath', (
      tester,
    ) async {
      var rowTaps = 0;
      await pumpMessage(tester, 'see https://example.com', interactive: false, onRowTap: () => rowTaps++);

      expect(styleOf(tester, 'https://example.com')?.decoration, TextDecoration.underline);

      await tapOn(tester, 'https://example.com');

      expect(launched, isEmpty);
      expect(recognizers(tester), isEmpty);
      expect(rowTaps, 1);
    });
  });

  group('when the text changes', () {
    testWidgets('the new text is shown and its link opened', (tester) async {
      await pumpMessage(tester, 'see first.com');
      await pumpMessage(tester, 'see second.org');

      expect(rendered(tester), 'see second.org');
      await tapOn(tester, 'second.org');
      expect(launched, ['https://second.org']);
    });

    testWidgets('turning interactivity off removes the tap targets', (tester) async {
      await pumpMessage(tester, 'see https://example.com');
      expect(recognizers(tester), hasLength(1));

      await pumpMessage(tester, 'see https://example.com', interactive: false);
      expect(recognizers(tester), isEmpty);
    });
  });
}
