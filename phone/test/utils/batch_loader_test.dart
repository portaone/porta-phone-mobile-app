import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/utils/utils.dart';

void main() {
  late List<List<String>> asked;
  late Set<String> stale;

  /// Values named by their key and the call that brought them; one in [stale] is no longer fresh.
  BatchLoader<String, String> loader() => BatchLoader(
    (keys) async {
      asked.add(keys);
      return {
        for (final key in keys)
          if (key != 'gone') key: '$key-${asked.length}',
      };
    },
    maxBatch: 100,
    isFresh: (value) => !stale.contains(value),
  );

  setUp(() {
    asked = [];
    stale = {};
  });

  test('a value is kept while it is fresh, then asked for again', () async {
    final subject = loader();

    expect(await subject.of('a'), 'a-1');
    expect(await subject.of('a'), 'a-1');
    stale.add('a-1');
    expect(await subject.of('a'), 'a-2');
    expect(asked, hasLength(2));
  });

  test('a fresh value is asked of the loader whatever is kept', () async {
    final subject = loader();
    await subject.of('a');

    expect(await subject.of('a', fresh: true), 'a-2');
  });

  test('keys asked for in the same moment go as one call, of the most a call takes', () async {
    final subject = loader();
    final keys = [for (var i = 0; i < 150; i++) 'key$i'];

    final answers = await Future.wait(keys.map(subject.of));

    expect(asked.map((batch) => batch.length), [100, 50]);
    expect(answers.every((value) => value != null), isTrue);
  });

  test('a key the loader leaves out has no value', () async {
    final subject = loader();

    final answers = await Future.wait([subject.of('a'), subject.of('gone')]);

    expect(answers.first, isNotNull);
    expect(answers.last, isNull);
  });
}
