# Message attachments

Files in the messages of a chat, an SMS conversation and a group MMS conversation: pictures,
videos, voice messages, audio, documents, contacts and other files, prepared on the device,
uploaded apart from the message and downloaded by short-lived links.
Last reviewed: 2026-12-18.

The client protocol is Core's
[attachments client API](../../../../backend/core/docs/WT-2520-ATTACHMENTS-CLIENT-API.md) (in
the `backend` repository). An attachment is uploaded first and gets an id; the message is then
sent with the ids. A received attachment carries no link: a link lives an hour and is asked
for right before a download.

## When it is offered

`attachments` of each kind of conversation in `core.messaging` of `system-info` -
`chat.attachments`, `sms.attachments`, `group_mms.attachments` - is one shape (`AttachmentsInfo`,
in `MessagingConfig.chatAttachments`, `smsAttachments`, `groupMmsAttachments`): the kinds a
message may carry, the count and size limits, the duration caps and how the sender compresses
pictures and videos (`ImageEncoding`, `VideoEncoding`, each value kept within sane bounds, the
app's own where the core sends none). A chat is bound by the size of one file
(`max_file_size`); an SMS and a group, whose files go as one MMS, by the size of the whole
message (`max_message_size`), with no encoding of their own. A provider takes less from a
toll-free number, and the core then gives that size beside the ordinary one
(`toll_free_max_message_size`; null when one size holds for every sender). Every reader takes
the limits of the number its message is sent from with `AttachmentsInfo.forSender`, the one
place that tells a toll-free sender (`isTollFreePhone`): the conversation screens for the
bar, the checks and the cubits; the files worker by the sender its outbox entry keeps
(`AttachmentsOutboxRepository.senderOf`). Null, or a core without the block,
means no attachments in that kind: its compose bar has no attach control and no microphone.
`MessagingBloc` starts the files worker when any kind the core has carries files, and passes the
files outbox to the message worker of each kind.

## The parts

| part | where | what |
|---|---|---|
| `AttachmentsRepository` | `lib/repositories/messaging/attachments/` | the files and thumbnails of stored messages by the core's id: from the device when there, else downloaded by a link (`AttachmentLinks`); one download per file at a time |
| `AttachmentsOutboxRepository` | the same folder | the files of unsent messages: their rows, their folders on the device, the upload |
| `AttachmentsOutboxWorker` | `lib/features/messaging/services/` | prepares and uploads, by the table `outbox_attachments` |
| `AttachmentPreparer`, `VideoCompressor`, `AudioCompressor` | the same folder | the one place a kind is read and converted; each compressor is the one class over its plugin |
| `AttachmentsPreloadWorker` | the same folder | fetches thumbnails as messages arrive, removes files of deleted messages |
| `AttachmentPicker`, `VoiceRecorder`, `AttachmentActions`, `VCard` | `lib/features/messaging/utils/` | the system pickers and camera, the recorder, open / share / save, the contact format |
| `AttachmentChecks` | `lib/features/messaging/models/` | what is checked at the pick, the least a file can be made, and the split of files over messages |
| the bubble's block, tiles, rows, the viewer, the player | `lib/features/messaging/widgets/attachments/` | how files are shown |
| `ComposeBar`, `AttachMenu`, the voice panel | `lib/features/messaging/widgets/message_list_view/` | how files get into a message |
| tables `message_attachments`, `outbox_attachments` | `packages/data/app_database` | `AttachmentsDao`, its methods taking the kind of conversation (`ConversationKindEnum`) where only the key column differs; `ChatsDao`, `SmsDao` and `GroupMmsDao` store a message with its attachments in one transaction |

Each kind reads and writes its own through its repositories, the way chats do: `ChatsRepository`,
`SmsRepository`, `GroupMmsRepository` read the attachments of a page by a second query (never a
join) and tell the preload worker of removed ones (`ChatAttachmentsRemove`,
`SmsAttachmentsRemove`, `GroupMmsAttachmentsRemove`); `ChatsOutboxRepository`,
`SmsOutboxRepository`, `GroupMmsOutboxRepository` write an entry with its files and have
`retryOutboxMessage`, `replaceOutboxMessage` and `forgetOutboxMessageUploads`. The mapping of a
row by kind is `AttachmentsDriftMapper`.

## Picking

The compose bar owns picking, the same for every kind of conversation; a view gives it the
limits and nothing else. The attach control opens `AttachMenu` with the sources the
conversation takes (`AttachSource.offeredBy`):

| entry | gives | goes as |
|---|---|---|
| Photos and videos | the gallery, several at once: on Android the system photo picker (`image_picker`), on iOS the photo library (`file_picker`) | `image`, `video`, compressed |
| Take a photo, Record a video | the system camera | `image`, `video`, compressed |
| File | the system file picker | `audio`, `document` or `file` by its name, as it is |
| Contact | a contact of the phone or of the directory | `contact`, a vCard |

What a file was picked with decides: a photo picked as a file goes uncompressed, as `file`.

On Android the gallery entry asks the system photo picker and not the plain "get content"
a file picker sends for media: the app's activity is a task of its own (`singleInstance`,
for calls), and where several apps answer "get content" the system passes it through a
chooser whose forwarded answer is lost between the two tasks, so the picker closed and the
bar stayed empty. Where a device has no photo picker the request falls back to the documents
screen, which is asked directly too. The copies `image_picker` leaves in the app's cache (the
gallery and both camera entries) are removed by `AttachmentPicker.forget` once the app has
its own.

