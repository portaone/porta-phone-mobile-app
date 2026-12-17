import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/settings/features/about/widgets/widgets.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

EmbeddedData _resource(String uri) =>
    EmbeddedData(id: uri, uri: Uri.parse(uri), reconnectStrategy: ReconnectStrategy.softReload);

void main() {
  Widget wrap(EmbeddedData resource, ValueChanged<EmbeddedData> onOpen) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: EmbeddedLinkTile(resource: resource, onOpen: onOpen),
    ),
  );

  TextStyle styleOf(WidgetTester tester, String address) => tester.widget<Text>(find.text(address)).style!;

  int copyActionId(WidgetTester tester) {
    final l10n = AppLocalizations.of(tester.element(find.byType(EmbeddedLinkTile)))!;
    return CustomSemanticsAction.getIdentifier(CustomSemanticsAction(label: l10n.copyToClipboard_popupMenuItem));
  }

  // Whether a row opens goes by whether its resource can actually be loaded,
  // not by the scheme alone. A resource can name a scheme the app knows and
  // still be unopenable, because a loader may reject the rest of the address.
  // The address is the key; the row shows it as the URI renders it.
  final opensByAddress = {
    'https://webtrit.com/legal/privacy-policy-for-webtrit-app/': true,
    // No loader claims this scheme, and the screen that opens a resource
    // resolves its loader while building - so offering to open it would replace
    // "nothing happens" with a crash.
    'mailto:support@webtrit.com': false,
    // The scheme is written the way every bundled resource in the themes is
    // written; the single-colon spelling reaches the bundle with the scheme
    // still glued to the path and finds nothing.
    'asset://assets/themes/app.config.json': true,
    // Content carried inside the address survives this spelling ...
    'memory:SGVsbG8gd29ybGQ=': true,
    // ... but not this one: what follows '//' is lowercased while the address
    // is parsed, so the content is already ruined.
    'memory://SGVsbG8gd29ybGQ=': false,
  };

  const openable = 'https://webtrit.com/legal/privacy-policy-for-webtrit-app/';
  const unopenable = 'mailto:support@webtrit.com';

  testWidgets('a row opens on tap only when its resource can be loaded', (tester) async {
    for (final MapEntry(key: address, value: opens) in opensByAddress.entries) {
      final opened = <EmbeddedData>[];
      final resource = _resource(address);

      await tester.pumpWidget(wrap(resource, opened.add));
      await tester.tap(find.text(resource.uri.toString()));
      await tester.pump();

      expect(opened, opens ? [resource] : isEmpty, reason: address);
    }
  });

  testWidgets('a row is dressed as a link only when it opens', (tester) async {
    for (final MapEntry(key: address, value: opens) in opensByAddress.entries) {
      final shown = _resource(address).uri.toString();
      await tester.pumpWidget(wrap(_resource(address), (_) {}));

      final style = styleOf(tester, shown);
      final colorScheme = Theme.of(tester.element(find.text(shown))).colorScheme;

      if (opens) {
        expect(style.decoration, TextDecoration.underline, reason: address);
        expect(style.color, colorScheme.primary, reason: address);
      } else {
        expect(style.decoration, isNot(TextDecoration.underline), reason: address);
        expect(style.color, isNot(colorScheme.primary), reason: address);
      }
    }
  });

  testWidgets('the copy action sits on the node that carries the address, openable or not', (tester) async {
    final handle = tester.ensureSemantics();
    for (final address in [openable, unopenable]) {
      await tester.pumpWidget(wrap(_resource(address), (_) {}));

      final node = tester.getSemantics(find.text(address));

      expect(node.label, address);
      expect(node.getSemanticsData().customSemanticsActionIds, contains(copyActionId(tester)), reason: address);
    }
    handle.dispose();
  });
}
