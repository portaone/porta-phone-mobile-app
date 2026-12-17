import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

BottomMenuTab _favorites({required bool enabled}) => FavoritesBottomMenuTab(
  enabled: enabled,
  initial: false,
  titleL10n: 'main_BottomNavigationBarItemLabel_favorites',
  icon: Icons.star,
);

BottomMenuTab _contacts({required ContactsLayout layout, bool enabled = true}) => ContactsBottomMenuTab(
  contactSourceTypes: const [ContactSourceType.external],
  layout: layout,
  enabled: enabled,
  initial: true,
  titleL10n: 'main_BottomNavigationBarItemLabel_contacts',
  icon: Icons.contacts,
);

/// Whether favourites are reachable decides whether marking one is offered at
/// all. The two arrangements are configured separately, so this is the one
/// question both of them answer.
void main() {
  test('favourites are reachable only where something shows them', () {
    final cases = <(String, bool, BottomMenuTab, bool)>[
      ('reachable when they have a section of their own', true, _contacts(layout: const ContactsTabbedLayout()), true),
      // The arrangement this install ships: no section, a star on the
      // contacts screen. Marking someone has to stay possible, or the filter
      // is a control over a list nobody can fill.
      (
        'reachable when the contacts list filters by them instead',
        false,
        _contacts(layout: const ContactsUnifiedLayout()),
        true,
      ),
      // The arrangement has a place for favourites and the deployment chose
      // not to use it: nothing shows them, so nothing offers to mark one.
      (
        'out of reach when that list is told to leave them out',
        false,
        _contacts(layout: const ContactsUnifiedLayout(favorites: false)),
        false,
      ),
      (
        'out of reach when the section is off and the list does not filter by them',
        false,
        _contacts(layout: const ContactsTabbedLayout()),
        false,
      ),
      (
        'out of reach when the contacts tab that would filter is itself off',
        false,
        _contacts(layout: const ContactsUnifiedLayout(), enabled: false),
        false,
      ),
    ];
    for (final (reason, section, contacts, expected) in cases) {
      final config = BottomMenuConfig(
        tabs: [
          _favorites(enabled: section),
          contacts,
        ],
      );

      expect(config.favoritesReachable, expected, reason: reason);
    }
  });
}
