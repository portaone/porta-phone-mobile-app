import 'package:webtrit_phone/models/contact.dart';

/// Finds a contact by number; `null` when there is none.
typedef ContactLookup = Future<Contact?> Function(String number);

/// This client's contacts for the participants of somebody else's room, by
/// the numbers the room gives them.
///
/// The room is listed again whenever someone joins, leaves or is muted, while
/// a participant's contact does not change with it, so each number is looked
/// up once and kept rather than on every list. Lookups are asynchronous and
/// the room is written synchronously, so a number is [of] `null` until its
/// lookup ends, and [onFound] tells the owner when a lookup ended with a
/// contact that the participants it wrote do not have yet.
///
/// What is kept belongs to one invitation: [clear] when it ends, so a contact
/// changed since is found again next time.
///
/// It knows nothing of the room or of signaling; the owner gives it the
/// numbers and reads the contacts back.
class RoomContacts {
  RoomContacts({required ContactLookup lookup, required void Function() onFound})
    : _lookup = lookup,
      _onFound = onFound;

  final ContactLookup _lookup;
  final void Function() _onFound;

  /// Every number looked up or being looked up, with its contact once found.
  final Map<String, Contact?> _known = {};

  /// The contact with [number]; `null` without a number, while it is being
  /// looked up and when there is none.
  Contact? of(String? number) => number == null ? null : _known[number];

  /// Looks up every number of [numbers] not looked up yet.
  void look(Iterable<String?> numbers) {
    for (final number in numbers) {
      if (number == null || _known.containsKey(number)) continue;
      _known[number] = null;
      _find(number);
    }
  }

  Future<void> _find(String number) async {
    final contact = await _lookup(number);
    if (contact == null) return;
    _known[number] = contact;
    _onFound();
  }

  /// Forgets every contact: the invitation is over.
  void clear() => _known.clear();
}
