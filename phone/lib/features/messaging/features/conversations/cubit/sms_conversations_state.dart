part of 'sms_conversations_cubit.dart';

@freezed
class SmsConversationsState with DiagnosticableTreeMixin, _$SmsConversationsState {
  // Not const: the lists the view reads are worked out once per state, below.
  SmsConversationsState({this.conversations = const [], this.smsOutbox = const [], this.initialising = true});

  /// The one-to-one conversations, newest first.
  final List<SmsListConversation> conversations;

  /// SMS messages not sent yet.
  final List<SmsOutboxMessageEntry> smsOutbox;

  /// Until every source has given its first list.
  final bool initialising;

  /// [conversations] the [search] finds; what the watch lists.
  List<SmsListConversation> conversationsMatching(ConversationsSearchState search) => search.isEmpty
      ? conversations
      : conversations.where((e) => search.findsByNumbers(e.phoneNumbers, e.lastText)).toList();

  /// What the tab lists under the drafts: the conversations that the search
  /// finds, newest first.
  List<SmsListItem> itemsMatching(ConversationsSearchState search) =>
      search.isEmpty ? _items : _items.where((e) => search.findsByNumbers(e.phoneNumbers, e.lastText)).toList();

  /// The first messages to numbers with no conversation yet that the [search]
  /// finds, one per pair of numbers: they wait on top. A message whose
  /// conversation is listed is in that conversation instead.
  List<SmsListDraft> draftsMatching(ConversationsSearchState search) =>
      search.isEmpty ? _drafts : _drafts.where((e) => search.findsByNumbers(e.phoneNumbers, e.content)).toList();

  /// [itemsMatching] before the search, sorted once per state rather than on
  /// every query.
  late final List<SmsListItem> _items = [...conversations]..sort(SmsListItem.byActivity);

  /// [draftsMatching] before the search.
  late final List<SmsListDraft> _drafts = () {
    final storedSms = {
      for (final e in conversations) _pairKey(e.conversation.firstPhoneNumber, e.conversation.secondPhoneNumber),
    };
    final sms = <String, SmsListDraft>{};
    for (final entry in smsOutbox) {
      final key = _pairKey(entry.fromPhoneNumber, entry.toPhoneNumber);
      if (entry.conversationId == null && !storedSms.contains(key)) sms.putIfAbsent(key, () => SmsListSmsDraft(entry));
    }
    return sms.values.toList();
  }();

  static String _pairKey(String a, String b) => a.compareTo(b) < 0 ? '$a,$b' : '$b,$a';
}
