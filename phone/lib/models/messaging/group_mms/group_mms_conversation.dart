import 'package:equatable/equatable.dart';

/// A group MMS conversation: one thread with several outside numbers, where
/// everyone sees every reply. The set of its numbers is the conversation -
/// members are fixed, another set is another conversation - and it has no name.
class GroupMmsConversation extends Equatable {
  const GroupMmsConversation({
    required this.id,
    required this.phoneNumbers,
    required this.readOnly,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;

  /// Every participant's number, ours included, sorted.
  final List<String> phoneNumbers;

  /// More recipients than the provider takes: it can be read, not replied to.
  final bool readOnly;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// The numbers but the user's own: who the group is with.
  List<String> otherNumbers(Iterable<String> userNumbers) {
    return phoneNumbers.where((number) => !userNumbers.contains(number)).toList();
  }

  /// Who the group is with in one line, the way the core titles its pushes:
  /// two numbers, then how many more (`+12125550101, +13105550102 +1`).
  String title(Iterable<String> userNumbers) => numbersTitle(phoneNumbers, userNumbers);

  /// [title] of a set of numbers, for a group that is not stored yet.
  static String numbersTitle(Iterable<String> phoneNumbers, Iterable<String> userNumbers) {
    final others = phoneNumbers.where((number) => !userNumbers.contains(number)).toList();
    final shown = others.take(2).join(', ');
    return others.length > 2 ? '$shown +${others.length - 2}' : shown;
  }

  /// The user's number in this group, which a reply is sent from; null when the
  /// user holds none of them any more. See [senderNumber] for [canSend].
  String? userNumber(Iterable<String> userNumbers, {bool Function(String number)? canSend}) {
    return senderNumber(phoneNumbers, userNumbers, canSend: canSend);
  }

  /// The number of the user's in a group of [phoneNumbers] a reply goes from:
  /// the first of them [canSend] allows, so that a group holding the user's
  /// toll-free and local numbers takes a reply from the local one where the
  /// core keeps toll-free numbers from groups. Where none is allowed it is the
  /// first of them still, which the screen shows as unable to send; null when
  /// the user holds none of the group's numbers.
  static String? senderNumber(
    Iterable<String> phoneNumbers,
    Iterable<String> userNumbers, {
    bool Function(String number)? canSend,
  }) {
    final own = phoneNumbers.where(userNumbers.contains);
    if (canSend == null) return own.firstOrNull;
    return own.where(canSend).firstOrNull ?? own.firstOrNull;
  }

  /// The key a set of numbers is stored and found by: sorted, so that the same
  /// set always gives the same key, the way the core keeps it.
  static String numbersKey(Iterable<String> numbers) => (numbers.toSet().toList()..sort()).join(',');

  static List<String> numbersFromKey(String key) => key.isEmpty ? const [] : key.split(',');

  @override
  List<Object?> get props => [id, phoneNumbers, readOnly, createdAt, updatedAt];

  @override
  bool get stringify => true;
}
