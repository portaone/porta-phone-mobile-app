part of 'conversation_media_cubit.dart';

/// Where the first page of a tab stands.
enum ConversationMediaStatus { loading, ready, error }

/// What one tab has loaded of the attachments of the conversation.
@freezed
class ConversationMediaPage with _$ConversationMediaPage {
  const ConversationMediaPage({
    this.status = ConversationMediaStatus.loading,
    this.items = const [],
    this.fetchingMore = false,
    this.moreFailed = false,
    this.endReached = false,
  });

  final ConversationMediaStatus status;

  /// Newest message first, the attachments of one message in their order.
  final List<ConversationAttachment> items;

  /// A next page is on its way.
  final bool fetchingMore;

  /// The last next page was not read; the list stays and offers a retry at
  /// its end.
  final bool moreFailed;

  /// The core has nothing older.
  final bool endReached;
}

/// The two tabs of the media of a conversation, each loaded on its own.
@freezed
class ConversationMediaState with _$ConversationMediaState {
  const ConversationMediaState({
    this.media = const ConversationMediaPage(),
    this.files = const ConversationMediaPage(),
  });

  final ConversationMediaPage media;
  final ConversationMediaPage files;

  ConversationMediaPage of(ConversationAttachmentsTab tab) => switch (tab) {
    ConversationAttachmentsTab.media => media,
    ConversationAttachmentsTab.files => files,
  };

  ConversationMediaState withPage(ConversationAttachmentsTab tab, ConversationMediaPage page) => switch (tab) {
    ConversationAttachmentsTab.media => copyWith(media: page),
    ConversationAttachmentsTab.files => copyWith(files: page),
  };
}
