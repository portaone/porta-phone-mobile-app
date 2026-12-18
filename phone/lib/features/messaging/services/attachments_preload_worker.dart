import 'dart:async';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

final _logger = Logger('AttachmentsPreloadWorker');

/// Keeps what the device holds of the files of stored messages in step with
/// the messages, by the events of their repositories - chats, SMS and groups:
/// the thumbnail of an attachment that arrives is fetched at once - and for
/// a small picture that has none, the picture itself, which its tile then
/// draws - so a conversation opens with its pictures in place, and the files
/// of attachments that are gone are removed.
class AttachmentsPreloadWorker {
  AttachmentsPreloadWorker(this._chatsRepository, this._smsRepository, this._groupMmsRepository, this._attachments);

  final ChatsRepository _chatsRepository;
  final SmsRepository _smsRepository;
  final GroupMmsRepository _groupMmsRepository;
  final AttachmentsRepository _attachments;

  final List<StreamSubscription<Object>> _events = [];

  void init() {
    _events.add(
      _chatsRepository.eventBus.listen((event) {
        switch (event) {
          case ChatMessageUpdate(:final message):
            _fetchThumbnails(message.attachments);
          case ChatAttachmentsRemove(:final attachmentIds):
            unawaited(_attachments.remove(attachmentIds));
          default:
        }
      }),
    );
    _events.add(
      _smsRepository.eventBus.listen((event) {
        switch (event) {
          case SmsMessageUpdate(:final message):
            _fetchThumbnails(message.attachments);
          case SmsAttachmentsRemove(:final attachmentIds):
            unawaited(_attachments.remove(attachmentIds));
          default:
        }
      }),
    );
    _events.add(
      _groupMmsRepository.eventBus.listen((event) {
        switch (event) {
          case GroupMmsMessageUpdate(:final message):
            _fetchThumbnails(message.attachments);
          case GroupMmsAttachmentsRemove(:final attachmentIds):
            unawaited(_attachments.remove(attachmentIds));
          default:
        }
      }),
    );
  }

  void dispose() {
    for (final events in _events) {
      events.cancel();
    }
    _events.clear();
  }

  void _fetchThumbnails(List<MessageAttachment> attachments) {
    for (final attachment in attachments) {
      if (attachment.status != AttachmentStatus.ready) continue;
      // What is not fetched now is fetched when its tile is shown.
      if (attachment.hasThumbnail) {
        if (_attachments.thumbnail(attachment.id) == null) _ahead(_attachments.fetchThumbnail(attachment.id));
      } else if (attachment.showsOwnFileInTile) {
        if (_attachments.file(attachment.id) == null) _ahead(_attachments.fetchFile(attachment.id));
      }
    }
  }

  void _ahead(Future<Object> fetch) {
    unawaited(
      fetch.then<void>(
        (_) {},
        onError: (Object e) {
          _logger.fine('A file was not fetched ahead: $e');
        },
      ),
    );
  }
}
