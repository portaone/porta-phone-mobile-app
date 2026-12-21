import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/models/outbox_attempts.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

/// The outbox of one kind of conversation: what the user wrote or did while
/// it could not be sent, sent once it can be.
///
/// The base holds what is the same for chats, SMS and group MMS: the loop over
/// the outbox with its pause and its stop, the report of a pass that throws,
/// and [step], the sending of one entry by the rule of [OutboxAttempts]. A
/// kind gives what is its own: where its entries are stored, the channel an
/// entry goes on, the send and the storing of its answer, and the queues it
/// has besides messages (edits, deletes, read cursors).
///
/// [E] is the kind's outbox message, [A] what the core answers a sent one with.
abstract class MessageOutboxWorker<E extends ThreadOutboxEntry, A> {
  MessageOutboxWorker(
    this.client, {
    required this.name,
    this.attempts = const OutboxAttempts(),
    this.attachmentsOutbox,
    Duration pause = const Duration(seconds: 1),
  }) : _pause = pause,
       logger = Logger(name);

  @protected
  final PhoenixSocket client;

  /// The name of the kind's worker, under which it logs and reports.
  @protected
  final String name;

  @protected
  final OutboxAttempts attempts;

  @protected
  final Logger logger;

  /// The files of unsent messages, which become the sender's own copies once
  /// a message is sent; null for a kind whose messages carry none.
  @protected
  final AttachmentsOutboxRepository? attachmentsOutbox;

  /// The wait between two passes over the outbox.
  final Duration _pause;

  bool _disposed = false;

  /// Starts the passes over the outbox: the messages first, then the kind's
  /// further queues, with [_pause] between two passes, until [dispose].
  void init() {
    logger.fine('Initialising...');

    Future.doWhile(() async {
      if (_disposed) return false;

      // A pass that throws must not end the loop: the outbox would stop for
      // the rest of the session with nothing to say so.
      try {
        final messages = await outboxMessages();
        await Future.forEach(messages, _processNewMessage);
        await processFurtherQueues();
      } catch (e, s) {
        reportError(e, s, 'pass');
      }

      await Future<void>.delayed(_pause);
      return true;
    });
  }

  void dispose() {
    logger.fine('Disposing...');
    _disposed = true;
  }

  /// The messages of the outbox, in the order they are to be sent.
  @protected
  Future<List<E>> outboxMessages();

  /// The channel [entry] goes on, or null while it has none yet. The first
  /// message to someone new goes on the user channel, later ones on the
  /// channel of the conversation it made.
  @protected
  Future<PhoenixChannel?> messageChannel(E entry);

  /// Sends [entry] on [channel] and gives the core's answer: the stored
  /// message, with the conversation it made when it was the first to someone.
  @protected
  Future<A> sendMessage(PhoenixChannel channel, E entry);

  /// Stores what the core answered a sent message with.
  @protected
  Future<void> storeSent(A answer);

  /// Takes [entry] out of the outbox.
  @protected
  Future<Object?> removeMessage(E entry);

  /// Counts a failed send of [entry] and leaves it for the next pass.
  @protected
  Future<Object?> countMessageFailure(E entry);

  /// Ends the sending of [entry]: it is kept as failed for the user, with
  /// [refusalCode] when the core refused it for what it is.
  @protected
  Future<Object?> failMessage(E entry, String? refusalCode);

  /// Takes the uploads of [entry] back to be made again: the core no longer
  /// has them. Answers how many there were; none for a kind whose messages
  /// carry no files.
  @protected
  Future<int> forgetUploads(E entry) async => 0;

  /// The queues the kind has besides messages, each entry through [step].
  @protected
  Future<void> processFurtherQueues();

  /// Why a message whose file failed for good is given up on: said apart when
  /// the file did not fit, which taking files off puts right, and when the
  /// core took no more uploads for now, which sending again later does.
  String _filesFailureCode(E entry) {
    if (entry.filesTooLarge) return kFilesTooLargeCode;
    if (entry.filesOverPendingUploads) return OutboxAttachment.pendingUploadsFailure;
    return kAttachmentFailedCode;
  }

