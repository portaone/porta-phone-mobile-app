import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/theme/models/resource_loader.dart';

void main() {
  ResourceLoader build(String uri) => ResourceLoader.fromUri(uri);

  group('inline content', () {
    test('is decoded when it follows a single colon, capitals kept, which is what the single colon buys', () async {
      const content = 'MiXeD CaSe';
      final loader = build('memory:${base64Encode(utf8.encode(content))}');

      expect(loader, isA<MemoryResourceLoader>());
      expect(utf8.decode(base64Decode(await loader.loadContent())), content);
    });

    test('is refused when written after slashes, instead of decoding to nonsense', () {
      expect(() => build('memory://${base64Encode(utf8.encode('Hello world'))}'), throwsArgumentError);
    });
  });

  group('bundled content', () {
    test('is addressed without its scheme, written with slashes or a single colon', () {
      for (final uri in ['asset://assets/themes/app.config.json', 'asset:assets/themes/app.config.json']) {
        expect(build(uri).resourceUri.toString(), 'assets/themes/app.config.json', reason: uri);
      }
    });
  });

  test('a remote address is kept whole', () {
    expect(build('https://webtrit.com/legal/x').resourceUri.toString(), 'https://webtrit.com/legal/x');
  });

  test('an unknown scheme is refused', () {
    expect(() => build('mailto:support@webtrit.com'), throwsArgumentError);
  });
}
