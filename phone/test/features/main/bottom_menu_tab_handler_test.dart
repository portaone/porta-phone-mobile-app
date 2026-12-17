import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/main/main.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  const keypad = KeypadBottomMenuTab(
    enabled: true,
    initial: true,
    titleL10n: 'main_BottomNavigationBarItemLabel_keypad',
    icon: Icons.dialpad,
  );
  const help = EmbeddedBottomMenuTab(id: 'help', enabled: true, initial: false, titleL10n: 'Help', icon: Icons.help);
  const shop = EmbeddedBottomMenuTab(
    id: 'shop',
    enabled: true,
    initial: false,
    titleL10n: 'Shop',
    icon: Icons.shopping_bag,
  );
  const recents = RecentsBottomMenuTab(
    supportsCallHistory: false,
    enabled: true,
    initial: false,
    titleL10n: 'main_BottomNavigationBarItemLabel_recents',
    icon: Icons.history,
  );
  const cdrsRecents = RecentsBottomMenuTab(
    supportsCallHistory: true,
    enabled: true,
    initial: false,
    titleL10n: 'main_BottomNavigationBarItemLabel_recents',
    icon: Icons.history,
  );

  // On a configuration reload the tabs router re-matches the active tab by
  // route name, and every embedded section shares one - so it lands on the
  // first of them whichever was open. These pin the correction that puts the
  // user back.
  test('reactivationIndex puts the user back on the tab they had open, and only then', () {
    final cases = <(String, List<BottomMenuTab>?, String?, List<BottomMenuTab>, int, int?)>[
      // A capability flip changed the recents tab, which replaces the routes;
      // the router landed on the first embedded section (index 1).
      (
        'back on the embedded section they had open',
        const [recents, help, shop],
        shop.routePath,
        const [cdrsRecents, help, shop],
        1,
        2,
      ),
      (
        'follows the open tab when the set is reordered',
        const [help, shop],
        shop.routePath,
        const [keypad, shop, help],
        2,
        1,
      ),
      (
        'leaves the router alone while the set is unchanged',
        const [keypad, help, shop],
        shop.routePath,
        const [keypad, help, shop],
        0,
        null,
      ),
      (
        'accepts the router\'s choice when the open tab is gone',
        const [keypad, help, shop],
        shop.routePath,
        const [keypad, help],
        1,
        null,
      ),
      (
        'no correction when the router already landed right',
        const [recents, shop],
        shop.routePath,
        const [cdrsRecents, shop],
        1,
        null,
      ),
      ('nothing on the very first frame', null, null, const [keypad, help], 0, null),
    ];
    for (final (name, previousTabs, previousPath, tabs, activeIndex, expected) in cases) {
      final index = BottomMenuTabHandler.reactivationIndex(
        previousTabs: previousTabs,
        previousPath: previousPath,
        tabs: tabs,
        activeIndex: activeIndex,
      );
      expect(index, expected, reason: name);
    }
  });
}
