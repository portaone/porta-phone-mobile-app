import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app has one source of its lifecycle, `AppLifecycle`, and one place
/// that reads the binding for it: the main isolate's implementation. A
/// component that observed the binding on its own would have to assume where
/// the app starts and would learn only from changes - and when the platform
/// starts the app already out of sight no change ever comes, so it would
/// believe for the whole run that the app is in front. Nothing else would
/// notice such a component: this test is what keeps the rule.
const _theSource = 'lib/data/app_lifecycle.dart';

/// What reads or observes the binding's lifecycle directly.
final _bindingLifecycle = RegExp(r'didChangeAppLifecycleState|AppLifecycleListener\(|\.lifecycleState\b');

/// Generated code is written by tools, not by us, and is not where the rule
/// can be broken.
bool _generated(String path) =>
    path.endsWith('.g.dart') ||
    path.endsWith('.freezed.dart') ||
    path.endsWith('.gr.dart') ||
    path.endsWith('.gen.dart') ||
    path.endsWith('.mapper.dart') ||
    path.contains('/l10n/');

/// [line] without a trailing `//` comment, which may name the API freely.
String _code(String line) => line.replaceFirst(RegExp(r'//.*$'), '');

void main() {
  test('only the app lifecycle source reads or observes the binding lifecycle', () {
    final violations = <String>[];
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((file) {
      final path = file.path.replaceAll(r'\', '/');
      return path.endsWith('.dart') && path != _theSource && !_generated(path);
    });
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (_bindingLifecycle.hasMatch(_code(lines[i]))) {
          violations.add('${file.path.replaceAll(r'\', '/')}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'Read the app lifecycle from AppLifecycle (context.read<AppLifecycle>() or a constructor '
          'parameter), not from the binding:\n${violations.join('\n')}',
    );
  });

  test('the source itself still reads the binding, so the check above is looking at the right file', () {
    expect(File(_theSource).readAsStringSync(), contains('didChangeAppLifecycleState'));
  });
}