A contact sent in a chat carries all its numbers, the extension included: the recipient is a
colleague. In an SMS or a group it carries full numbers only (`ComposeBar.contactExtensions`
false): an extension is of no use outside the office.

A picked file becomes the app's own copy at once, in `outbox/<id>/` under the application
support directory (what a picker hands over is a temporary copy or another app's file), and
`<id>` is the id of the row it becomes. Then, before any work: the platform reads it
(`AttachmentPreparer.inspect`: a picture's size, a video's or a sound's length; a file it
cannot read is refused here) and `AttachmentChecks` checks its kind, its size where it goes as
it is, and its length. Where a whole message has a size (an SMS, a group) a file is refused
only when it cannot fit a message alone, at the least it can be made
(`AttachmentChecks.floorOf`): a file that goes as it is by its size, a video or a sound by its
length. Files that fit only apart are all taken; what happens to them is asked at Send, below.
A picked sound goes in such a message only converted, never as it came, so one the device
cannot convert (`AttachmentPreparer.canConvertSound`, the audio plugin reading the file) is
refused here with "This audio format is not supported here", even when it would fit; a chat
takes any sound as it is.
A refusal is said through the notifications channel and the copy is removed. (The conversation
screens are named in the scope of such notices, `AppShell._scopeRoutes`: opened over the main
screen, they were outside it, and a notice raised from one was dropped.) A file taken off the bar, and files never sent when the bar goes, are removed too.

A voice message is not picked but recorded: the microphone beside the field, shown while
there is nothing to send by the arrow and no reply or edit bar is up, opens `VoicePanel` in
place of the field - a timer, a live wave, cancel and send, no hold-to-talk. `VoiceRecorder`
records AAC-LC in m4a straight into the folder of the file it becomes and builds the waveform
of 64 values from the levels sampled on the way. The recording stops by itself at
`max_audio_duration_ms`, and where a message has a size, at the length that fits it at the
bitrate a voice is recorded at (`VoiceRecorder.longestWithin`, 112 seconds in half a megabyte, counted for the platform
that holds less), whichever comes first, and stays ready to send; a call that becomes active and the app
leaving the front stop it the same way. A voice message is a message of its own: the text of
the field and the picked files stay where they are.

Each of these asks for the permission it needs and for no other (`AppPermissions`): a voice
message for the microphone (`requestMicrophonePermission`), "Take a photo" for the camera
(`requestCameraPermission`), "Record a video" for the camera and then the microphone. The
request the app makes on the way in and for a call (`request`) asks for all of them in turn,
which would ask a user who pressed the microphone about the camera. Without the microphone
no voice message is recorded and without the camera no camera entry opens, each said by a
notice; a video is recorded whether or not the microphone is allowed (the system camera
records with its own on Android; on iOS the video is then silent). The voice panel, and so
its timer, is opened only after the answer.

In a chat more files than `max_count` are not refused: `ConversationCubit.sendMessage` sends
them as several messages in the order picked, the text and the answered message with the first.
In an SMS or a group the files of a message are bound by `max_count` and by
`max_message_size`, each file counted at the least it can be made. Files that do not fit one
message would go as several (`AttachmentChecks.messagesOf`: a message is filled before the
next is begun, the order kept) - and an MMS is charged for, so the bar asks first
(`asksBeforeSplitting`): "Send as N messages?", Send and Cancel. Cancel leaves everything in
the bar; on Send the cubit of the kind queues the messages, the text with the first.

## Sending

A message with files is an outbox entry with rows in `outbox_attachments`. The row of a file
is all that is known of it, and its state is read from it: no prepared path, it waits to be
prepared; no `attachment_id`, to be uploaded; a `failure`, it has failed for good; `stage` and
`progress` say what runs on it now.

`AttachmentsOutboxWorker` turns two loops, each taking the oldest row that needs its step: one
conversion and one upload at a time for the whole app, the upload of one file beside the
preparing of the next. The workers of messages keep no state about files: `MessageOutboxWorker`
sends an entry once every file has an `attachment_id`, marks it failed (`attachment_failed`)
when a file failed and no step runs on the others, and otherwise leaves it for a later pass. A
text has no rows and waits for nobody, so it overtakes a video sent before it.

- **Preparing.** A picture is compressed to a JPEG (a GIF goes as it is), a video to an MP4
  by `VideoCompressor`; both get a thumbnail under 64 KB and a thumbhash `preview`. Voice,
  audio, documents, contacts and files go as they are. On Android a picture is decoded at a
  reduced size before it is scaled (`AttachmentPreparer.decodeSampleSize`): scaled in one step
  it turns fine detail into noise. On iOS the JPEG quality is converted before it is handed
  to the encoder (`AttachmentPreparer.iosQualityFor`): the settings and the steps are on the
  scale Android's encoder takes, at which the encoder of iOS makes a file up to twice as
  large.
- **Fitting a message with a size** (an SMS, a group). The worker tells the preparer the most
  bytes each file may take (`AttachmentTarget.ceiling`), counted from the other files of the
  message as they stand (`AttachmentsOutboxTargets.ceilingOf`): files made already and files
  that go as they are take their real size; every file still to be made is left the least it
  can be, and what the message has over that is shared by weight - a video 4, a sound 2, a
  picture 1. Files are made one at a time, so what one leaves of its part is there for the
  next. Within its ceiling:
  - a picture goes down `ImageEncoding.steps` (2048 at quality 80, 1600 at 70, 1280 at 60,
    1024 at 60, 800 at 50, 640 at 40), and between two steps the upper one's side is tried
    with the quality lowered ten at a time down to the lower step's (`ImageEncoding.tries`:
    2048 at 70 comes before 1600 at 70), so a photo a little over a step is not sent at half
    the size it could have; the first try whose file fits is taken, and the walk begins at
    the first that could fit;
  - a video has its bitrates counted from the ceiling and its length and its frame chosen by
    what the picture's bitrate can fill (`VideoEncoding.fitting`), with no space kept for the
    index and a small sound of one channel; the file is measured and, while over, converted
    again aiming lower, three times at most. The plugin is built from a fork of ours, which
    makes the frame, the bitrates and the sound asked for on both platforms (the published
    one copies the sound as it came, and on iOS turns a video taken upright on its side);
    iOS writes the picture upright and the index first with no space kept, Android keeps the
    rotation as a mark and keeps the space only with fast start;
  - a picked sound is always converted by `AudioCompressor`, however small it came, to AAC of
    one channel at the first of `AudioEncoding.steps` that fits (32 kbit/s at 22.05 kHz, as a
    voice message; 24 at 16 kHz; 16 at 16 kHz); one the device read at the pick and still
    cannot convert fails as `not_converted`, the red tile and Edit;
  - what goes as it is - a voice message, recorded in its final form, among it - is only
    measured.
  A file that cannot be brought within its ceiling fails as `too_large`, and its message then
  fails with the core's own word for it, `mms_media_too_large`: "The files are too large for
  one message", with Edit.
