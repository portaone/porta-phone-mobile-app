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
  /// user holds none of them any more.
  String? userNumber(Iterable<String> userNumbers) {
    for (final number in phoneNumbers) {
      if (userNumbers.contains(number)) return number;
    }
    return null;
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
