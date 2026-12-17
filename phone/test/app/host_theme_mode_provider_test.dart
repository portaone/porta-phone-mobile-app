import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/app_dependencies.dart';
import 'package:webtrit_phone/main.dart';

/// Counts how many times it was built from scratch, so a test can tell a
/// rebuild (state kept) from a remount (state lost).
class _Mounts extends StatefulWidget {
  const _Mounts(this.mounts);

  final List<int> mounts;

  @override
  State<_Mounts> createState() => _MountsState();
}

class _MountsState extends State<_Mounts> {
  @override
  void initState() {
    super.initState();
    widget.mounts.add(1);
  }

  @override
  Widget build(BuildContext context) => Text('${context.watch<ThemeMode?>()}', textDirection: TextDirection.ltr);
}

Widget _tree(ConfigSource<ThemeMode>? source, List<int> mounts) {
  return MultiProvider(providers: [hostThemeModeProvider(source)], child: _Mounts(mounts));
}

void main() {
  group('hostThemeModeProvider', () {
    testWidgets('keeps one shape, so gaining or losing a host mode does not remount what is below', (tester) async {
      final controller = StreamController<ThemeMode>.broadcast();
      addTearDown(controller.close);
      final ConfigSource<ThemeMode> host = (initial: ThemeMode.dark, updates: () => controller.stream);

      for (final (before, after) in [(null, host), (host, null)]) {
        final mounts = <int>[];
        // A fresh root per direction, so the first pump mounts anew.
        await tester.pumpWidget(const SizedBox.shrink());

        await tester.pumpWidget(_tree(before, mounts));
        await tester.pumpWidget(_tree(after, mounts));
        await tester.pump(Duration.zero);

        expect(mounts, hasLength(1), reason: before == null ? 'gaining' : 'losing');
      }
    });
  });
}