- **Progress** is written to the row seldom, a step of 5 % or half a second, and the ring on
  the tile animates between; a step also looks once a second whether its row is still there,
  so a message thrown away cuts a running conversion or upload.
- **A passing failure** (a server error, a timeout) is counted on the row and the row is taken
  again; past the limit of `OutboxAttempts` it fails for good. A lost connection costs nothing.
- **After the send** the prepared files move into the cache under the core's ids: the sender
  downloads nothing of what it has just sent.
- **A restart** clears every `stage` and goes on from the rows; folders no row names are
  removed once.

A failed message offers Retry (its files go on from their last finished steps), Delete, and
Edit: the message goes back into the bar as it was written, the failed file marked, and what
is sent then changes the same outbox entry (`replaceOutboxMessage` of the kind's outbox
repository): the rows of files taken off go with their folders, kept files are not uploaded
again, new picks are added. The same in SMS and groups, where it is the only change of a message
there is, and only of one not sent; not where the user's number may not send. A message whose
files are still on their way can be deleted from its menu in all three.

The core's refusals of the files of a message fail it at once (`OutboxAttempts.refusedCodes`):
`attachments_not_supported`, `too_many_attachments`, `attachment_kind_not_allowed`,
`attachment_too_large`, and for SMS and groups `mms_not_supported` and `mms_media_too_large`.
All but the first say why under "Not sent" (`sendingFailureText`), since an Edit can put them
right.

