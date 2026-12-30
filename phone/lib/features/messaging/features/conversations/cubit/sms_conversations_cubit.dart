import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:stream_transform/stream_transform.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'conversations_search_cubit.dart';
import '../../../models/models.dart';

part 'sms_conversations_state.dart';

part 'sms_conversations_cubit.freezed.dart';

/// The SMS tab's list. It only puts what its sources give into the state;
/// what the tab shows, sorted, the state derives, for the query of
/// [ConversationsSearchCubit].
class SmsConversationsCubit extends Cubit<SmsConversationsState> {
  /// Groups come from their tables, which hold none where the core offers
  /// none: [MessagingBloc] empties them there.
  SmsConversationsCubit(
    SmsRepository smsRepository,
    GroupMmsRepository groupMmsRepository,
    SmsOutboxRepository smsOutboxRepository,
    GroupMmsOutboxRepository groupMmsOutboxRepository,
    ConversationOutboxRepository conversationOutboxRepository,
  ) : super(SmsConversationsState()) {
    // The first state is built once every source has given its first list. A
    // conversation the user deleted is out of the list from that moment, while
    // the core is still to be told.
    _sourcesSub = smsRepository
        .watchConversationsWithLastMessages()
        .combineLatest(
          groupMmsRepository.watchConversationsWithLastMessages(),
          (conversations, groups) => (conversations: conversations, groups: groups),
        )
        .combineLatest(conversationOutboxRepository.watchActions(), (lists, going) {
          final goingSms = going.idsOf(ConversationKind.sms);
          final goingGroups = going.idsOf(ConversationKind.groupMms);
          return state.copyWith(
            conversations: [
              for (final (c, m) in lists.conversations)
                if (!goingSms.contains(c.id)) SmsListConversation(c, m),
            ]..sort(SmsListItem.byActivity),
            groups: [
              for (final (c, m) in lists.groups)
                if (!goingGroups.contains(c.id)) SmsListGroup(c, m),
            ]..sort(SmsListItem.byActivity),
            initialising: false,
          );
        })
        .listen(emit);

    // The unsent first messages come on top once they arrive; the list does
    // not wait for them.
    _smsOutboxSub = smsOutboxRepository.watchOutboxMessages().listen(
      (outbox) => emit(state.copyWith(smsOutbox: outbox)),
    );
    _groupOutboxSub = groupMmsOutboxRepository.watchOutboxMessages().listen(
      (outbox) => emit(state.copyWith(groupOutbox: outbox)),
    );
  }

  late final StreamSubscription _sourcesSub;
  late final StreamSubscription _smsOutboxSub;
  late final StreamSubscription _groupOutboxSub;

  @override
  Future<void> close() async {
    await _sourcesSub.cancel();
    await _smsOutboxSub.cancel();
    await _groupOutboxSub.cancel();
    return super.close();
  }
}
