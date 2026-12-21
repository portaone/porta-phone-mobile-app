import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';

import 'package:webtrit_phone/repositories/repositories.dart';

void main() {
  late DateTime now;
  late List<List<String>> asked;

  AttachmentLinks links({Duration lifetime = const Duration(hours: 1)}) => AttachmentLinks((ids) async {
    asked.add(ids);
    return {
      for (final id in ids)
        if (id != 'gone')
          id: AttachmentLinkInfo(url: 'url-$id-${asked.length}', thumbnailUrl: null, expiresAt: now.add(lifetime)),
    };
  });

  /// A test that runs at [now], which it may move on.
  void testAt(String description, Future<void> Function() body) {
    test(description, () => withClock(Clock(() => now), body));
  }

  setUp(() {
    now = DateTime.utc(2026, 12, 17, 12);
    asked = [];
  });

  testAt('a link is kept until it is about to expire, then asked for again', () async {
    final subject = links();

    expect((await subject.of('a'))?.url, 'url-a-1');
    now = now.add(const Duration(minutes: 30));
    expect((await subject.of('a'))?.url, 'url-a-1');
    now = now.add(const Duration(minutes: 29));
    expect((await subject.of('a'))?.url, 'url-a-2');
    expect(asked, hasLength(2));
  });

  testAt('a fresh link is asked of the core whatever is kept', () async {
    final subject = links();
    await subject.of('a');

    expect((await subject.of('a', fresh: true))?.url, 'url-a-2');
  });

  testAt('ids asked for in the same moment go as one request, of a hundred at most', () async {
    final subject = links();
    final ids = [for (var i = 0; i < 150; i++) 'id$i'];

    final answers = await Future.wait(ids.map(subject.of));

    expect(asked.map((batch) => batch.length), [100, 50]);
    expect(answers.every((link) => link != null), isTrue);
  });

  testAt('an id the core leaves out has no link', () async {
    final subject = links();

    final answers = await Future.wait([subject.of('a'), subject.of('gone')]);

    expect(answers.first, isNotNull);
    expect(answers.last, isNull);
  });
}
