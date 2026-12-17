import 'package:test/test.dart';

import 'package:webtrit_phone_tools/src/commands/app_resources/utils/utils.dart';

void main() {
  group('IcuPlaceholders.namesIn', () {
    test('reads the arguments of a message', () {
      const cases = <String, Set<String>>{
        // Plain arguments.
        '{description} (code: {code})': {'description', 'code'},
        // None from plain text.
        'Could not forward': {},
        // An argument used twice is read once.
        '{name} called, call {name} back': {'name'},
        // The selector of a plural and the arguments of its branches, not its branch keys.
        '{count, plural, =0{No calls} one{{count} call from {name}} other{{count} calls}}': {'count', 'name'},
        // A select with spaces around its branches.
        '{gender, select, male {He} female {She} other {They}} called {name}': {'gender', 'name'},
        // Through a select nested in a plural.
        '{count, plural, one{{gender, select, male{his} other{their}} call from {name}} other{calls}}': {
          'count',
          'gender',
          'name',
        },
        // `use-escaping` is off in the app, so `gen-l10n` reads an apostrophe as
        // plain text: a quoted argument is still an argument.
        "Couldn't forward to {name}": {'name'},
        "'{name}'": {'name'},
      };

      cases.forEach((message, names) => expect(IcuPlaceholders.namesIn(message), names, reason: message));
    });

    test('refuses a message that does not parse', () {
      const messages = [
        // An unclosed argument.
        'Hello {name',
        // A stray closing brace.
        'Hello }',
        // An argument that is not an identifier.
        'Hello {}',
        'Hello {first name}',
        // An unclosed branch.
        '{count, plural, one{call other{calls}}',
      ];

      for (final message in messages) {
        expect(IcuPlaceholders.namesIn(message), isNull, reason: message);
      }
    });
  });
}
