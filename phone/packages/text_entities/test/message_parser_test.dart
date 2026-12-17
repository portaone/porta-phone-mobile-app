import 'package:test/test.dart';
import 'package:text_entities/text_entities.dart';

/// The parse as `(type, shown text)` pairs, in entity order.
List<(TextEntityType, String)> shape(String source) =>
    parseMessage(source).entities.map((e) => (e.type, e.value)).toList();

void main() {
  group('plain text', () {
    const texts = [
      'no markup here',
      '',
      'multi\nline\ntext',
      'snake_case_name and my_file.dart',
      '1+1=2 and a+b+c',
      '2 * 3 * 4 = 24',
      'files in ~/tmp and ~user',
      'a > b and b -> c',
      'a lone * star and a lone _ bar',
      'price: 5*',
      'x`y',
      // A marker does not open before a space, close after one, or open or close inside a word.
      '* not bold*',
      '*not bold *',
      'a*b* and x_y_',
      '*a*b',
      // An unclosed marker, emphasis across a line break and an empty pair are shown as written.
      '*unclosed and _also',
      '*first\nsecond*',
      '_a\nb_',
      '** and __',
      // A lone > is text.
      '>',
      '> ',
    ];

    for (final text in texts) {
      test('"${text.replaceAll('\n', r'\n')}" is shown as written, with no entities', () {
        final parsed = parseMessage(text);

        expect(parsed.text, text);
        expect(parsed.entities, isEmpty);
      });
    }
  });

  group('emphasis', () {
    const cases = {
      '*bold*': ('bold', TextEntityType.bold),
      '_italic_': ('italic', TextEntityType.italic),
      '~gone~': ('gone', TextEntityType.strikethrough),
      '+under+': ('under', TextEntityType.underline),
      '`code`': ('code', TextEntityType.code),
    };

    cases.forEach((source, expected) {
      final (text, type) = expected;

      test('$source is shown as "$text" with one ${type.name} entity', () {
        final parsed = parseMessage(source);

        expect(parsed.text, text);
        expect(parsed.entities, [TextEntity(type: type, start: 0, end: text.length, value: text)]);
      });
    });

    test('inside a sentence, with the offsets of the shown text', () {
      final parsed = parseMessage('this is *very* important');

      expect(parsed.text, 'this is very important');
      expect(parsed.entities.single, const TextEntity(type: TextEntityType.bold, start: 8, end: 12, value: 'very'));
    });
  });

  group('markup is shown without its markers', () {
    const cases = <String, (String, String, List<(TextEntityType, String)>)>{
      'several words': ('a *b c d* e', 'a b c d e', [(TextEntityType.bold, 'b c d')]),
      'next to punctuation': ('(*a*), "_b_"!', '(a), "b"!', [(TextEntityType.bold, 'a'), (TextEntityType.italic, 'b')]),
      'different markers nest': (
        '*bold _both_ bold*',
        'bold both bold',
        [(TextEntityType.bold, 'bold both bold'), (TextEntityType.italic, 'both')],
      ),
      'two spans side by side': ('*a* and _b_', 'a and b', [(TextEntityType.bold, 'a'), (TextEntityType.italic, 'b')]),
      'the same marker does not nest in itself': ('*a *b* c*', 'a *b c*', [(TextEntityType.bold, 'a *b')]),
      'code content is shown as written, with no emphasis inside': (
        'run `my_var_name *x*` now',
        'run my_var_name *x* now',
        [(TextEntityType.code, 'my_var_name *x*')],
      ),
      'emphasis around a link and more text': (
        '*see https://example.com/a now*',
        'see https://example.com/a now',
        [(TextEntityType.bold, 'see https://example.com/a now'), (TextEntityType.link, 'https://example.com/a')],
      ),
      'underscores around an address are italic around it': (
        '_john@example.com_',
        'john@example.com',
        [(TextEntityType.italic, 'john@example.com'), (TextEntityType.email, 'john@example.com')],
      ),
      'asterisks around an address are bold around it': (
        '*john@example.com*',
        'john@example.com',
        [(TextEntityType.bold, 'john@example.com'), (TextEntityType.email, 'john@example.com')],
      ),
      'an email address is atomic too': (
        '_mail john_doe@mail.com_',
        'mail john_doe@mail.com',
        [(TextEntityType.italic, 'mail john_doe@mail.com'), (TextEntityType.email, 'john_doe@mail.com')],
      ),
      'a line starting with > is a quote, the prefix removed': (
        '> quoted text',
        'quoted text',
        [(TextEntityType.quote, 'quoted text')],
      ),
      'the quote prefix works without a space too': ('>quoted', 'quoted', [(TextEntityType.quote, 'quoted')]),
      'only the quoted line is a quote': ('> asked\nanswered', 'asked\nanswered', [(TextEntityType.quote, 'asked')]),
      'consecutive quoted lines are quotes each': (
        '> one\n> two',
        'one\ntwo',
        [(TextEntityType.quote, 'one'), (TextEntityType.quote, 'two')],
      ),
      'an arrow inside a line is not a quote': (
        'go -> https://example.com',
        'go -> https://example.com',
        [(TextEntityType.link, 'https://example.com')],
      ),
      'a > inside a line is not a quote': (
        'a > b, see https://example.com',
        'a > b, see https://example.com',
        [(TextEntityType.link, 'https://example.com')],
      ),
      'a link inside a quote is found': (
        '> see https://example.com',
        'see https://example.com',
        [(TextEntityType.quote, 'see https://example.com'), (TextEntityType.link, 'https://example.com')],
      ),
      'emphasis inside a quote': ('> a *b*', 'a b', [(TextEntityType.quote, 'a b'), (TextEntityType.bold, 'b')]),
    };

    cases.forEach((description, sample) {
      final (source, text, entities) = sample;

      test(description, () {
        expect(parseMessage(source).text, text);
        expect(shape(source), entities);
      });
    });
  });

  group('links are atomic', () {
    const untouched = {
      'an underscore earlier on the line': 'rename my_file then open https://example.com/a_b',
      'an underscore on an earlier line': 'my_var\nsee https://example.com/x_y',
      'a plus earlier on the line': 'search 1+1 at https://google.com/search?q=a+b',
      'a tilde earlier on the line': 'files in ~/tmp, docs at https://example.com/~user',
      'an opener whose only closer is inside the link': 'a _b https://example.com/c_d',
      'a star inside the link': 'see https://example.com/a*b*c now',
    };

    untouched.forEach((description, text) {
      test('$description: text unchanged, link whole', () {
        final parsed = parseMessage(text);

        expect(parsed.text, text);
        expect(parsed.entities.where((e) => e.type != TextEntityType.link), isEmpty);
        expect(parsed.entities.where((e) => e.type == TextEntityType.link).single.value, firstLink(text)!.value);
      });
    });

    const wrapped = {
      '*https://example.com*': TextEntityType.bold,
      '_https://example.com_': TextEntityType.italic,
      '~https://example.com~': TextEntityType.strikethrough,
      '+https://example.com+': TextEntityType.underline,
      '`https://example.com`': TextEntityType.code,
    };

    wrapped.forEach((source, type) {
      test('$source is a link inside ${type.name}, markers removed', () {
        final parsed = parseMessage(source);

        expect(parsed.text, 'https://example.com');
        expect(shape(source), [(type, 'https://example.com'), (TextEntityType.link, 'https://example.com')]);
      });
    });
  });

  group('the result is consistent', () {
    const samples = [
      '> *quoted* https://example.com/a_(b)\nplain _x_ john@mail.com `code`',
      'a *b _c ~d +e+ d~ c_ b* https://x.com/y?z=1',
      '*https://example.com* and _john@mail.com_',
    ];

    for (final sample in samples) {
      test('entities never cross: "${sample.replaceAll('\n', r'\n')}"', () {
        final entities = parseMessage(sample).entities;

        for (final a in entities) {
          for (final b in entities) {
            final disjoint = a.end <= b.start || b.end <= a.start;
            final nested = (a.start <= b.start && b.end <= a.end) || (b.start <= a.start && a.end <= b.end);
            expect(disjoint || nested, isTrue, reason: '$a crosses $b');
          }
        }
      });
    }
  });
}
