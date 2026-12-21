# Group MMS

Group MMS conversations - one thread with several outside numbers where everyone sees every
reply - shown with the SMS conversations, synced over the messaging socket on topics of their own.
Last reviewed: 2026-12-15.

The client protocol is Core's
[group MMS client API](../../../../backend/core/docs/WT-2521-GROUP-MMS-CLIENT-API.md) (in the
`backend` repository). A group is the set of its numbers, ours included: members are fixed,
another set is another conversation, and a group has no name.

## When it is offered

`core.messaging.group_mms` of `system-info` (`GroupMmsInfo`) gives `available` and `max_recipients`.
`MessagingConfig.groupMmsPresent` is true when the SMS tab is present and Core can start groups
(available, and a limit of at least two recipients). Without it `MessagingBloc` starts no
group sync or outbox worker, so the app joins no group topic, groups are left out of the unread
count, and "New SMS" takes one recipient, as before.

That alone does not empty what is stored. `MessagingBloc` empties the group tables and their
outbox on connect (`_wipeWhatTheCoreDoesNotOffer`) only when the core does not support SMS or
`group_mms.available` is not true, absent included, so groups stored while the core offered them
do not linger in the SMS tab; the core keeps them, and a sync brings them back if groups return.
A limit too small to start a group, or a messaging tab switched off, stops the group sync but
keeps the stored groups, listed without sync wherever the SMS tab is shown. The same wipe covers
chats and SMS when the core does not support them, by the core's support, not by whether the tab
is shown.

## Where groups show

- **SMS tab:** one list with the one-to-one conversations, sorted by the last message, one
  search over both. `SmsConversationsCubit` watches, through the repositories, the
  one-to-one conversations and the groups (each a Drift watch query,
  `watchConversationsWithLastMessages`) and the SMS and group outboxes, and puts them in its
  state; the view reads what the state derives for `ConversationsSearchState`, one search for
  every tab kept by `ConversationsSearchCubit` (the query and what the contacts let it find):
  `draftsMatching` on top, then `itemsMatching`, the search checking each row
  (`ConversationsSearchState.findsByNumbers`) - by a number, the name of the contact
  with that number, or the text. Deleting a
  conversation, from the list or its screen, is queued in `conversation_outbox_actions`
  (`ConversationOutboxRepository`, one queue for chats, SMS and groups) and the conversation
  is out of the list at once; `ConversationOutboxWorker` tells the core when it can and drops
  the action, the conversation listed again, if the core refuses. A group row
  has a group icon and the other numbers, two shown and the rest folded
  (`+1212..., +1310... +1`). A group with no message to show is not listed: that is a group
  the user deleted and nobody wrote to since.
- **Drafts:** a first message to a number or a set of numbers with no conversation yet is a
  row on top (`SmsDraftTile`), with a spinner while it goes and "Not sent" once the outbox
  gave up on it; it opens the conversation by those numbers, where it is sent again or
  thrown away. One per set of numbers; gone once the conversation is stored.
- **Not sent:** a chat, SMS or group message the outbox gave up on is kept as failed, not
  deleted: the bubble says "Not sent" at the time it was sent, why where the core's refusal
  says something the user can act on (`sendingFailureText` of a `NotSent`), and a tap
  offers Retry (not for a
  refusal a retry would repeat) and Delete. A failed delete of an SMS keeps the message, says
  "Not deleted" and offers Retry and Discard. Every outbox follows one rule
  (`MessagesOutboxRetryPolicy`): an answer no retry changes fails at once and keeps its code
  (`failure_code` of each message outbox), a send the connection took away costs no attempt,
  and storing a message settles the entries it shows carried out, in the DAO, however it was
  stored.
- **Unread:** group counts add to the SMS tab's total; muted groups are left out of it.
- **New SMS:** a tap on a contact opens its SMS conversation; a typed number gets "Write to
  <number>" under the field, which the keyboard's done key does too. Where groups are offered,
  "Create group" slides in the picking stage: a round checkbox per number, the picked numbers
  as chips on top (numbers, not names, as the group shows them), a typed number added with
  "Add <number>" under the field or the done key, up to `max_recipients`. Next, from two
  recipients on, opens the group (`GroupMmsConversationScreenPage` by its numbers). The watch
  picks one recipient.
- **Conversation:** messages with the sender's number over others' bubbles. A group with more
  recipients than the provider takes (`read_only`) and a group whose numbers the user holds none
  of show a notice in place of the field (`ConversationReadOnlyNotice`, id
  `groupMmsReadOnlyNotice`).
- **Info sheet:** the numbers, the mute, the note that participants whose phones have group
  messaging off reply one-to-one (their reply lands in the one-to-one conversation), and
  "Delete for me", which a swipe of the group's row in the list does too.

