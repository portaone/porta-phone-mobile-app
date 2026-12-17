import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  const local = ContactsSourceSelection(ContactSourceType.local);
  const external = ContactsSourceSelection(ContactSourceType.external);
  const favorites = ContactsFavoritesSelection();

  test('which address book is shown', () {
    final cases = <(String, List<ContactSourceType>, ContactSourceType, ContactSourceType?)>[
      (
        'the one that was remembered, when it is still offered',
        [ContactSourceType.local, ContactSourceType.external],
        ContactSourceType.external,
        ContactSourceType.external,
      ),
      // The choice outlives a change of configuration, and it starts out as a
      // default nobody made.
      (
        'the first one, when what was remembered is no longer offered',
        [ContactSourceType.external],
        ContactSourceType.local,
        ContactSourceType.external,
      ),
      ('none, when no address book is offered at all', [], ContactSourceType.local, null),
    ];
    for (final (reason, offered, remembered, expected) in cases) {
      expect(offered.shown(remembered), expected, reason: reason);
    }
  });

  test('which list is shown', () {
    final cases = <(String, List<ContactsListSelection>, ContactSourceType, bool, ContactsListSelection)>[
      (
        'the favourites, when they were picked and are offered',
        [local, external, favorites],
        ContactSourceType.local,
        true,
        favorites,
      ),
      (
        'the remembered book, when the favourites were not picked',
        [local, external, favorites],
        ContactSourceType.local,
        false,
        local,
      ),
      // A section that stopped carrying favourites must not open on a list it
      // does not offer.
      (
        'an address book, when the favourites were picked but are no longer offered',
        [local, external],
        ContactSourceType.external,
        true,
        external,
      ),
      (
        'the first book, when the remembered one is no longer offered',
        [external, favorites],
        ContactSourceType.local,
        false,
        external,
      ),
      // Favourites hold only the people someone has starred, so opening on
      // them when nothing was chosen would greet a new account with an empty
      // screen.
      (
        'the first BOOK rather than the first entry, when favourites come first',
        [favorites, external],
        ContactSourceType.local,
        false,
        external,
      ),
      // Reachable without anyone meaning it: a tab configured for extensions,
      // on a core that does not carry them, loses its only book.
      ('the favourites, when they are all there is', [favorites], ContactSourceType.external, false, favorites),
      // A tab configured with no lists shows an empty screen, exactly as the
      // tabbed arrangement does with no address books.
      ('the favourites, when nothing at all is offered', [], ContactSourceType.external, false, favorites),
    ];
    for (final (reason, offered, remembered, favoritesPicked, expected) in cases) {
      expect(
        offered.shown(remembered: remembered, favorites: favoritesPicked),
        expected,
        reason: reason,
      );
    }
  });
}
