part of 'conversations_search_cubit.dart';

/// What the conversation lists are searched by: the query and what the
/// contacts let it find - a chat by a member's contact, an SMS or a group by
/// the contact of one of its numbers.
final class ConversationsSearchState extends Equatable {
  ConversationsSearchState({this.query = '', this.contactTextByUser = const {}, this.contactNamesByNumber = const {}})
    : _query = query.toLowerCase();

  static final none = ConversationsSearchState();

  /// As typed.
  final String query;

  /// For each user id that has a contact, the contact's names and numbers,
  /// lowercased.
  final Map<String, String> contactTextByUser;

  /// For each number a contact has, by its digits, the contact's names,
  /// lowercased.
  final Map<String, String> contactNamesByNumber;

  /// Any case matches: a watch keyboard capitalises the first letter.
  final String _query;

  bool get isEmpty => query.isEmpty;

  /// Whether the query is in [text].
  bool inText(String? text) => text?.toLowerCase().contains(_query) ?? false;

  /// Whether the query is in [number] or in the name of a contact with it.
  bool inNumber(String number) =>
      number.contains(_query) || (contactNamesByNumber[_digits(number)]?.contains(_query) ?? false);

  /// Whether the query is in the contact of the user [userId].
  bool inUser(String userId) => contactTextByUser[userId]?.contains(_query) ?? false;

  /// Whether it finds a conversation between [numbers] whose newest message
  /// is [text]: by a number, the name of a contact with one of them, or the
  /// text. An empty query finds everything.
  bool findsByNumbers(Iterable<String> numbers, String? text) => isEmpty || numbers.any(inNumber) || inText(text);

  /// Whether it finds a message to the user [userId] reading [text]: by the
  /// user's contact or the text. An empty query finds everything.
  bool findsByUser(String userId, String? text) => isEmpty || inUser(userId) || inText(text);

  ConversationsSearchState withQuery(String query) => ConversationsSearchState(
    query: query,
    contactTextByUser: contactTextByUser,
    contactNamesByNumber: contactNamesByNumber,
  );

  /// A copy with the contact maps of [contacts]. The user's own contact is
  /// left out: it is a member of every chat and would find them all.
  ConversationsSearchState withContacts(Iterable<Contact> contacts) {
    final others = contacts.where((contact) => contact.isCurrentUser != true).toList();
    String names(Contact contact) =>
        // The names a contact has, not "null" for one it lacks.
        [contact.aliasName, contact.firstName, contact.lastName].nonNulls.join(' ').toLowerCase();

    return ConversationsSearchState(
      query: query,
      contactTextByUser: {
        for (final contact in others)
          if (contact.sourceType == ContactSourceType.external && contact.sourceId != null)
            contact.sourceId!: [names(contact), ...contact.phones.map((phone) => phone.number)].join(' '),
      },
      contactNamesByNumber: {
        for (final contact in others)
          for (final phone in contact.phones) _digits(phone.number): names(contact),
      },
    );
  }

  // shortcut: a number is matched by its digits as written, so a contact kept
  // without the country code is not found by an SMS number with it; match by a
  // normalised E.164 number once contacts carry one.
  static String _digits(String number) => number.replaceAll(RegExp(r'\D'), '');

  @override
  List<Object?> get props => [query, contactTextByUser, contactNamesByNumber];
}
