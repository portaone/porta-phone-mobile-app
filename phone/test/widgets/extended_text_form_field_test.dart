import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:phone_number/phone_number.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

void main() {
  Widget wrapWithMaterial(Widget child) {
    return MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets('initialValue keeps or strips the prefix as includePrefixInData says', (tester) async {
    const prefix = '+380 ';
    const initial = '${prefix}991112233';

    for (final (includePrefixInData, expected) in [(false, initial), (true, '991112233')]) {
      await tester.pumpWidget(
        wrapWithMaterial(
          ExtendedTextFormField(
            key: ValueKey(includePrefixInData),
            initialValue: initial,
            decoration: const InputDecoration(prefixText: prefix),
            includePrefixInData: includePrefixInData,
          ),
        ),
      );

      await tester.pumpAndSettle();

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.controller.text, expected, reason: 'includePrefixInData: $includePrefixInData');
    }
  });

  testWidgets('emits the value with or without the prefix, a phone number normalized', (tester) async {
    const prefix = '+380 ';
    final cases = <(bool, TextInputType, String, String)>[
      (false, TextInputType.text, 'hello', 'hello'),
      (true, TextInputType.text, '12345', '${prefix}12345'),
      (true, TextInputType.phone, '0𝟗9 111 22 33', '$prefix${PhoneParser.normalize('0𝟗9 111 22 33')}'),
      (false, TextInputType.phone, '0𝟗𝟗 111 22 33', PhoneParser.normalize('0𝟗𝟗 111 22 33')),
    ];

    for (final (includePrefixInData, keyboardType, input, expected) in cases) {
      String? emitted;

      await tester.pumpWidget(
        wrapWithMaterial(
          ExtendedTextFormField(
            key: ValueKey((includePrefixInData, keyboardType)),
            decoration: const InputDecoration(prefixText: prefix),
            includePrefixInData: includePrefixInData,
            keyboardType: keyboardType,
            onChanged: (value) => emitted = value,
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), input);
      await tester.pump();

      expect(emitted, expected, reason: 'includePrefixInData: $includePrefixInData, $keyboardType');
    }
  });
}
