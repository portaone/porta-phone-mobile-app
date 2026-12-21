import 'package:equatable/equatable.dart';

import 'attachments_info.dart';

/// What the core says about chats (`core.messaging.chat`).
///
/// A core that reports nothing reads as [none]: no attachments in chats.
class ChatMessagingInfo with Equatable {
  const ChatMessagingInfo({this.attachments});

  static const none = ChatMessagingInfo();

  /// What a chat message may carry; null when chats carry no files: the
  /// instance has no file store, or the core predates attachments.
  final AttachmentsInfo? attachments;

  @override
  List<Object?> get props => [attachments];

  @override
  bool get stringify => true;
}