  Future<void> _processNewMessage(E entry) async {
    // Left for the user to send again or discard; the worker does not send it again.
    if (entry.isFailed) return;

    // What its files are up to is read from the entry alone; the files
    // worker brings them to the core on its own. A file that failed for good
    // fails the message, once no stage runs on the others any more: it cannot
    // go as the user made it - said apart when the file did not fit, which
    // taking files off puts right. Until every file is on the core it waits,
    // and a text, which has none, waits for nobody.
    if (entry.filesFailed) {
      if (!entry.filesInWork) {
        await failMessage(entry, _filesFailureCode(entry));
      }
      return;
    }
    if (!entry.filesReady) return;

    await step(
      context: '_processNewMessage',
      what: 'new message',
      failedBefore: entry.sendAttempts,
      channel: () => messageChannel(entry),
      send: (channel) => _sendAndSettle(channel, entry),
      retryLater: () => countMessageFailure(entry),
      // A refusal - the core refused the message itself and stored nothing -
      // keeps its code, which the bubble shows.
      giveUp: (error) => failMessage(entry, attempts.refusalCode(error)),
    );
  }

  /// Once the core took [entry], the entry is done whatever happens to storing
  /// the answer: sent again, it would be answered with the same stored message
  /// and, if the store went on failing, end as a failed message the other side
  /// has long had. Storing fails when the conversation went from this device
  /// meanwhile (removed by a sync) - the message is on the core then, and the
  /// next sync brings it.
  Future<void> _sendAndSettle(PhoenixChannel channel, E entry) async {
    final A answer;
    try {
      answer = await sendMessage(channel, entry);
    } on MessagingSocketException catch (e) {
      if (e.code != kAttachmentNotFoundCode) rethrow;
      // The uploads were removed for waiting too long: they go again, and the
      // send is counted as failed like any other.
      if (await forgetUploads(entry) > 0) rethrow;
      // It has no file of its own to send again: what it passes on is gone,
      // or is not the user's to read any more. Sending again changes nothing.
      await failMessage(entry, kAttachmentNotFoundCode);
      return;
    }
    // The files that were sent are the sender's own copies of the attachments.
    // They go into the cache before the message is stored: whoever is told of
    // the stored message then finds them there and downloads nothing.
    try {
      await attachmentsOutbox?.handOverSent(entry.attachments);
    } catch (e, s) {
      logger.warning('The files of the sent message ${entry.idKey} were not kept, a download brings them', e, s);
    }
    try {
      await storeSent(answer);
    } catch (e, s) {
      logger.warning('Sent message ${entry.idKey} could not be stored, the sync brings it', e, s);
    }
    await removeMessage(entry);
    logger.fine('Processed new message: ${entry.idKey}');
  }

  /// Sends one entry of any queue. Nothing is sent, and no attempt is spent,
  /// while the entry has no channel or its channel is not joined. A send that
  /// fails goes by [attempts]: one the connection took away changes nothing;
  /// otherwise [retryLater] counts the failure and leaves the entry for the
  /// next pass, or [giveUp] ends its sending and a give-up after the attempts,
  /// not a refusal, is reported under [context].
  ///
  /// [retryLater] and [giveUp] write only the count and the state of an entry
  /// still in the outbox: one removed while its send was out stays removed.
  ///
  /// What giving up means is the caller's. A message, an edit and a delete are
  /// the user's own words and acts, so they are kept and shown as failed; a
  /// read cursor is dropped, since the next message read moves it further
  /// anyway and nobody waits for it.
  @protected
  Future<void> step({
    required String context,
    required String what,
    required int failedBefore,
    required FutureOr<PhoenixChannel?> Function() channel,
    required Future<void> Function(PhoenixChannel channel) send,
    required Future<Object?> Function() retryLater,
    required Future<Object?> Function(Object error) giveUp,
  }) async {
    try {
      final joined = await channel();
      if (joined == null || joined.state != PhoenixChannelState.joined) return;

      await send(joined);
    } catch (e, s) {
      logger.warning('Error processing $what, attempt: $failedBefore', e, s);
      await attempts.afterFailure(
        failedBefore,
        e,
        retryLater: retryLater,
        giveUp: () => giveUp(e),
        reportGiveUp: () => reportError(e, s, '$context.afterAttemptsExceeded'),
      );
    }
  }

  @protected
  void reportError(Object error, StackTrace stack, String context) {
    logger.severe('[$context] An error occurred: $error', error, stack);
    CrashlyticsUtils.recordError(error, stack: stack, reason: '$name: $context');
  }
}
