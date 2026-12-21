import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/extensions/sending_status.dart';
import 'package:webtrit_phone/features/messaging/extensions/theme.dart';
import 'package:webtrit_phone/features/messaging/models/outbox_attempts.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/messaging/messaging.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The mark of where one of the user's own messages stands, as an empty node
/// of the bubble's whose id is that state: a flow on the device waits for a
/// message to go out or to fail by it, without reading a translation. The
/// words of a failed mark stay beside it and are read out with the bubble.
/// One for chat, SMS and group bubbles.
class MessageStateMark extends StatelessWidget {
  const MessageStateMark({required this.identifier, required this.child, super.key});

  final String identifier;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey(identifier),
      container: true,
      identifier: identifier,
      child: ExcludeSemantics(child: child),
    );
  }
}

/// Why a message did not get there, in words the user can act on; null where
/// there is nothing to add to the mark. A message that did not leave is
/// worded only for the codes a user can do something about: the core's
/// ([OutboxAttempts.refusedCodes]) and the device's own, about its files.
/// A number that cannot get a message is worded by the [kind] of conversation,
/// since the provider reports a landline the same way for both.
String? sendingFailureText(AppLocalizations l10n, SendingFailure? failure, {required ConversationKind kind}) {
  return switch (failure) {
    null => null,
    NotSent(:final code) => switch (code) {
      'group_mms_toll_free' => l10n.messaging_MessageView_notSentGroupMmsTollFree,
      'sms_toll_free' => l10n.messaging_MessageView_notSentSmsTollFree,
      'group_mms_too_large' => l10n.messaging_MessageListView_groupMmsReadOnly,
      'group_mms_not_supported' => l10n.messaging_MessageView_notSentGroupMmsNotSupported,
      kAttachmentFailedCode => l10n.messaging_MessageView_notSentAttachmentFailed,
      kAttachmentNotFoundCode => l10n.messaging_MessageView_notSentAttachmentGone,
      OutboxAttachment.pendingUploadsFailure => l10n.messaging_MessageView_notSentPendingUploadsTooLarge,
      // Refusals of the files of a message that an Edit can put right.
      kFilesTooLargeCode => l10n.messaging_MessageView_notSentMmsMediaTooLarge,
      'mms_not_supported' => l10n.messaging_MessageView_notSentMmsNotSupported,
      'too_many_attachments' => l10n.messaging_MessageView_notSentTooManyAttachments,
      'attachment_kind_not_allowed' => l10n.messaging_MessageView_notSentAttachmentKindNotAllowed,
      'attachment_too_large' => l10n.messaging_MessageView_notSentAttachmentTooLarge,
      _ => null,
    },
    DeliveryFailure(:final reason) => switch (reason) {
      DeliveryFailureReason.cannotReceive =>
        kind == ConversationKind.groupMms
            ? l10n.messaging_MessageView_failureCannotReceiveGroup
            : l10n.messaging_MessageView_failureCannotReceiveSms,
      DeliveryFailureReason.optedOut => l10n.messaging_MessageView_failureOptedOut,
      DeliveryFailureReason.blocked => l10n.messaging_MessageView_failureBlocked,
      DeliveryFailureReason.senderNotAllowed => l10n.messaging_MessageView_failureSenderNotAllowed,
    },
  };
}

/// The mark of the user's own message that the server sent but the provider
/// or the carrier did not deliver, in the error colour: unlike "Not sent", the
/// message did reach the server. [text] says how it went ("not delivered",
/// "Not delivered to 2").
class NotDeliveredMark extends StatelessWidget {
  const NotDeliveredMark({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline, color: error, size: 12),
        const SizedBox(width: 2),
        Text(text, style: theme.subContentStyle.copyWith(color: error)),
      ],
    );
  }
}

/// Where one of the user's own messages stands, in its bubble's status row:
/// the spinner while it waits on the device, "Not sent" when it never reached
/// the server, "not delivered" in the error colour when the provider or the
/// carrier did not deliver it, else the status in the bubble's quiet style.
/// One for chat, SMS and group bubbles; [label] replaces the words of a
/// not-delivered mark, such as how many recipients it missed.
class MessageSendingMark extends StatelessWidget {
  const MessageSendingMark({required this.status, this.label, super.key});

  final SendingStatus status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return switch (status) {
      SendingStatus.pending => MessageStateMark(
        identifier: chatMessageStatePendingId,
        child: CircularProgressTemplate(color: colorScheme.onSurface, size: 12, width: 1),
      ),
      SendingStatus.notSent => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MessageStateMark(
              identifier: chatMessageStateFailedId,
              child: Icon(Icons.error_outline, color: colorScheme.error, size: 12),
            ),
            const SizedBox(width: 2),
            Text(status.nameL10n(context), style: theme.subContentStyle.copyWith(color: colorScheme.error)),
          ],
        ),
      ),
      SendingStatus.notDelivered => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: NotDeliveredMark(text: label ?? status.nameL10n(context)),
      ),
      SendingStatus.waiting || SendingStatus.sent || SendingStatus.delivered => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Text(status.nameL10n(context), style: theme.subContentStyle),
      ),
    };
  }
}

/// Why one of the user's own messages stopped, under its bubble, in the error
/// colour; nothing when there is nothing to add. See [sendingFailureText].
class MessageSendingReason extends StatelessWidget {
  const MessageSendingReason({required this.failure, required this.kind, super.key});

  final SendingFailure? failure;
  final ConversationKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = sendingFailureText(context.l10n, failure, kind: kind);
    if (text == null) return const SizedBox.shrink();
    return Text(text, style: theme.subContentStyle.copyWith(color: theme.colorScheme.error));
  }
}
