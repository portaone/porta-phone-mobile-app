import 'package:test/test.dart';
import 'package:text_entities/text_entities.dart';

/// The first link in [text], as written.
String? linkIn(String text) => firstLink(text)?.value;

/// The first email address in [text], as written.
String? emailIn(String text) {
  for (final entity in detectLinks(text)) {
    if (entity.type == TextEntityType.email) return entity.value;
  }
  return null;
}

void main() {
  group('ordinary text is not a link', () {
    const notLinks = {
      'python attribute access': 'string.ascii_letters + string.digits',
      'method call': 'random.choice',
      'dotted module path': 'use os.path.join here',
      'nonsense pair': 'asd.zxc',
      'document file name': 'report.pdf attached',
      'source file name': 'main.dart',
      'config file name': 'config.yaml',
      'markup file name': 'index.html',
      'missing space after a full stop': 'the sentence ends here.Then the next one starts',
      'abbreviated name': 'Mr.Smith',
      'semantic version': 'version 1.2.3',
      'decimal number': 'that costs 3.14 dollars',
      'plain prose': 'no link here at all',
      'empty text': '',
      'a lone scheme': 'type https:// and then the host',
      'a Cyrillic word with a full stop':
          '\u043f\u0440\u0438\u0432\u0456\u0442.\u044f\u043a \u0441\u043f\u0440\u0430\u0432\u0438',
      'a path segment that looks like a host': 'see some/path/example.com here',
      'an at sign with no domain': 'meet @ noon',
    };

    notLinks.forEach((description, text) {
      test(description, () => expect(detectLinks(text), isEmpty, reason: '"$text" must not be linkified'));
    });
  });

  group('real links are recognised', () {
    // Escaped because source files stay ASCII. These are the decoded forms a user gets by typing an
    // address, or by copying it from an app that shows it decoded.
    const cyrillicPath = 'https://uk.wikipedia.org/wiki/\u041f\u0442\u0430\u0445_(\u0431\u043e\u0433)';
    const cyrillicHost = '\u0441\u0430\u0439\u0442.\u0443\u043a\u0440';
    const cyrillicHostAndPath =
        '\u043f\u0440\u0438\u043a\u043b\u0430\u0434.\u0443\u043a\u0440/\u0448\u043b\u044f\u0445';
    const chineseHost = 'https://\u4f8b\u5b50.\u6d4b\u8bd5';

    const links = {
      'bare host': ('portaone.com', 'portaone.com'),
      'host with path': ('webtrit.com/pricing', 'webtrit.com/pricing'),
      'www prefix': ('www.example.com', 'www.example.com'),
      'https with path, query and fragment': (
        'https://sub.domain.co.uk/path?a=b#frag here',
        'https://sub.domain.co.uk/path?a=b#frag',
      ),
      'http scheme': ('http://example.com/x', 'http://example.com/x'),
      'long tld': ('shop.example.online', 'shop.example.online'),
      'country code tld': ('my.site.io', 'my.site.io'),
      'ip address behind a scheme': ('http://192.168.1.1:8080/admin', 'http://192.168.1.1:8080/admin'),
      'port on a bare host': ('example.com:8080/x', 'example.com:8080/x'),
      'single-label host behind a scheme': ('http://localhost:3000/x', 'http://localhost:3000/x'),
      'fragment route': ('https://x.com/#/route', 'https://x.com/#/route'),
      'uppercase': ('HTTPS://WEBTRIT.COM', 'HTTPS://WEBTRIT.COM'),
      'mixed case bare host': ('Example.Com', 'Example.Com'),
      'a question mark ending the sentence after a bare host': ('Visit example.com?', 'example.com'),
      'a question mark after a bare path': ('is it at example.com/faq?', 'example.com/faq'),
      'a trailing slash': ('see https://example.com/a/.', 'https://example.com/a/'),
      'a Cyrillic path': ('see $cyrillicPath now', cyrillicPath),
      'a Cyrillic host with a Cyrillic TLD': ('see $cyrillicHost now', cyrillicHost),
      'a Cyrillic host and path': ('see $cyrillicHostAndPath now', cyrillicHostAndPath),
      'an internationalised host behind a scheme': ('see $chineseHost now', chineseHost),
      'a punycode TLD': ('see example.xn--j1amh now', 'example.xn--j1amh'),
      'a newer TLD': ('see example.academy now', 'example.academy'),
      'a newer TLD with a path': ('see example.ninja/x now', 'example.ninja/x'),
      'another newer TLD': ('see example.agency now', 'example.agency'),
      'a city TLD': ('see example.kyiv now', 'example.kyiv'),
      'a full stop after the dot of a host behind a scheme': ('go to https://example.com.', 'https://example.com'),
      'a full stop after the dot of a bare host': ('go to example.com. Then call', 'example.com'),
      'a colon after the dot that is not a port': ('at example.com.: the list', 'example.com'),
      'an IPv6 literal behind a scheme': ('admin at http://[::1]:8080/ now', 'http://[::1]:8080/'),
    };

    links.forEach((description, sample) {
      final (text, expected) = sample;
      test(description, () => expect(linkIn(text), expected));
    });

    test('finds every link in a message, in order', () {
      final links = detectLinks('see example.com and www.other.org today');

      expect(links.map((e) => e.value), ['example.com', 'www.other.org']);
      expect(links.map((e) => (e.start, e.end)), [(4, 15), (20, 33)]);
    });
  });

  group('parentheses that belong to the URL stay in it', () {
    // Browsers copy Wikipedia titles with literal parentheses and the rest percent-encoded, so this
    // is the shape users actually paste.
    const wikipediaTitle = 'https://uk.wikipedia.org/wiki/%D0%9F%D1%82%D0%B0%D1%85_(%D0%B1%D0%BE%D0%B3)';

    const links = {
      'percent-encoded title in parentheses': (wikipediaTitle, wikipediaTitle),
      'ascii title in parentheses': (
        'https://en.wikipedia.org/wiki/Bird_(god)',
        'https://en.wikipedia.org/wiki/Bird_(god)',
      ),
      'parentheses in the middle of the path': ('https://example.com/a_(b)_c/d', 'https://example.com/a_(b)_c/d'),
      'nested parentheses': ('https://example.com/a_(b_(c))', 'https://example.com/a_(b_(c))'),
      'link followed by prose': ('read $wikipediaTitle first', wikipediaTitle),
      'link with parentheses wrapped in parentheses': ('(see $wikipediaTitle)', wikipediaTitle),
      'percent-encoded parentheses': (
        'https://uk.wikipedia.org/wiki/%D0%9F%D1%82%D0%B0%D1%85_%28%D0%B1%D0%BE%D0%B3%29',
        'https://uk.wikipedia.org/wiki/%D0%9F%D1%82%D0%B0%D1%85_%28%D0%B1%D0%BE%D0%B3%29',
      ),
      'balanced braces': ('https://example.com/{id}/x', 'https://example.com/{id}/x'),
      'the closing parenthesis of the surrounding prose is left out': (
        'see the docs (https://example.com/a) first',
        'https://example.com/a',
      ),
      'a closing parenthesis and the full stop after it are left out': (
        '(see https://example.com/a.)',
        'https://example.com/a',
      ),
      'an unbalanced opening parenthesis is left out': ('https://example.com/a(b', 'https://example.com/a'),
      'a bracket that closes a different kind is left out': ('[see https://example.com/a(b]', 'https://example.com/a'),
      'a bare host in parentheses': ('the site (example.com) is down', 'example.com'),
    };

    links.forEach((description, sample) {
      final (text, expected) = sample;
      test(description, () => expect(linkIn(text), expected));
    });
  });

  group('characters a URL may carry stay in it', () {
    // RFC 3986 sub-delims and the brackets of a query array. Each one used to end the link, so the
    // tap target and the preview both got a shorter, different address.
    const links = {
      'semicolon': 'https://example.com/a;b',
      'apostrophe': "https://en.wikipedia.org/wiki/Don't_Stop_Me_Now",
      'exclamation mark': 'https://example.com/a!b',
      'asterisk': 'https://example.com/a*b',
      'dollar sign': r'https://example.com/a$b',
      'square brackets of a query array': 'https://example.com/?q[]=1&q[]=2',
      'pipe in a query': 'https://example.com/?b=c|d',
      'plus in a query': 'https://google.com/search?q=a+b',
      'tilde in a path': 'https://example.com/~user',
      'underscores in a path': 'https://example.com/a_b_c',
      'comma in a path': 'https://example.com/a,b/c',
      'colon in a path': 'https://example.com/a:b/c',
    };

    links.forEach((description, url) {
      test(description, () => expect(linkIn('open $url now'), url));
    });
  });

  group('sentence punctuation after a link is left out', () {
    const trailing = {
      'full stop': 'go to https://example.com/a.',
      'comma': 'see https://example.com/a, then call',
      'colon': 'at https://example.com/a: the list',
      'question mark': 'did you see https://example.com/a?',
      'exclamation mark': 'look: https://example.com/a!',
      'semicolon': 'see https://example.com/a; then call',
      'apostrophe closing a quotation': "it is 'https://example.com/a' now",
      'double quote closing a quotation': 'see "https://example.com/a".',
      'asterisk closing emphasis': 'see https://example.com/a* for details',
      'underscore closing emphasis': 'see _https://example.com/a_ now',
      'tilde closing emphasis': 'see ~https://example.com/a~ now',
      'several marks at once': 'really? https://example.com/a?!.',
      'angle brackets around it': 'see <https://example.com/a> now',
      'a backtick after it': 'run `https://example.com/a` now',
    };

    trailing.forEach((description, text) {
      test(description, () => expect(linkIn(text), 'https://example.com/a'));
    });
  });

  group('a fully qualified host with its trailing dot', () {
    const kept = {
      'before a path': 'https://example.com./path',
      'before a query': 'https://example.com.?q=1',
      'before a fragment': 'https://example.com.#top',
      'before a port': 'https://example.com.:8443/a',
      'on a www host': 'www.example.com./a',
      'on a bare host': 'example.com./a',
    };

    kept.forEach((description, url) {
      test('$description keeps the dot and what follows', () => expect(linkIn('see $url now'), url));
    });

    test('opens the same address', () {
      expect(firstLink('see https://example.com./path now')!.uri.toString(), 'https://example.com./path');
    });
  });

  group('one address never turns into another', () {
    // Anything matched is opened as https when it carries no scheme of its own, so a match that
    // drops an unsupported scheme sends the user somewhere else.
    const unsupported = [
      'ws://example.com/socket',
      'wss://sub.example.com/socket',
      'ftp://files.example.net/x.txt',
      'file:///etc/hosts',
    ];

    for (final text in unsupported) {
      test(
        '$text is not linkified',
        () => expect(detectLinks(text).where((e) => e.type == TextEntityType.link), isEmpty),
      );
    }
  });

  group('email addresses', () {
    const addresses = {
      'plain': ('write to john@mail.com today', 'john@mail.com'),
      'dotted local part': ('write to a.b@example.org today', 'a.b@example.org'),
      'plus tag in the local part': ('write to a+tag@gmail.com today', 'a+tag@gmail.com'),
      'apostrophe in the local part': ("write to o'brien@example.ie today", "o'brien@example.ie"),
      'TLD longer than four letters': ('write to john@company.email today', 'john@company.email'),
      'museum TLD': ('write to john@example.museum today', 'john@example.museum'),
      'subdomains': ('write to john@mail.co.uk today', 'john@mail.co.uk'),
      'digits': ('write to user42@example42.com today', 'user42@example42.com'),
      'a full stop ending the sentence is left out': ('write to john@mail.co.uk.', 'john@mail.co.uk'),
      'a quote around it is left out': ("write to 'john@mail.com' now", 'john@mail.com'),
      'after a label with a colon': ('Email:user@example.com', 'user@example.com'),
      'credentials without a scheme read as the address after the colon': ('user:pass@example.com', 'pass@example.com'),
      // A marker character is also a valid first character of a local part, so a match that skips
      // it opens a mail to a different, real address.
      'an underscore in front is part of the address': ('write to _service@example.com now', '_service@example.com'),
      'two underscores in front are part of the address': (
        'write to __service@example.com now',
        '__service@example.com',
      ),
      'a plus in front is part of the address': ('write to +tag@example.com now', '+tag@example.com'),
      'a tilde in front is part of the address': ('write to ~user@example.com now', '~user@example.com'),
      'an asterisk in front is part of the address': ('write to *ops@example.com now', '*ops@example.com'),
      'a marker at the start of the message': ('_service@example.com', '_service@example.com'),
      'underscores on both sides are formatting': ('write to _john@example.com_ now', 'john@example.com'),
      'asterisks on both sides are formatting': ('write to *john@example.com* now', 'john@example.com'),
      'tildes on both sides are formatting': ('write to ~john@example.com~ now', 'john@example.com'),
      'pluses on both sides are formatting': ('write to +john@example.com+ now', 'john@example.com'),
    };

    addresses.forEach((description, sample) {
      final (text, expected) = sample;
      test(description, () => expect(emailIn(text), expected));
    });

    test('after mailto:', () {
      final email = detectLinks('mailto:user@example.com').single;

      expect(email.value, 'user@example.com');
      expect(email.uri.toString(), 'mailto:user@example.com');
    });

    test('is not also read as a link to its domain or to a host before the at sign', () {
      expect(detectLinks('write to john@mail.com').map((e) => e.type), [TextEntityType.email]);
      expect(detectLinks('write to a.io@example.com').map((e) => e.type), [TextEntityType.email]);
    });

    test('an address and a link side by side', () {
      final entities = detectLinks('write john@mail.com or visit example.com');

      expect(entities.map((e) => (e.type, e.value)), [
        (TextEntityType.email, 'john@mail.com'),
        (TextEntityType.link, 'example.com'),
      ]);
    });
  });

  group('a link wins over an address inside it', () {
    const urls = [
      'https://example.com/unsubscribe?email=john@mail.com',
      'https://example.com/?to=a.b@c.org&x=1',
      'https://user:pass@example.com/x',
    ];

    for (final url in urls) {
      test(url, () {
        final entities = detectLinks('open $url now');

        expect(entities.map((e) => (e.type, e.value)), [(TextEntityType.link, url)]);
      });
    }
  });
}
