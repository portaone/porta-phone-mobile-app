import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/models/models.dart';

part 'conversation_media_state.dart';

part 'conversation_media_cubit.freezed.dart';

final _logger = Logger('ConversationMediaCubit');

/// The attachments of one conversation, read from the core page by page for
/// the two tabs of its media screen. Nothing of it is stored: the screen
/// shows what the core gives, and without the core it says so.
class ConversationMediaCubit extends Cubit<ConversationMediaState> {
  ConversationMediaCubit(this._client, {required this.kind, required this.conversationId, this.pageSize = 60})
    : super(const ConversationMediaState()) {
    for (final tab in ConversationAttachmentsTab.values) {
      unawaited(_loadFirst(tab));
    }
  }

  final PhoenixSocket _client;
  final ConversationKind kind;
  final int conversationId;

  /// Attachments asked for at a time; the core takes at most 100.
  final int pageSize;

  /// Reads the first page of [tab] again after it failed, or the next page
  /// after that failed.
  Future<void> retry(ConversationAttachmentsTab tab) async {
    final page = state.of(tab);
    if (page.status == ConversationMediaStatus.error) return _loadFirst(tab);
    if (page.moreFailed) return fetchMore(tab);
  }

  /// Reads the page of [tab] older than what it holds, once its first page is
  /// in and while the core has more.
  Future<void> fetchMore(ConversationAttachmentsTab tab) async {
    final page = state.of(tab);
    if (page.status != ConversationMediaStatus.ready || page.fetchingMore || page.endReached) return;
    if (page.items.isEmpty) return;

    emit(state.withTab(tab, page.copyWith(fetchingMore: true, moreFailed: false)));
    try {
      final fetched = await _read(tab, createdBefore: page.items.last.createdAt);
      if (isClosed) return;
      final current = state.of(tab);
      emit(
        state.withTab(
          tab,
          current.copyWith(
            items: [...current.items, ...fetched],
            fetchingMore: false,
            endReached: fetched.length < pageSize,
          ),
        ),
      );
    } catch (e, s) {
      _logger.warning('Loading more of the ${tab.name} tab of ${kind.name} $conversationId failed', e, s);
      if (isClosed) return;
      emit(state.withTab(tab, state.of(tab).copyWith(fetchingMore: false, moreFailed: true)));
    }
  }

  Future<void> _loadFirst(ConversationAttachmentsTab tab) async {
    emit(state.withTab(tab, const ConversationMediaTabState()));
    try {
      final fetched = await _read(tab);
      if (isClosed) return;
      emit(
        state.withTab(
          tab,
          ConversationMediaTabState(
            status: ConversationMediaStatus.ready,
            items: fetched,
            endReached: fetched.length < pageSize,
          ),
        ),
      );
    } catch (e, s) {
      _logger.warning('Loading the ${tab.name} tab of ${kind.name} $conversationId failed', e, s);
      if (isClosed) return;
      emit(state.withTab(tab, const ConversationMediaTabState(status: ConversationMediaStatus.error)));
    }
  }

  Future<List<ConversationAttachment>> _read(ConversationAttachmentsTab tab, {DateTime? createdBefore}) {
    final channel = switch (kind) {
      ConversationKind.chat => _client.getChatChannel(conversationId),
      ConversationKind.sms => _client.getSmsConversationChannel(conversationId),
      ConversationKind.groupMms => _client.getGroupMmsChannel(conversationId),
    };
    // The channel of every conversation is joined by its sync worker while
    // the socket is up; without it the core cannot be asked, which is an
    // error to show, not an empty list.
    if (channel == null || channel.state != PhoenixChannelState.joined) {
      throw StateError('The channel of $kind $conversationId is not joined');
    }
    return switch (kind) {
      ConversationKind.chat => channel.chatAttachmentHistory(tab.kinds, pageSize, createdBefore: createdBefore),
      ConversationKind.sms => channel.smsAttachmentHistory(tab.kinds, pageSize, createdBefore: createdBefore),
      ConversationKind.groupMms => channel.groupMmsAttachmentHistory(tab.kinds, pageSize, createdBefore: createdBefore),
    };
  }
}
