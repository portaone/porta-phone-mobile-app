import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:stream_transform/stream_transform.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

part 'conversations_search_state.dart';

/// What the user searches the conversations for, one search for every tab:
/// the query, taken once typing pauses, and what the contacts let it find.
/// Each list narrows by it with its own rule.
class ConversationsSearchCubit extends Cubit<ConversationsSearchState> {
  ConversationsSearchCubit(this._contactsRepository, {Duration debounceDuration = const Duration(milliseconds: 100)})
    : super(ConversationsSearchState.none) {
    _typedSub = _typed.stream.debounce(debounceDuration).listen(_onQuery);
  }

  final ContactsRepository _contactsRepository;

  final _typed = StreamController<String>();
  late final StreamSubscription _typedSub;
  StreamSubscription? _contactsSub;

  void update(String value) => _typed.add(value);

  /// The contacts are watched only while there is a query to match them with:
  /// with none, every list shows everything and reads nothing of them.
  void _onQuery(String query) {
    if (query.isEmpty) {
      _contactsSub?.cancel();
      _contactsSub = null;
      emit(ConversationsSearchState.none);
    } else {
      emit(state.withQuery(query));
      _contactsSub ??= _contactsRepository
          .watchContactsWithPhones()
          .map((contacts) => ConversationsSearchState.none.withContacts(contacts))
          .distinct(
            (a, b) =>
                mapEquals(a.contactTextByUser, b.contactTextByUser) &&
                mapEquals(a.contactNamesByNumber, b.contactNamesByNumber),
          )
          .listen((contacts) {
            if (!isClosed) emit(contacts.withQuery(state.query));
          });
    }
  }

  @override
  Future<void> close() async {
    await _contactsSub?.cancel();
    await _typedSub.cancel();
    await _typed.close();
    return super.close();
  }
}
