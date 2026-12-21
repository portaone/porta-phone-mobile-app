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
  SmsConversationsCubit(
    SmsRepository smsRepository,
    SmsOutboxRepository smsOutboxRepository,
    ConversationOutboxRepository conversationOutboxRepository,
  ) : super(SmsConversationsState()) {
    // The first state is built once every source has given its first list. A
    // conversation the user deleted is out of the list from that moment, while
    // the core is still to be told.
    _sourcesSub = smsRepository
        .watchConversationsWithLastMessages()
        .combineLatest(conversationOutboxRepository.watchActions(), (conversations, going) {
          final goingSms = going.idsOf(ConversationKind.sms);
          return state.copyWith(
            conversations: [
              for (final (c, m) in conversations)
                if (!goingSms.contains(c.id)) SmsListConversation(c, m),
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
  }

  late final StreamSubscription _sourcesSub;
  late final StreamSubscription _smsOutboxSub;

  @override
  Future<void> close() async {
    await _sourcesSub.cancel();
    await _smsOutboxSub.cancel();
    return super.close();
  }
}
