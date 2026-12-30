# Message attachments

Files in the messages of a chat, an SMS conversation and a group MMS conversation: pictures,
videos, voice messages, audio, documents, contacts and other files, prepared on the device,
uploaded apart from the message and downloaded by short-lived links.
Last reviewed: 2026-12-31.

The client protocol is Core's
[attachments client API](../../../../backend/core/docs/WT-2520-ATTACHMENTS-CLIENT-API.md) (in
the `backend` repository). An attachment is uploaded first and gets an id; the message is then
sent with the ids. A received attachment carries no link: a link lives an hour or less and is
asked for right before a download. It is opened as it came, whether it names the core or goes
straight to the core's file store, and one that is refused (`400`, `401`, `403`) is asked for
again once.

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

A kind that stops carrying files (the operator switched it off, or the instance lost its file
store) leaves nothing waiting. On every connect, before the workers start,
`MessagingBloc._dropAttachmentsTheCoreDoesNotTake` takes the files off the unsent messages of
each such kind (`dropOutboxFiles` of the kind's outbox repository): a message with a text then
goes as its text, one of files alone is removed, and a failed one stays failed for the user to
decide. Nothing says so to the user: no worker would bring those files to the core, and the
message would wait for them for good. Where no kind carries files at all
(`MessagingConfig.carriesAttachments`, the same condition that hides the settings of
attachments) the cache of downloaded files is emptied too and nothing is downloaded ahead
(`AttachmentsPreloadWorker` is not started); a file the user opens is still downloaded, and
the cleanup worker goes on trimming by the limits last set. Stored messages keep their
attachments: the core still shows the ones it has.

## The parts

| part | where | what |
|---|---|---|
| `AttachmentsRepository` | `lib/repositories/messaging/attachments/` | the files and thumbnails of stored messages by the core's id: from the device when there, else downloaded by a link, asked of the core in batches and kept while fresh (`BatchLoader` of `lib/utils/`); one download per file at a time; the device's own thumbnails; the heads of videos; the cache's size, trim and wipe |
| `PlayerCache` | `lib/data/player_cache.dart` | the player's own cache, over a method channel of the app's forks of `video_player`: what a player reads by a link is kept by the attachment's id, filled by ranges, written out as the file |
| `MediaHead` | `lib/utils/media_head.dart` | the head of a video - its index and its first seconds - and the fewest ranges that fetch it into the player's cache |
| `AttachmentsOnScreenRepository` | the same folder | which tiles and which rows of conversations are on screen now, counted per key; told by `AttachmentOnScreenMark` (a tile, `widgets/attachments/`) and `ConversationOnScreenMark` (a row, `features/conversations/widgets/`) |
| `AttachmentsOutboxRepository` | the same folder | the files of unsent messages: their rows, their folders on the device, the upload |
| `AttachmentsOutboxWorker` | `lib/features/messaging/services/outbox/` | prepares and uploads, by the table `outbox_attachments` |
| `AttachmentPreparer`, `VideoCompressor`, `AudioCompressor` | `lib/features/messaging/utils/` | the one place a kind is read and converted; each compressor is the one class over its plugin |
| `AttachmentsPreloadWorker` | the same folder | what is fetched ahead, and for what: new messages, tiles and rows on screen; removes the files of deleted messages |
| `AttachmentsCleanupWorker` | the same folder | removes what the attachments leave on the device and nobody needs: a pass at its start and every hour after, over the cache (`AttachmentsRepository.trim`) and the outbox (`AttachmentsOutboxRepository.sweepFiles`) |
| `AttachmentsFetchQueue` | the same file, below the worker | the order and the number at a time of what is fetched ahead; a part of the worker, open to tests only |
| `AttachmentsSettingsRepository`, `AttachmentsSettings` | `lib/repositories/attachments_settings/`, `lib/models/` | the user's limits of fetching ahead and the cache's thresholds, in the preferences |
| the settings screen of attachments (`AttachmentsSettingsCubit`, `AttachmentsCacheUsageChart`) | `lib/features/messaging/features/attachments_settings/` | the limits, what the cache holds and Clear, its period and size limit |
| `AttachmentPicker`, `VoiceRecorder`, `AttachmentActions`, `VCard` | `lib/features/messaging/utils/` | the system pickers and camera, the recorder, open / share / save, the contact format |
| `AttachmentChecks` | `lib/features/messaging/models/` | what is checked at the pick, the least a file can be made, and the split of files over messages |
| `AnimatedPicture` | the same folder | which pictures move - a GIF, an animated WebP - told by the head of a file, and which content types say a picture may |
| `ImageShrinking`, `VideoShrinking`, `AudioEncoding` | the same folder (`attachment_shrinking.dart`) | how a picture, a video and a sound are made smaller to fit a message with a size: the steps, the fitting, the least of each. The app's own; `AttachmentsInfo` in `lib/models/system_info/` keeps only what the core sends (`ImageEncoding`, `VideoEncoding` and their fallbacks) |
| `SizedMessageShares`, `OutboxAttachmentLimits`, `AttachmentTarget` | the same folder (`attachment_shares.dart`) | how the size of such a message is shared between its files, the limits the files worker prepares to, and the target of one file |
| `AttachmentPlaybackScope`, `AttachmentPlaybackController` | `widgets/attachments/` of the feature | the player of the sounds of a screen; while a call is active it is stopped and starts nothing (`soundTaken`, said by the scope, also for a call under way when the screen opens), and the play control of a voice message or a sound is off: a sound started over a call would also take the iOS audio session from under it. It holds one `AttachmentMediaPlayer` at a time, that of the active sound, and reads its state and its position from it |
| the bubble's block, tiles, rows, the viewer, the player | `lib/features/messaging/widgets/attachments/` | how files are shown; `AttachmentMediaPlayer` plays a video or a sound from its file, its link, or through the player's cache |
| `ConversationPreviewThumbnail` | `lib/features/messaging/features/conversations/widgets/` | the small thumbnail before the last message in a row of the list of conversations |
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
| Contact | a contact of the phone or of the directory, chosen in a dialog (`ChooseContact`) | `contact`, a vCard |

What a file was picked with decides: a photo picked as a file goes uncompressed, as `file`.

On Android the gallery entry asks the system photo picker and not the plain "get content"
a file picker sends for media: the app's activity is a task of its own (`singleInstance`,
for calls), and where several apps answer "get content" the system passes it through a
chooser whose forwarded answer is lost between the two tasks, so the picker closes and
nothing comes back. Where a device has no photo picker the request falls back to the documents
screen, which is asked directly too. The copies `image_picker` leaves in the app's cache (the
gallery and both camera entries) are removed by `AttachmentPicker.forget` once the app has
its own.

