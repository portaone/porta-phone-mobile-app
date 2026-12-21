/// The codes a message not sent is kept failed under: the core's refusals,
/// as it names them. Each is named here once; what follows from a code - no
/// more tries, no Retry - is said by the sets at the end.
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
};

/// Refusals a retry by the user would only repeat: the same text, under the
/// same idempotency key, is refused the same way. A failed message refused
/// so offers no Retry, only Delete. The others can pass later - groups
/// switched on, the user given the number back.
const kUnretryableCodes = {kIdempotencyKeyReusedCode, kEmptyContentCode};

/// Whether the user may send a message that failed with [failureCode] again.
bool canRetryFailure(String? failureCode) => !kUnretryableCodes.contains(failureCode);