The watch shows no groups yet.

## Sync

`GroupMmsSyncWorker`, started by `MessagingBloc` with the SMS workers:

- asks `group_mms:conversation:get_all` on the user topic, as the SMS worker asks for its
  conversations; groups stored here and not in the answer are removed;
- joins `chat:group_mms:<id>` of each group and reads the conversation (with the user's mute, clear
  mark and `read_only`), the read cursors, and the history or the updates since the newest
  sync cursor; then follows `group_mms_message_update` and `group_mms_conversation_cursor_set`;
- on the user topic, `group_mms_conversation_join` (also a cleared group that has a new
  message: its sync restarts), `group_mms_conversation_mute_update` and
  `group_mms_conversation_cleared`.

Storage is `GroupMmsDao` and seven `group_mms_*` tables; the numbers of a group are one sorted,
comma-joined column, the key a set is found by. Read cursors are keyed by tenant and user; the
user's own is the one of their tenant, or their only one where tenants share chats.

## Sending and failures

A message goes into the outbox (`group_mms_outbox_messages`) and `GroupMmsOutboxWorker` sends
it: the first message to a new set on the user topic with `to_phone_numbers`, a reply on the
group's topic. The loop over the outbox and the sending of one entry are those of
`MessageOutboxWorker`, the base the chat and SMS workers extend too; a kind gives its channels,
its sends and its queues. Failures follow the rule of every outbox (`MessagesOutboxRetryPolicy`, see "Not sent"
above); the group refusals are `group_mms_toll_free`, `group_mms_too_large`,
`group_mms_too_small`, `group_mms_not_supported`, `invalid_phone_number`, `empty_content`,
`idempotency_key_reused`. An entry whose group is removed from this device keeps its text and
is sent by its numbers.

## Delivery

The core keeps each recipient of the user's own message with its status, and sends them inside
the message (`recipients`); the app stores them as JSON in `group_mms_messages.recipients`. The
bubble says one thing: the message's status ("delivered", "sent"), or "not delivered to N" in
the error colour when some recipients failed, and then a tap opens its menu. When every failure is
the user's own number (`senderNotAllowed`), the bubble says "not delivered" and the cause once
under it instead of a count. "Not delivered" is the server's send that the provider or carrier
did not deliver; "Not sent" is a message that never reached the server. "Delivery details"
in the menu lists each number with its status and, for a failed one, why
(`GroupMmsDeliverySheet`). "Sent" mostly means the carrier confirmed nothing: MMS receipts are
the carrier's choice. A message the core stored before it kept recipients has its status
alone, without the menu item.

The status and the failure are the core's `sending_status` and `sending_failure`, read into
`SendingStatus` (`failed` is `notDelivered`) and `DeliveryFailure`
(`lib/models/messaging/sending.dart`), the same for a one-to-one SMS, whose bubble says why under
"not delivered", in the error colour and without the read tick (`sms_messages.sending_failure`).
`SendingFailure` is sealed by where a message stopped: `NotSent` (the core refused it,
"Not sent") or `DeliveryFailure` (the provider or carrier did not deliver it); one
`sendingFailureText` words both, and `cannotReceive` by the kind of conversation: "cannot
receive group messages" in a group, "cannot receive texts" for an SMS.

Every bubble - chat, SMS, group - shows where the user's message stands with
`MessageSendingMark` and `MessageSendingReason`: the stored message's `sendingStatus` and
`sendingFailure` once the server has it, else its outbox entry's (`pending`, or `notSent` with
the core's `NotSent`); a failed edit or delete keeps its own mark, being about that
action.

## Delete for me

`group_mms:conversation:clear` hides the history up to now for this user only; the group comes
back with the next message, without the old history. The app drops the stored messages up to
the mark, never stores one at or before it again, and discards the group's unsent messages
before asking. A clear is announced to the screens only when the user deleted (here or on
another device) or when it removed messages this device held. From the screen and from the
list alike, the group's unsent messages go before the clear is queued.

## Pushes

`GroupMmsMessagePush` (data key `group_mms_conversation_id`); Core builds the title (the other
numbers) and the body (`<sender>: <text>`). In the foreground it is shown unless the group is
muted or open; a tap opens the group, or the list when it is not stored yet, as for chats and
SMS. Stored notifications carry the kind of conversation (`active_messaging_notifications.kind`)
and shown ones an id with the kind in it (`ActiveMessagePush.localPushId`), so a chat's, an
SMS's and a group's of the same id never dismiss or replace each other.

## Redesign / in progress

- Media in groups (attachments) is a later stage.
- The list and unread counts read per conversation (N+1 queries), as SMS does.