The contact dialog lists one address book at a time. The books are those the contacts section
of the installation offers (`ContactsBottomMenuTab.contactSourceTypes`), and with more than one
the dialog carries the switch of that section (`ContactsSourcePicker`) over the list. It opens
on the book the contacts section was left on, or on the first where that one is not offered;
switching in the dialog is for that one choice and is not remembered. With one book there is no
switch, and an installation without a contacts section lists the directory.

A contact sent in a chat carries all its numbers, the extension included: the recipient is a
colleague. In an SMS or a group it carries full numbers only (`ComposeBar.contactExtensions`
false): an extension is of no use outside the office.

A picked file becomes the app's own copy at once, in `outbox/<id>/` under the application
support directory (what a picker hands over is a temporary copy or another app's file), and
`<id>` is the id of the row it becomes. That folder holds `source.<ext>` (the copy, with the
extension it came with; a voice message is recorded straight into
`AttachmentsOutboxRepository.voiceSourceName`, `source.m4a`), later `prepared.jpg`, `.mp4` or
`.m4a` and `thumbnail.jpg` where the file is converted, and for a moment the work files of a
conversion (`probe.jpg`, `video_work/`). The paths in the rows are relative to `outbox/`. A
copy that fails (no room left on the device, the picked file gone) leaves nothing behind: the
file is said as one that cannot be read and the files picked with it are still taken. While
the copies are being made the send arrow is off, so a message never goes with only a part of
what was picked. Then, before any work: the platform reads it
(`AttachmentPreparer.inspect`: a picture's size, a video's or a sound's length; a file it
cannot read is refused here) and `AttachmentChecks` checks its kind, its size where it goes as
it is, and its length. Where a whole message has a size (an SMS, a group) a file is refused
only when it cannot fit a message alone, at the least it can be made
(`AttachmentChecks.floorOf`): a file that goes as it is by its size, a video or a sound by its
length. Files that fit only apart are all taken; what happens to them is asked at Send, below.
A picked sound goes in such a message only converted, never as it came, and until
[Stage 2](#backend-media-processing-stage-2) it is the device that converts it, so one the
device cannot convert (`AttachmentPreparer.canConvertSound`, the audio plugin reading the file) is
refused here with "This audio format is not supported here", even when it would fit; a chat
takes any sound as it is.
A refusal is said through the notifications channel and the copy is removed; a video or a
sound too long to go is "The file is too long to send", a voice recording "The recording is too
long to send". The conversation screens are named in the scope of these notices
(`AppShell._scopeRoutes`): they open over the main screen, outside its scope, and a notice
raised from them would otherwise be dropped. A file taken off the bar, and files never sent
when the bar goes, are removed too.

A voice message is not picked but recorded: the microphone beside the field, shown while
there is nothing to send by the arrow, and turned off (left in place, so the end of the bar is
not an empty slot) while a reply or an edit bar is up, opens `VoicePanel` in place of the
field - a timer, a live wave, cancel and send, no hold-to-talk. A recording under half a
second (`VoicePanel.minDuration`) is thrown away on Send, with no notice: it is a slip of the
finger, not a message. `VoiceRecorder`
records AAC-LC in m4a straight into the folder of the file it becomes and builds the waveform
of 64 values from the levels sampled on the way. The recording stops by itself at
`max_audio_duration_ms`, and where a message has a size, at the length that fits it at the
bitrate a voice is recorded at (`VoiceRecorder.longestWithin`, 112 seconds in half a megabyte, counted for the platform
that holds less), whichever comes first, and stays ready to send; a call that becomes active and the app
leaving the front stop it the same way, and so does the system halting it under the app: the
plugin pauses a recording when something else takes the sound (a cellular call that rings) or
the microphone in use goes away (a headset pulled out) and does not take it up again, so the
recorder says so (`VoiceRecorder.halted`), its time stops there, and the panel ends the
recording with what it has. A voice message is a message of its own: the text of
the field and the picked files stay where they are.

The files are picked in the system's own windows, which hand over only what the user picked,
so the app holds no permission to read the gallery or shared files: those `open_filex` and
`v_video_compressor` declare (`READ_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `_VIDEO`, `_AUDIO`)
are removed in the app's `AndroidManifest.xml`. The one it does hold is declared there by the
app itself: `WRITE_EXTERNAL_STORAGE` up to Android 9, which saving to the gallery needs there.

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

`AttachmentsOutboxWorker` turns two loops, each taking the oldest row that needs its stage: one
conversion and one upload at a time for the whole app, the upload of one file beside the
preparing of the next. The workers of messages keep no state about files: `MessageOutboxWorker`
sends an entry once every file has an `attachment_id`, marks it failed (`attachment_failed`)
when a file failed and no stage runs on the others, and otherwise leaves it for a later pass. A
text has no rows and waits for nobody, so it overtakes a video sent before it.

- **Preparing.** All of it is done on the device until [Stage 2](#backend-media-processing-stage-2).
  A picture is compressed to a JPEG, a video to an MP4 by `VideoCompressor`;
  a picture that may have transparent pixels (`AttachmentPreparer.mayBeTransparent`, by the
  head of its file: a PNG with an alpha channel or a palette, a GIF, a WebP that says so) is
  first copied with white under them, and the JPEG and the thumbnail are made of the copy: a
  JPEG keeps no transparency, and Android's writer turns it black (that of iOS white), so a
  logo in dark lines arrived as a black rectangle. The same holds for the thumbnail of a moving picture that
  goes as it came, and for the one made of a received picture;
  both get a thumbnail under 64 KB and a thumbhash `preview`. A picture that moves goes as it
  came, under its own type - a GIF as `image/gif`, an animated WebP as `image/webp` - because
  re-encoding leaves one still frame of it. In an SMS or a group message, which a mobile
  operator carries, only a GIF does: an animated WebP is compressed to a JPEG there, as before,
  since operators are not known to carry the format (`AnimatedPicture.goesAsItCameWithSize`).
  A moving picture is told by the first bytes of its file, never
  by its name (`AnimatedPicture.contentTypeOf`: the signature of a GIF; of a WebP the `VP8X`
  chunk with the animation flag), at the pick (`AttachmentPreparer.inspect`, so that the checks
  count it by its own size) and again when it is prepared. A WebP that does not move is
  compressed to a JPEG as any picture; an animated PNG is not told from a still one and is.
  Voice, audio, documents, contacts and files go as they are. What is converted carries nothing
  the original said of itself: a compressed picture has no EXIF, and a converted video no
  location, recording time or device (on Android the fork of the compressor keeps Media3 from
  carrying them over); a video or a picture sent through "File" is a file and goes with all it
  holds. On Android a picture is decoded at a
  reduced size before it is scaled (`AttachmentPreparer.decodeSampleSize`): scaled in one step
  it turns fine detail into noise. On iOS the JPEG quality is converted before it is handed
  to the encoder (`AttachmentPreparer.iosQualityFor`): the settings and the steps are on the
  scale Android's encoder takes, at which the encoder of iOS makes a file up to twice as
  large.
- **Fitting a message with a size** (an SMS, a group), the device's work too until
  [Stage 2](#backend-media-processing-stage-2). The worker tells the preparer the most
  bytes each file may take (`AttachmentTarget.ceiling`), counted from the other files of the
  message as they stand (`SizedMessageShares.ceilingOf`): files made already and files
  that go as they are take their real size; every file still to be made is left the least it
  can be, and what the message has over that is shared by weight - a video 4, a sound 2, a
  picture 1. Files are made one at a time, so what one leaves of its part is there for the
  next. Within its ceiling:
  - a picture goes down `ImageShrinking.steps` (2048 at quality 80, 1600 at 70, 1280 at 60,
    1024 at 60, 800 at 50, 640 at 40), and between two steps the upper one's side is tried
    with the quality lowered ten at a time down to the lower step's (`ImageShrinking.tries`:
    2048 at 70 comes before 1600 at 70), so a photo a little over a step is not sent at half
    the size it could have; the first try whose file fits is taken, and the walk begins at
    the first that could fit;
  - a video has its bitrates counted from the ceiling and its length and its frame chosen by
    what the picture's bitrate can fill (`VideoShrinking.fitting`), with no space kept for the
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
- **Progress** is written to the row seldom, after 5 % more or half a second, and the ring on
  the tile animates between; a stage also looks once a second whether its row is still there,
  so a message thrown away cuts a running conversion or upload.
- **What was made is measured** against the largest file the core takes (`max_file_size` of
  the kind): a picture and a video are not held to it when picked, since they are made
  smaller, and one still over it fails as `attachment_too_large` before any upload.
- **A passing failure** (a server error, a conversion that broke) is counted on the row and
  the row is taken again; at `AttachmentsOutboxWorker.attemptsLimit` (7) it fails for good.
- **An upload that did not end well** leaves its file alone for a while (kept in memory, in
  the worker), and the upload loop goes on with the files of other messages meanwhile:
  - a passing failure of the upload is counted, and the pause before the next try grows: 2 s,
    then twice as long each time, 64 s before the last of the seven tries, about two minutes
    in all;
  - an upload that stands still is ended by the API client and counted: no part of the file
    taken by the connection for a minute, or no answer within two minutes of the last part
    (`WebtritApiClient.uploadIdleTimeout`, `uploadAnswerTimeout`);
  - a connection that went is the file's own failure only where the core answers. Every
    upload goes through `WhenReachable` (`lib/utils/when_reachable.dart`), one instance for
    the uploads and the fetches ahead, made by `MessagingBloc`: after such a failure it asks
    the app's connectivity check (`ConnectivityService.checkConnection`: no at once where the
    system reports no network, else the core's health check, or another address where the
    brand names one). While the core does not answer - no network, Wi-Fi with no way out, a
    core that restarts - the upload waits there and is made again once the core is back, as
    a message waits for its socket; nothing is counted, the row shows no stage, and a message
    thrown away meanwhile calls the wait off. Out of reach, the core is asked again when the
    network changes, when the messaging socket connects, and once a minute besides. Where
    the core answers and the connection still goes under the file, it is counted like any
    passing failure, since a proxy or the core may close a connection on a body it will not
    take; no crash report is made at the end;
  - `503 uploads_busy` is not a failure of the file: it waits as long as `Retry-After` says
    (30 s when it says nothing) and nothing is counted.
- **A conversion that fails with the app put away** is no verdict on the file: a system that
  suspends the app, or takes the encoder from an app out of sight as iOS does, breaks a
  conversion that would have ended well. Where the app was put away at any moment of the
  stage, a failure of it is not written to the row and not counted; the file is made again
  once the app is back in front, and the prepare loop waits for that.
- **A conversion the app ended in** is counted apart (`interruptions` on the row): a converter
  that crashes the process reaches no handler, so it is no attempt of the limit above, and
  left uncounted the file would be converted again a second after every start, with the app
  ending each time and no way to reach the message. Nothing in a process that ended can count
  it, so the next start does: a row still marked `preparing` was left by one
  (`AttachmentsOutboxRepository.clearStages`). After
  `AttachmentsOutboxWorker.interruptionsLimit` (3) the file fails for good without another
  conversion, with the same failure as spent attempts. The app closed or killed while a long
  video was converted counts the same, which is why the limit is not one; an upload the app
  ended in is never counted. A conversion that works and a Retry of the message forget the
  count.
- **After the send** the prepared files move into the cache under the core's ids: the sender
  downloads nothing of what it has just sent.
- **A restart** clears every `stage` and goes on from the rows.
- **A folder nobody owns** - no row names it, and it was not reserved in this run of the app -
  is what a run that ended while a message with files was being written left behind. The
  cleanup worker removes such folders at its start and every hour after
  (`AttachmentsOutboxRepository.sweepFiles`). A file picked or recorded for a message still
  being written has a folder and no row yet, so its id is reserved when the folder is made
  (`adoptPicked`, `voiceTarget`) and released when the folder is removed (`removeFiles`).

A failed message offers Retry (its files go on from their last finished stages), Delete, and
Edit: the message goes back into the bar as it was written, the failed file marked, and what
is sent then changes the same outbox entry (`replaceOutboxMessage` of the kind's outbox
repository, which writes its entry and leaves the files to `AttachmentsDao.replaceOutboxOfEntry`):
the rows of files taken off go with their folders, kept files are not uploaded again, new
picks are added. Two cases apart (`ChangedMessageFiles`): a kept file that no longer fits the
first message goes in a further one, as a new row over the same folder, so only the folders
of files in none of the messages are removed; and where a message has a size (an SMS, a
group) a file added to it makes the kept files start over, made again from the app's copies
and uploaded again (`AttachmentsDao.remakeOutboxOfEntry`), since the files share the size and
one made to fill the message would leave the new one no part of it. Taking the message back, giving up the change and Share of a message's files
are the same in the three list views, held by `ComposeController.takeBack` / `clearAll`,
`AttachmentsOutboxRepository.composeFilesOf` / `discardPicked` and
`AttachmentActions.shareReady`. The same in SMS and groups, where it is the only change of a message
there is, and only of one not sent; not where the user's number may not send. A message whose
files are still on their way can be deleted from its menu in all three.

The core's refusals of the files of a message fail it at once (`kRefusedCodes` in `lib/models/messaging/message_failure_codes.dart`):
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
tile, a voice view, a card) by the message update that brings the file. Such a picture or
video has no thumbnail from the core, which makes none until
[Stage 2](#backend-media-processing-stage-2), and the device makes one of its own
(`AttachmentsRepository.ownThumbnail`), kept in the cache in the thumbnail's place and never
uploaded:

- a picture's by the code that makes one before sending (`AttachmentPreparer.thumbnailOfPicture`),
  once its file is on the device - fetched ahead under the limit below, or opened by the user;
- a video's from its file when that is on the device; else from a frame cut from its head
  (`MediaHead`): its index and its first 3 seconds of media, at most 1 MB of them (a file of up
  to 1 MB is its own head, a file of no layout it knows gets its first 512 KB, and so does one
  whose index, before the media or after it, is over 4 MB: what a file says of itself does not
  decide how much is downloaded unasked), fetched by the
  fewest ranges into the player's cache, from which the platform cuts the first frame at 640
  pixels on its longest side. The same bytes then start the video's player from the device.
  Only where the platform's player has no such cache is the frame read by the link without
  fetching anything (`VideoCompressor.frameFromLink`), whatever the size.

A tile reads every thumbnail by one path. On screen it asks at once for what costs little - the
core's thumbnail, the thumbnail of a picture whose file is here - and waits for the rest: for a
picture's file it learns of its arrival from `AttachmentsRepository.fetched`; for the thumbnail
of a video with none it asks nothing itself and learns of it from
`AttachmentsRepository.thumbnails`, made by what is fetched ahead once the tile has stayed on
screen. A file of which no thumbnail can be made gets an empty mark beside it (`<id>.nothumb`)
and is not tried again; the mark goes with the files of its id. The core's own fields of the
attachment are not changed.

**Fetching ahead.** `AttachmentsPreloadWorker` fetches before the user opens, for three things
only:

- a new message: one sent within 24 hours (`newWithin`) that is stored now, live or by sync;
  an older one came with a page of history and waits until it is on screen;
- a tile on screen in an open conversation or in its media, once it has stayed there 400 ms
  (`defaultDwell`): a scroll builds and drops what it passes, and what is gone within that time
  was not looked at;
- a row on screen in a list of conversations, once it has stayed there 400 ms: the last 5
  messages of its conversation (`rowMessages`), what the conversation opens on.

What a tile and a row are on screen is `AttachmentsOnScreenRepository`, told by the marks
around them (`AttachmentOnScreenMark` in a bubble and the media, `ConversationOnScreenMark` in
the three rows) from their first build to their disposal, so "on screen" is with the margin a
list builds ahead. It counts per key, and a mark whose attachment changes shows the new one
before it hides the old, so the worker never sees a tile leave that did not. What waits only
for a tile or a row that went is dropped.

For each, what makes a conversation look whole is fetched whatever the limit: the core's
thumbnail, the head and the frame of a video with none, the thumbnail of a picture whose file is
here, a contact's file (a contact is fetched for any message stored, old ones too). A video the
core has a thumbnail of gets its head too, but only on Wi-Fi: there it buys a quicker start; on
a network that may be paid for it buys nothing the user sees. Then the whole file, when its size
is known and within the limit the user set for the network the device is on
(`AttachmentsSettings`: 25 MB on Wi-Fi, 5 MB on the mobile network by default, 0 for off), and
for a row only on Wi-Fi: scrolling a list does not cost megabytes there. Wi-Fi is Wi-Fi or a
wired network among the networks in use (`ConnectivityService.currentConnectivityResults`);
anything else takes the mobile limit. A size not known counts as over. All of this is decided
again as each job starts, not only when it is asked for: a whole file or a head asked for on
Wi-Fi that starts on the mobile network ends without fetching what that network does not allow.

The jobs go through `AttachmentsFetchQueue`, one entry per attachment and class, newest message
first, a burst let settle 300 ms so that it is sorted: what makes a conversation look whole
first, 3 at a time; whole files only while none of those waits or runs, 2 at a time on Wi-Fi
and 1 otherwise, and none on a network that may be paid for while a player reads through the
player's cache (`AttachmentsRepository.reading`). Nothing starts while the device has no
network; a job that failed for the network is put back and tried again when it comes back, 3
tries in all. A network the system reports says nothing of the core, so every fetch ahead
goes through the same `WhenReachable` as the uploads: one that fails for the network while
the core does not answer waits there and is made again when it is back, with no try of its
job spent, and nothing new starts while the core is known to be out of reach. A download
that gets nothing - no answer, no bytes - for 30 seconds fails
(`AttachmentsRepository.defaultDownloadIdleTimeout`), and a job that holds its slot 10 minutes
gives it back while the fetch goes on. What the user opens or looks at - a tile's own
thumbnail, the viewer and its player, Download and Share - never waits in the queue. A failure
is quiet: the file is fetched when it is shown or opened.

A core of the release before attachments - a pod not yet upgraded in a rolling deploy, or the
server after a rollback - sends its messages with no `attachments` key at all. That is not "no
files": the mapper (`MessageAttachmentPhxMapper.ofMessage`) gives such a message null
`knownAttachments`, storing it keeps the rows and the cached files it had, and the repository
hands it on with them. Only a list, an empty one included, replaces what is stored, and a deleted
message has none whatever it says. Otherwise the files would be lost for good, since the sync
cursor moves past the message.

In a bubble (`MessageAttachmentsView`, and `OutboxAttachmentsView` for a message on its way):
the pictures and videos together as an album, then the rest as rows, in the order of the
message.

- **The album** is aligned rows (`albumLayout`, a pure function): one to three tiles of one
  height in a row, each as wide as its proportions ask. A tile shows the thumbnail, over the
  thumbhash until it is in; a video has the play mark and its length. A thumbnail is the
  sender's, and the core holds it only to its weight, so wherever one is drawn - a tile, the
  viewer while its file comes, the list of conversations - it is decoded within 1024 pixels a
  side (`AttachmentTile.thumbnailImage`, `thumbnailDecodeSide`): a small JPEG of thousands of
  pixels a side would otherwise take tens of megabytes for every tile. The bound is against
  harm and well over the size of a thumbnail, which can so grow. A thumbnail is 320
  pixels on its longest side, so a picture's tile drawn more than one and a half times longer
  than that in the pixels of the screen (`AttachmentTile.wholeFileFrom`: a picture alone in its
  message, not the tiles of a larger album) draws the picture's own file in the thumbnail's
  place once that file is on the device: decoded at the size of the tile and never whole,
  brought in over the thumbnail when its first frame is ready, and the thumbnail goes then. The
  tile asks for no file - it draws one that is here, a sender's own included, and learns of one
  that comes from `AttachmentsRepository.fetched` - so where nothing is fetched ahead it stays
  on the thumbnail.
- **A picture that may move** - by its type a GIF or a WebP (`AnimatedPicture.mayMove`) - is
  drawn from its file at any size of the tile, an album's too, and then plays, as the picture
  widget plays it: only while its tile is built (the list drops what is further than its cache
  extent from the screen) and its screen is not under another. While the tile of a GIF is
  still - the file is not here yet, or the system asks for no animations - it has the mark
  "GIF" in the corner a video has its length in, and a screen reader is told "GIF" for a GIF
  in place of "Photo". A WebP has no mark and no name of its own: its type does not say
  whether it moves (another client may send a still one, which is then simply drawn from its
  file), and the protocol carries nothing else to tell by. With no animations a large tile
  draws the first frame of the file, a small one the thumbnail.
- **The viewer** is a dialog of the navigator the conversation is in, not of the root one
  (`useRootNavigator: false`): the call screen is a route of that navigator, so a call that
  comes in or is answered comes over an open viewer. While a call is active a video of the
  viewer is got ready and shown but does not start, by itself or from its control, which is
  off; one that plays when a call begins is paused.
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
  `AttachmentMediaPlayer`: from the file when it is on the device, else from the link, which
  is asked afresh when the core refuses it in the middle. Read through the player's own cache
  (`PlayerCache`, the app's forks of the two platform sides of `video_player`), the
  one download also keeps the video: what the player reads is kept in pieces under the
  attachment's id in `.stream` inside the attachments cache, whatever link it comes by, and
  becomes the ordinary file of the attachment once every byte is there (up to 1 MB that the
  player passed by is fetched when it has read to the end); pieces of a video watched in part
  stay for the next time and are counted, cleared and trimmed with the cache. Which
  implementation runs is the build setting `WEBTRIT_APP_ATTACHMENT_MEDIA_PLAYBACK`: `caching`
  (default) or `streaming`, which keeps nothing. A file of the video kind that turns out to have no picture
  (`AttachmentMediaPlayer.hasPicture`: the sound of an MMS in a 3GP or MP4 container, which
  the core cannot tell from a video) is shown on its page as a sound: the mark of an audio
  file in place of the frame, over the same play button and seek, played by the same player.
  Its tile in the bubble and its line in the list of conversations stay those of a video.
- **A voice message** is a play button, its waveform with the played part marked and the
  time; **an audio file** is a row with its name, a play button and a seek. Both are
  played as a video is, by an `AttachmentMediaPlayer`: from the file when it is on the device,
  else from the link through the player's own cache, so the sound starts at once and the one
  download also keeps it. Nothing is downloaded before the play. While the player holds a
  sound, playing or paused, its row has the speed beside it (`AttachmentPlaybackSpeedButton`,
  id `messageAttachmentSpeedId`): a press steps through 1, 1.5 and 2 times, and the choice
  holds for the next sound of the screen. Its strings are those of the speed control of the
  app's other audio player (`audioClip_Label_speed`, `audioClip_SemanticsLabel_speed`). The
  player of the active sound is held by `AttachmentPlaybackController`, one per
  screen, which `AttachmentPlaybackScope` provides and stops when a call starts: the three
  conversation pages (`ChatConversationScreenPage`, `SmsConversationScreenPage`,
  `GroupMmsConversationScreenPage`) and the media of a conversation. The play button
  (`AttachmentPlaybackButton`, id `messageAttachmentPlaybackId`), the slider
  (`AttachmentAudioSlider`) and the spoken and drawn lengths (`spokenAttachmentDuration`,
  `drawnAttachmentDuration`) are the feature's own, with their own strings
  (`messaging_SemanticsLabel_attachmentPlay`, `..._attachmentPause`,
  `messaging_SemanticsValue_attachmentPlaybackPosition`); the play control of a video in the
  viewer is the same button.
- **A document or a file** is a row; a tap downloads it and opens it in the app the system
  gives its type to, copied out under its own name first. The copy, like one made to share or
  to save a file, goes into the cache (`AttachmentsRepository.copiesPath`), so it is counted in
  its size, removed with its message, cleared by Clear and gone at sign-out. It is kept for a
  day (`AttachmentsRepository.copiesKeptFor`), whatever the period of the cache: it is space
  taken twice, and it is made again when asked for; not shorter, since nothing tells when the
  other app is done with it. On Android the share plugin makes one more copy of what is shared,
  in a folder of its own beside the cache, which it empties only at the next share: Clear and
  a sign-out remove that folder too.
- **A contact** is a row with the name and, under it, the numbers read from the file itself. A
  tap opens the list of its numbers, and the number chosen there is called - a single number
  too: the name and the number are the sender's words, not the user's contacts, so a call,
  which may be to a paid number or a service code, takes a tap on the number itself. A file of
  another phone may hold several contacts; each is a row. A number is kept as the keypad would
  take it (`PhoneNormalizingFormatter.sanitize`: digits, `*`, `#`, `+`), since its text is the
  sender's and it is called as a number. The file is another's, so it is read
  in step with its length and no more is taken than a screen shows (`VCard.maxContacts`, 10,
  and `VCard.maxValues`, 10 numbers of each - the limits the core keeps too when it writes a
  card anew, and a card written here holds no more).
- **Share** in the bubble's menu hands all files of the message to the share sheet.

Where files are not drawn - the list of conversations (chats, SMS, groups, drafts), a quote,
the bar above the field, the watch - a message of files is a line (`attachmentsLine`): the
kind, a document or a file with its name, or "N attachments". A watch shows that line above the
text and offers no picking, recording, viewing or playing.

In the rows of chats, SMS and groups the line has before it the thumbnail of the first ready
picture or video of the last message (`ConversationPreviewThumbnail`), as messengers show it:
a square as tall as a line of the preview's own text, with rounded corners, its place kept and
filled with a plain surface until the thumbnail is on the device, so that its arrival moves
neither the text nor the row. It is decoration, hidden from a screen reader: the line says what
the message is in words. It asks for nothing: the row on screen has the last messages of its
conversation fetched ahead, and the thumbnail is drawn once it comes
(`AttachmentsRepository.thumbnails`).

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

- **Media** - pictures and videos as a grid of the bubble's tiles (`AttachmentTile`, told to stay
  on thumbnails, `drawsFile: false`: no file is drawn and a GIF does not play there); a tap opens
  the viewer on the tile, paging over what the tab has loaded.
- **Files** - documents, voice messages, audio files, contacts and other files, each drawn as in
  a bubble (`MessageAttachmentFile`: the row, the voice and audio rows, the contact row), at the
  width of the list (`AttachmentsWidthScope`), with the day and the time of its message beside it.

Both tabs are cut into months of the device's calendar by the date of the message, each under a
heading with the month and the year (`monthsOf`, `AppTime.monthYearFormat`).

A page is read as its tab's list comes within 500 pixels of its end. A tab that could not be read
- the socket down, the conversation's channel not joined, a refusal - says so with Retry, never
as an empty list; a next page that failed keeps the list and offers Retry at its end, and is
asked for again by Retry alone: the list is still at its end then, and asked for from the
view it would be asked for at every frame.

## Storage on the device

- **The cache** of received files and of the sender's own sent ones: a folder under the
  temporary directory, a file and a thumbnail per attachment id, `.copies`, the copies made of
  files under their own names for other apps (a folder per attachment id), and `.stream`, the
  player's cache, where what a player or a head read of a file is kept in pieces (at most 256 MB,
  `AttachmentsRepository.playerCacheMaxBytes`). Whether a file is there is the file itself, never a
  row; a download is written under another name and renamed when whole. The files of a deleted
  message are removed with it, Clear removes everything, and so does sign-out, through the same
  wipe (`AttachmentsRepository.wipeFolder`): the player's cache is emptied through itself and
  its folder left to it, since it stays open in the process. A download, a head or a thumbnail
  that runs while its files are removed puts nothing back, and what it wrote into the player's
  cache meanwhile goes. A file is named by the id alone, and the media framework of iOS tells a
  format by the end of a name and opens no file without one: there the players of a video and
  of a sound, and the maker of a video's thumbnail, get the file through
  `AttachmentsRepository.playable` - a relative link in `.named` inside the cache that ends as
  the attachment's own name does, else as its type says, a video as `mp4` when neither tells.
  The links are not counted or trimmed, and go with a wipe. The last use of a file is its modification time, moved when it is
  asked for; `AttachmentsRepository.trim` first makes the file of what the player's cache holds
  whole, then removes in one pass over the folder, pieces of the player's cache included, what
  was not used within the period (a month by default) and then, while the rest is over the
  size limit (2 GB by default, or none), what was used longest ago; before that it removes the
  copies made for other apps that are older than a day, and the files a download left half
  written (`.part` in the name) that nothing has written to for an hour: an app that ends in
  the middle of a download leaves one, and the next download takes a new name. It runs in every pass of the cleanup
  worker - at its start and every hour after, since an app that takes calls may run for days -
  and when the user changes either value.
- **The settings** ("Message attachments" in the settings list, a `SettingsFlavor` of the brand's
  config, shown where a kind of conversation the core has carries files, not on a watch): the
  two limits of fetching ahead, what the cache holds with Clear, its period and its size limit,
  each a row opening a sheet of steps. They are the device's (`AttachmentsSettingsRepository`,
  cleared at sign-out). Under the size of the cache a chart says what takes the space
  (`AttachmentsCacheUsageChart`, from `AttachmentsRepository.usage`): a thin bar split in
  proportion and, under it, each part by name with its size, in a fixed order and colour -
  videos, photos, audio, files, partly downloaded (the pieces of the player's cache), other
  (thumbnails, files whose message is gone, the copies made for other apps) - a part that takes nothing not drawn. The bar is
  hidden from a screen reader; each row is read as one line. While the cache is measured again
  after a change, only the size gives way to a spinner: the chart keeps the last measure, so the
  rows under it do not move.
- **Files of unsent messages**: under the application support directory, which the system
  does not purge.

## Changing the feature

**A kind of attachment.** A kind the core sends before the app knows it is shown as `file`
(`AttachmentKind.of`), so a new one is added where it is read:

- `AttachmentKind`, and its label and icon in `AttachmentKindView` (`attachment_kind_view.dart`),
  with the label in the six ARB files;
- `AttachSource` (`attach_menu.dart`) and `AttachmentPicker`, where a source gives it;
- `AttachmentPreparer.inspect` and `prepare`, how it is read and made;
- `AttachmentChecks.isMadeSmaller` and `floorOf`, and its weight in
  `SizedMessageShares` (`_weights`) when it is made smaller for an MMS;
- `MessageAttachmentFile` (`attachments_block.dart`), how a row draws it;
- `ConversationAttachmentsTab`, the tab of the media screen it is listed on.

**A kind of conversation.** The three kinds share the files' tables and classes, and each
names its own where only the key differs:

- a key column in `message_attachments` and in `outbox_attachments`, with its index and a
  migration (below);
- `AttachmentsDao._messageIdOf` and `_entryKeyOf`;
- `AttachmentsOutboxRepository._owner` and `senderOf`;
- a field in `OutboxAttachmentLimits` and a branch in `messageSizeOf`;
- a subscription in `AttachmentsPreloadWorker`;
- `ConversationMediaCubit._read` and the history call in `PhoenixChannelExt`
  (`extensions/phoenix_socket.dart`);
- a field in `MessagingConfig` and the wiring in `MessagingBloc`.

**A table.** A change to either table follows the `drift-schema-change` skill (schema
version, migration, schema dump, migration test) and
[`packages/data/AGENTS.md`](../../packages/data/AGENTS.md).

**Tests.** The workers and the queue of what is fetched ahead in
`test/features/messaging/services/` (`attachments_preload_worker_test.dart`,
`attachments_fetch_queue_test.dart`, ...); the preparer and the compressors in
`test/features/messaging/utils/`; the checks in
`test/features/messaging/models/attachment_checks_test.dart`; the steps and the fitting in
`attachment_shrinking_test.dart` and the shares of a message in `attachment_shares_test.dart`
beside it; the limits for a sender in `test/models/attachments_info_test.dart`; the player of
sounds in `widgets/attachment_playback_*_test.dart` and `utils/attachment_duration_test.dart` of
`test/features/messaging/`; the video player, the tile's thumbnail and the on-screen mark of a
tile in `widgets/attachment_media_player_test.dart`, `attachment_tile_thumbnail_test.dart` and
`attachment_on_screen_mark_test.dart` there, the file a large tile draws and an animation playing in
`attachment_tile_whole_file_test.dart`, which pictures move in `models/animated_picture_test.dart`; the thumbnail of a row in
`chat_conversations_tile_link_test.dart`; the repositories in `test/repositories/*attachments*`
(the player's cache in `attachments_player_cache_test.dart`, the head and the frame in
`attachments_head_thumbnail_test.dart`, what is on screen, the usage, the settings) and the
layout of a head in `test/utils/media_head_test.dart`; the cubits in
`test/features/messaging/*cubit_attachments_test.dart` and
`attachments_settings/attachments_settings_cubit_test.dart`; when the settings row is shown in
`test/data/settings_mapper_test.dart` and `test/features/settings/settings_watch_test.dart`; the
screens in the `*_semantics_test.dart` of the bar and the bubble
(`attachments_semantics_test.dart`), the voice panel, the media screen and the settings of
attachments; the tables in `packages/data/app_database/test/attachments_dao_test.dart`.

## Backend media processing (Stage 2)

Planned, and put off for the first release. The decision and the outline are in the ticket:
<https://youtrack.portaone.com/issue/WT-2520#focus=Comments-90-1929430.0-0>.

Today the backend does not parse or convert media. The sending client does all the work on a
file: it makes a picture and a video smaller, converts a sound for an MMS, fits the files of
an MMS into the size of the message, makes the thumbnail and the preview, and leaves out what
the original said of itself. The core checks the size and the type of a file by its first
bytes, stores it as it came (a contact card apart) and serves it by a link. That was chosen
to bring attachments out without a media pipeline on the server, and it has a price that
stays until Stage 2:

- every platform converts with its own tools - a picture, a video, a sound for an MMS - so
  the result differs between Android, iOS and their vendors, a format one device reads
  another does not, and the app carries three forked plugins for it;
- the conversion runs on the user's phone: it takes time and battery, and the system may
  interrupt it when the app leaves the front;
- the core trusts everything a client says of a file beside the file itself: the thumbnail,
  the blurred preview (a thumbhash), the width and the height of a picture or a video, the
  length of a video or a sound, the waveform of a voice message. It makes none of them and
  checks none against the file, so another client or a script can send anything, and a
  client that makes none of them leaves the readers without (the thumbnail, under "Until
  Stage 2" of the next section);
- what the server does not make, every reader makes again for itself or goes without: a
  thumbnail is made on the device for a picture or a video that came with none, while a
  voice message that came with no waveform is drawn with a flat one, and the length of a
  sound that came with none is known only once it is played.

In Stage 2 the backend processes media: it takes a file much as it was picked, makes the
forms a message needs of it (the copy that fits an MMS, the thumbnail, the preview), leaves
the metadata out itself and answers for what readers get. As the ticket sets out, the
processing does not run inside the core: a converter parses files from anyone, an incoming
MMS from any number included, so it is a worker of its own in a locked-down container, which
the core hands a file to and takes the result from, with no access to the file store, the
database or any secret, and a new process with a time limit for every file.

What on this page follows from the backend not processing media, and goes or shrinks with
Stage 2:

- [Picking](#picking): a file is counted, before any work, by what the device can make of it,
  and a sound the device cannot convert is refused for a message that has a size;
- [Sending](#sending): "Preparing" (compression and conversion on the device, the differences
  between the encoders of Android and iOS), "Fitting a message with a size" (the files of an
  MMS sharing its size, the failures `too_large` and `not_converted`), "What was made is
  measured" and "A conversion the app ended in";
- [Sending](#sending): a failed message with a size that gets more files has its kept files
  made again on the device;
- [Receiving and showing](#receiving-and-showing): a picture or a video that came with no
  thumbnail - the media of an incoming MMS, the file of another client - gets one made on
  the device, a video's from the head of its file read by a link;
- [Redesign / in progress](#redesign--in-progress): the entries under "Until Stage 2".

The protocol was shaped for it: `status` of an attachment is kept though it is always `ready`
for what a client uploads, the kinds and the statuses are open sets, and a status this build
does not know is shown as a placeholder until the file is ready. Not designed yet: which
conversions move and in what order, and what a client still does before an upload. The
settings by which the core tells a client how to compress (`AttachmentsInfo`) stay in use
until then.

## Redesign / in progress

- **Until Stage 2.** What follows from the backend not processing media
  ([Backend media processing (Stage 2)](#backend-media-processing-stage-2)):
  - **A thumbnail is the sending client's, taken on trust.** The core does not look into one:
    it holds it to 64 KB and takes its width and height as the client said them. Our own app
    makes it 320 pixels a side; another client, or a script, can send anything of that weight,
    which is why every reader decodes it within a bound (`AttachmentTile.thumbnailDecodeSide`).
    In Stage 2 the backend makes the thumbnail, or checks the one it is given, and its size
    in pixels is then the backend's to guarantee; the bound in the app stays as a second line.
  - The steps a sound and a video go down by for an MMS, the weights of the shares and the
    floor of a picture (`ImageShrinking.floorBytes`) are first values, tried on an emulator only.
  - A picture or a video made smaller keeps the name it was picked under: a HEIC photo sent as
    a JPEG keeps its name. Only a converted sound is renamed (`song.mp3` goes as `song.m4a`,
    `PreparedAttachment.extension`).
  - Where the platform's player has no cache, a video's thumbnail read by a link that fails for
    a reason that passes (the network) is marked as not to be made all the same, since the plugin
    answers no frame in both cases; it is tried again only after the mark goes (the period of the
    cache, Clear, sign-out).
  - The fork of `v_video_compressor` (the next entry) is there only because the app converts
    video itself.
- **The forks are named by commits, not tags yet.** Three plugins come from
  `portaone/porta-flutter-plugins` (`dependency_overrides` in `pubspec.yaml`):
  `v_video_compressor`, our fork of the plugin, and the two platform sides of `video_player`
  with the player's cache (`video_player_android`, `video_player_avfoundation`). The ref of
  each is the commit its pull request there stands at: a new commit to a fork means a new ref
  here and a new `pubspec.lock`, and once the forks are merged the refs become tags. To work
  on a fork, point its entry at a local clone with `path:` for the time.
- Files in a whole conversation deleted (a chat, an SMS conversation) or cleared (a group) stay
  in the cache until sign-out; the folders of unsent messages of a deleted group go with the
  next pass of the cleanup worker.
- The settings of attachments are a screen of their own beside "Storage & cache" for now: the
  two are to be merged in a later step, with the players, which change elsewhere meanwhile.
- The play button, the slider and the spoken length of a sound are copies of the voicemail
  player's, kept inside this feature. The voicemail and the call recordings play through the
  app's shared playback service (`lib/services/audio_playback/`), which knows nothing of the
  sounds of messages: the two are to be made one, with this feature's way of reading a sound
  (the platform player's own cache, not a local proxy) as the one to keep.
- Values to confirm: when the cleanup runs (the start of a sign-in and a change of a value);
  the steps of the sheets; that a VPN alone takes the mobile limit.
- After Clear, a tile or a row that stays on screen gets nothing fetched again: the worker asks
  when something comes on screen, and nothing on screen changed. It is fetched when it leaves
  and comes back, or is opened.
- "On screen" has the margin of the list's `cacheExtent` (500 pixels in the message lists), so
  a little more than what is seen is fetched ahead; whether that margin is right is to be seen
  on a phone.
- The values of the queue are first values: 30 seconds with nothing coming before a download
  fails, 10 minutes before a job gives its slot back, 3 tries of a job that failed for the
  network.
- The media of a conversation: no way from an item to its message; the viewer pages over what
  the tab has loaded and asks for no more; no arrangement of its own on a watch; not tried on a
  device yet.
- The viewer's gestures lack what a system gallery has: a zoomed pan stops when the finger
  lifts (no momentum), the edges hold hard (no rubber band) and so does 5x, there is no
  double-tap-and-drag zoom with one finger, and the header stays solid during a drag to
  close. A pinch has been checked by widget tests only, not yet by hand on a phone.
- iOS has been built and run on a simulator only; nothing here was tried on a real iPhone.
- Known limits: no transfer in the background and no resume of a download; a video played by
  the streaming player (the build setting above) is not kept.