## Forwarding

Nothing is uploaded: the outbox entry of a forward gets rows that name the attachments of the
message passed on (`attachment_id` set, no paths), and the core gives the new message
attachments of its own over the same stored files. When the core answers `attachment_not_found`
for such a message it is kept as failed at once, with no Retry: it has no file of its own to
upload again. For a message with its own files the same answer means the uploads were removed
for waiting too long; they are taken back and uploaded again.

## Receiving and showing

`MessageAttachment` keeps the core's words for `kind` and `status` as they came: a kind this
build does not know is shown as a file, a status it does not know as a placeholder with no
action. The media of an incoming MMS come as `kind: file`, `importing`, while the core fetches
them from the provider: a row saying "Getting the attachment", drawn anew as its real kind (a
tile, a voice view, a card) by the message update that brings the file. Such a picture has
no thumbnail - nothing makes one for it - so its tile draws the picture's own file, fetched
ahead like a thumbnail and decoded at the size of the tile, while the file is no larger than
5 MB (`MessageAttachment.showsOwnFileInTile`); a larger one, and a video with no thumbnail,
stay placeholders until opened.

In a bubble (`MessageAttachmentsView`, and `OutboxAttachmentsView` for a message on its way):
the pictures and videos together as an album, then the rest as rows, in the order of the
message.

- **The album** is aligned rows (`albumLayout`, a pure function): one to three tiles of one
  height in a row, each as wide as its proportions ask. A tile shows the thumbnail, over the
  thumbhash until it is in; a video has the play mark and its length.
- **The viewer** opens full screen and pages over the ready pictures and videos of the
  message; its menu downloads, saves to the gallery and shares. Its page is black in both
  themes with light system-bar icons; the header (close, "2 of 4" for a message of several,
  the menu) and a video's controls (play, the time, the track, the length, on one line) lie
  over dark gradients in the over-media colours of the messaging theme
  (`overMediaScrim`, `overMediaContent`), and a tap on the page hides and shows both. A
  picture page is `ZoomablePicture` (`zoomable_picture.dart`, plain Flutter gestures, its
  geometry pure functions in `PictureZoom`): two fingers zoom from 1x to 5x about their
  middle and pan as they go, let go under 1x it springs back; a double tap zooms to 2.5x at
  the tapped point or back to 1x; zoomed, one finger pans within the picture's own
  rectangle (not the black bars), and the pager then takes no drag of its own - a pan that
  goes on past the left or right edge drives the pager by hand (`ScrollPosition.drag`), so
  the next page follows the same finger and the pager's physics settle it. A page is reset
  to 1x once the pager rests on another. At 1x a swipe across turns the page, and a drag
  down - on a video page too - moves the page with the finger and fades the black, closing
  the viewer past 15 % of the height or on a fling down, else springing back. On a picture
  the tap that hides the header waits out the double-tap time (300 ms); on a video it is at
  once. A picture is decoded at the page's size in device pixels (`ResizeImage`), and at
  2.5 times that once it stays zoomed past 1.5x, dropped again at the reset. A video plays through
  `AttachmentVideoPlayer`: from the file when it is on the device, else from the link, which
  is asked afresh when the core refuses it in the middle. Which implementation runs is the
  build setting `WEBTRIT_APP_ATTACHMENT_VIDEO_PLAYBACK` (`streaming`; `caching` is declared
  and not written). A file of the video kind that turns out to have no picture
  (`AttachmentVideoPlayer.hasPicture`: the sound of an MMS in a 3GP or MP4 container, which
  the core cannot tell from a video) is shown on its page as a sound: the mark of an audio
  file in place of the frame, over the same play button and seek, played by the same player.
  Its tile in the bubble and its line in the list of conversations stay those of a video.
