/// The codes a message not sent is kept failed under: the core's refusals,
/// as it names them, and the device's own words for what it found itself.
/// Each is named here once; what follows from a code - no more tries, no
/// Retry - is said by the sets at the end.
library;

// The core's refusals of a message, an edit, a delete or a read cursor.

const kForbiddenCode = 'forbidden';
const kMessageNotFoundCode = 'message_not_found';
const kChatNotFoundCode = 'chat_not_found';
const kSmsConversationNotFoundCode = 'sms_conversation_not_found';
const kSmsMessageNotFoundCode = 'sms_message_not_found';
const kGroupMmsConversationNotFoundCode = 'group_mms_conversation_not_found';
const kGroupMmsMessageNotFoundCode = 'group_mms_message_not_found';
const kGroupMmsNotSupportedCode = 'group_mms_not_supported';
const kGroupMmsTollFreeCode = 'group_mms_toll_free';
const kGroupMmsTooSmallCode = 'group_mms_too_small';
const kGroupMmsTooLargeCode = 'group_mms_too_large';
const kSmsTollFreeCode = 'sms_toll_free';
const kInvalidPhoneNumberCode = 'invalid_phone_number';
const kEmptyContentCode = 'empty_content';
const kIdempotencyKeyReusedCode = 'idempotency_key_reused';

// The core's refusals of the files of a message, and of an upload.

const kAttachmentsNotSupportedCode = 'attachments_not_supported';
const kTooManyAttachmentsCode = 'too_many_attachments';
const kAttachmentKindNotAllowedCode = 'attachment_kind_not_allowed';
const kAttachmentTooLargeCode = 'attachment_too_large';
const kMmsNotSupportedCode = 'mms_not_supported';

/// The core refused an upload for what is said of the file with it.
const kInvalidMetadataCode = 'invalid_metadata';

/// The files of a message are over the size one message may have. The
/// core's refusal of such a message, and the device's own word for one it
/// finds so before it uploads anything: an Edit puts either right.
const kFilesTooLargeCode = 'mms_media_too_large';

/// The core no longer has an upload a message names: it was removed for not
/// being sent in time. Not a refusal of the message - the file goes again.
/// A message that only passes on the files of another has none to send
/// again, and is kept as failed under this code.
const kAttachmentNotFoundCode = 'attachment_not_found';

// The device's own.

/// Why a message was given up on when one of its files failed for good: the
/// device's own word, kept where the core's refusal code of a message is.
const kAttachmentFailedCode = 'attachment_failed';

/// Answers no number of retries changes: the conversation or the message is
/// gone, the user may not do this, or the core refuses the message for what
/// it is. Sending again would only hold the entry back from the user for the
/// rest of its attempts. A failed message keeps the code, to say why.
const kRefusedCodes = {
  kForbiddenCode,
  kMessageNotFoundCode,
  kChatNotFoundCode,
  kSmsConversationNotFoundCode,
  kSmsMessageNotFoundCode,
  kGroupMmsConversationNotFoundCode,
  kGroupMmsMessageNotFoundCode,
  kGroupMmsNotSupportedCode,
  kGroupMmsTollFreeCode,
  kGroupMmsTooSmallCode,
  kGroupMmsTooLargeCode,
  kSmsTollFreeCode,
  kInvalidPhoneNumberCode,
  kEmptyContentCode,
  kIdempotencyKeyReusedCode,
  kAttachmentsNotSupportedCode,
  kTooManyAttachmentsCode,
  kAttachmentKindNotAllowedCode,
  kAttachmentTooLargeCode,
  kMmsNotSupportedCode,
  kFilesTooLargeCode,
};

/// Refusals a retry by the user would only repeat: the same text, under the
/// same idempotency key, is refused the same way. A failed message refused
/// so offers no Retry, only Delete. The others can pass later - groups
/// switched on, the user given the number back.
const kUnretryableCodes = {kIdempotencyKeyReusedCode, kEmptyContentCode, kAttachmentNotFoundCode};

/// Whether the user may send a message that failed with [failureCode] again.
bool canRetryFailure(String? failureCode) => !kUnretryableCodes.contains(failureCode);
