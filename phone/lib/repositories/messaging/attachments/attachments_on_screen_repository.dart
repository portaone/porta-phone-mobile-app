import 'dart:async';

import 'package:webtrit_phone/models/models.dart';

/// What of the messages is on screen now ([AttachmentsOnScreen]), as state:
/// the widgets that show an attachment's tile or a conversation's row tell
/// it when they are built and when they go, and whoever decides what to
/// fetch ahead reads it and listens to its changes. A late listener gets the
/// current state first, so nothing is missed.
///
/// Counted per key: two widgets may show one attachment at once (a tile in a
/// conversation and in its media), and it leaves the state when the last of
/// them goes.
abstract class AttachmentsOnScreenRepository {
  const AttachmentsOnScreenRepository();

  AttachmentsOnScreen getState();

  Stream<AttachmentsOnScreen> stateUpdates();

  Stream<AttachmentsOnScreen> getStateAndListen();

  /// A tile of [attachment] is built.
  void showAttachment(AttachmentOnScreen attachment);

  /// A tile of the attachment [id] went.
  void hideAttachment(String id);

  /// A row of [conversation] is built.
  void showConversation(ConversationOnScreen conversation);

  /// A row of [conversation] went.
  void hideConversation(ConversationOnScreen conversation);
}

class AttachmentsOnScreenRepositoryInMemoryImpl extends AttachmentsOnScreenRepository {
  AttachmentsOnScreenRepositoryInMemoryImpl();

  AttachmentsOnScreen _state = AttachmentsOnScreen.empty;
  final _updates = StreamController<AttachmentsOnScreen>.broadcast();
  final _attachmentCounts = <String, int>{};
  final _conversationCounts = <ConversationOnScreen, int>{};

  @override
  AttachmentsOnScreen getState() => _state;

  @override
  Stream<AttachmentsOnScreen> stateUpdates() => _updates.stream;

  @override
  Stream<AttachmentsOnScreen> getStateAndListen() async* {
    yield _state;
    yield* _updates.stream;
  }

  @override
  void showAttachment(AttachmentOnScreen attachment) {
    final id = attachment.id;
    _attachmentCounts.update(id, (count) => count + 1, ifAbsent: () => 1);
    // The latest of what the tiles show: an update of the message may have
    // made the attachment ready.
    if (_state.attachments[id] == attachment) return;
    _set(
      AttachmentsOnScreen(attachments: {..._state.attachments, id: attachment}, conversations: _state.conversations),
    );
  }

  @override
  void hideAttachment(String id) {
    final count = (_attachmentCounts[id] ?? 0) - 1;
    if (count > 0) {
      _attachmentCounts[id] = count;
      return;
    }
    _attachmentCounts.remove(id);
    if (!_state.attachments.containsKey(id)) return;
    _set(AttachmentsOnScreen(attachments: {..._state.attachments}..remove(id), conversations: _state.conversations));
  }

  @override
  void showConversation(ConversationOnScreen conversation) {
    _conversationCounts.update(conversation, (count) => count + 1, ifAbsent: () => 1);
    if (_state.conversations.contains(conversation)) return;
    _set(AttachmentsOnScreen(attachments: _state.attachments, conversations: {..._state.conversations, conversation}));
  }

  @override
  void hideConversation(ConversationOnScreen conversation) {
    final count = (_conversationCounts[conversation] ?? 0) - 1;
    if (count > 0) {
      _conversationCounts[conversation] = count;
      return;
    }
    _conversationCounts.remove(conversation);
    if (!_state.conversations.contains(conversation)) return;
    _set(
      AttachmentsOnScreen(
        attachments: _state.attachments,
        conversations: {..._state.conversations}..remove(conversation),
      ),
    );
  }

  void _set(AttachmentsOnScreen state) {
    _state = state;
    _updates.add(state);
  }
}
