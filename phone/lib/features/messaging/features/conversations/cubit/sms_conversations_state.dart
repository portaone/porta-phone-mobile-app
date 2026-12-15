part of 'sms_conversations_cubit.dart';

@freezed
class SmsConversationsState with DiagnosticableTreeMixin, _$SmsConversationsState {
  // Not const: the lists the view reads are worked out once per state, below.
  SmsConversationsState({
    this.conversations = const [],
    this.groups = const [],
    this.smsOutbox = const [],
    this.groupOutbox = const [],
    this.initialising = true,
  });

  /// The one-to-one conversations, newest first.
  final List<SmsListConversation> conversations;

  /// Every stored group, newest first; one without a message is a group the
  /// user cleared and nobody has written to since.
  final List<SmsListGroup> groups;

  /// SMS and group messages not sent yet.
  final List<SmsOutboxMessageEntry> smsOutbox;
  final List<GroupMmsOutboxMessageEntry> groupOutbox;

  /// Until every source has given its first list.
  final bool initialising;

  /// [conversations] the [search] finds; what the watch lists.
  List<SmsListConversation> conversationsMatching(ConversationsSearchState search) => search.isEmpty
      ? conversations
      : conversations.where((e) => search.findsByNumbers(e.phoneNumbers, e.lastText)).toList();

  /// What the tab lists under the drafts: the conversations and the groups with
  /// a message to show that the search finds, together, newest first.
  List<SmsListItem> itemsMatching(ConversationsSearchState search) =>
      search.isEmpty ? _items : _items.where((e) => search.findsByNumbers(e.phoneNumbers, e.lastText)).toList();

  /// The first messages to numbers with no conversation yet - or, for a group,
  /// none listed - that the [search] finds, one per set of numbers, SMS then
  /// groups: they wait on top. A message whose conversation is listed is in
  /// that conversation instead.
  List<SmsListDraft> draftsMatching(ConversationsSearchState search) =>
      search.isEmpty ? _drafts : _drafts.where((e) => search.findsByNumbers(e.phoneNumbers, e.content)).toList();

  /// [itemsMatching] before the search, sorted once per state rather than on
  /// every query.
  late final List<SmsListItem> _items = [...conversations, ...groups.where((e) => e.lastMessage != null)]
    ..sort(SmsListItem.byActivity);

  /// [draftsMatching] before the search.
  late final List<SmsListDraft> _drafts = () {
    final storedSms = {
      for (final e in conversations) _pairKey(e.conversation.firstPhoneNumber, e.conversation.secondPhoneNumber),
    };
    // Only a group with a message to show is listed: an unsent message to one
    // the user cleared - stored, with nothing left in it - is a draft too, or
    // it would be nowhere in the tab.
    final listedGroups = {
      for (final e in groups)
        if (e.lastMessage != null) GroupMmsConversation.numbersKey(e.conversation.phoneNumbers),
    };
    final sms = <String, SmsListDraft>{};
    for (final entry in smsOutbox) {
      final key = _pairKey(entry.fromPhoneNumber, entry.toPhoneNumber);
      if (entry.conversationId == null && !storedSms.contains(key)) sms.putIfAbsent(key, () => SmsListSmsDraft(entry));
    }
    final group = <String, SmsListDraft>{};
    for (final entry in groupOutbox) {
      final key = GroupMmsConversation.numbersKey(entry.phoneNumbers);
      if (!listedGroups.contains(key)) {
        group.putIfAbsent(key, () => SmsListGroupDraft(entry));
      }
    }
    return [...sms.values, ...group.values];
  }();

  static String _pairKey(String a, String b) => a.compareTo(b) < 0 ? '$a,$b' : '$b,$a';
}
