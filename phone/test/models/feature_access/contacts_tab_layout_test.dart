import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

ContactsBottomMenuTab _contacts({required ContactsLayout layout}) => ContactsBottomMenuTab(
  contactSourceTypes: const [ContactSourceType.external],
  layout: layout,
  enabled: true,
  initial: false,
  titleL10n: 'main_BottomNavigationBarItemLabel_contacts',
  icon: Icons.contacts,
);

void main() {
  group('which contacts screen a deployment gets', () {
    test('the other arrangement is a separate destination', () {
      expect(
        _contacts(layout: const ContactsUnifiedLayout()).routePath,
        '${MainFlavor.contacts.name}/${ContactsBottomMenuTab.unifiedSegment}',
      );
    });

    test('and favourites are offered only where there is a place for them', () {
      // The tabbed arrangement keeps favourites in a section of their own, so
      // the flag says nothing there however it is set.
      expect(_contacts(layout: const ContactsUnifiedLayout()).offersFavorites, isTrue);
      expect(_contacts(layout: const ContactsUnifiedLayout(favorites: false)).offersFavorites, isFalse);
      expect(_contacts(layout: const ContactsTabbedLayout()).offersFavorites, isFalse);
    });
  });
}