- **A voice message** is a play button, its waveform with the played part marked and the
  time; **an audio file** is a row with its name, a play button and a seek. Both are
  downloaded first and played from the device through `AudioPlaybackController`, one per
  conversation screen (`ChatConversationScreenPage`, `SmsConversationScreenPage`,
  `GroupMmsConversationScreenPage`), stopped when a call starts.
- **A document or a file** is a row; a tap downloads it and opens it in the app the system
  gives its type to, copied out under its own name first.
- **A contact** is a row with the name and, under it, the numbers read from the file itself. A
  tap calls the number; where the contact has several, the tap opens the list of them to choose
  from. A file of another phone may hold several contacts; each is a row.
- **Share** in the bubble's menu hands all files of the message to the share sheet.

Where files are not drawn - the list of conversations (chats, SMS, groups, drafts), a quote,
the bar above the field, the watch - a message of files is a line (`attachmentsLine`): the
kind, a document or a file with its name, or "N attachments". A watch shows that line above the
text and offers no picking, recording, viewing or playing.

## The media of a conversation

"Media and files" in the menu of a conversation opens all its attachments, read from the core
(`attachment:history`, `sms:attachment:history`, `group_mms:attachment:history` on the
conversation's topic, `PhoenixChannelExt.chatAttachmentHistory` and its two siblings), page by
page by the time of the last message shown. Nothing of it is stored. The entry is a row of the
info of a chat (`DialogChatInfo`, `GroupChatInfo`) and of a group (`GroupMmsInfoView`), and an
item of the menu of an SMS conversation, each only where that kind carries attachments
(`MessagingConfig.chatAttachments`, `smsAttachments`, `groupMmsAttachments`) and the
conversation exists on the core.

The screen (`features/messaging/features/conversation_media/`, `ConversationMediaCubit`) has two
tabs, each its own request and its own state (`ConversationAttachmentsTab`):

- **Media** - pictures and videos as a grid of the bubble's tiles (`AttachmentTile`); a tap opens
  the viewer on the tile, paging over what the tab has loaded.
- **Files** - documents, voice messages, audio files, contacts and other files, each drawn as in
  a bubble (`MessageAttachmentFile`: the row, the voice and audio rows, the contact row), at the
  width of the list (`AttachmentsWidthScope`), with the day and the time of its message beside it.

Both tabs are cut into months of the device's calendar by the date of the message, each under a
heading with the month and the year (`monthsOf`, `AppTime.monthYearFormat`).

A page is read as its tab's list comes within 500 pixels of its end. A tab that could not be read
- the socket down, the conversation's channel not joined, a refusal - says so with Retry, never
as an empty list; a next page that failed keeps the list and offers Retry at its end.

## Storage on the device

- **The cache** of received files and of the sender's own sent ones: a folder under the
  temporary directory, a file and a thumbnail per attachment id. Whether a file is there is
  the file itself, never a row; a download is written under another name and renamed when
  whole. The files of a deleted message are removed with it; everything is removed at
  sign-out.
- **Files of unsent messages**: under the application support directory, which the system
  does not purge.

## Redesign / in progress

- The steps a sound and a video go down by for an MMS, the weights of the shares and the
  reserve kept for a picture are first values, tried on an emulator only.
- A file made smaller keeps the name it was picked under: a song converted to m4a is still
  named `.mp3`, as a HEIC photo sent as a JPEG keeps its name.
- Files in a whole conversation deleted (a chat, an SMS conversation) or cleared (a group) stay
  in the cache until sign-out; the folders of unsent messages of a deleted group go with the
  sweep at the next start.
- Auto-download rules and the two thresholds of the cache with their section on the cache
  management screen.
- The media of a conversation: no way from an item to its message; the viewer pages over what
  the tab has loaded and asks for no more; no arrangement of its own on a watch; not tried on a
  device yet.
- The viewer's gestures lack what a system gallery has: a zoomed pan stops when the finger
  lifts (no momentum), the edges hold hard (no rubber band) and so does 5x, there is no
  double-tap-and-drag zoom with one finger, and the header stays solid during a drag to
  close. A pinch has been checked by widget tests only, not yet by hand on a phone.
- iOS has not been built with the new plugins; nothing here was tried on a real phone.
- Known limits: no transfer in the background and no resume; a video played from a link is
  not kept.
