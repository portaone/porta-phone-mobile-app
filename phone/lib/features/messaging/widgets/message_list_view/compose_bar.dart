import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/extensions/theme.dart';
import 'package:webtrit_phone/features/messaging/models/animated_picture.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_checks.dart';
import 'package:webtrit_phone/features/messaging/models/notifications.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_preparer.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_picker.dart';
import 'package:webtrit_phone/features/messaging/utils/vcard.dart';
import 'package:webtrit_phone/features/messaging/utils/voice_recorder.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../attachments/attachment_kind_view.dart';
import '../choose_contact.dart';
import 'attach_menu.dart';
import 'compose_controller.dart';
import 'message_text_field.dart';
import 'voice_panel.dart';

final _logger = Logger('ComposeBar');

/// The bar a message is written in, the same for every kind of conversation:
/// what the message answers, changes or passes on ([exchange]), the files
/// picked for it, and the field of [compose] with the control that attaches
/// files before it.
///
/// Picking is the bar's own: it offers the sources the conversation takes
/// ([attachments]), makes the app's copy of what was picked, checks it
/// before any work and puts it into [compose]. A file picked and never sent
/// is removed when it is taken off, and with the bar.
///
/// So is the recording of a voice message ([onSendVoice]): the microphone
/// stands where the send arrow does while there is nothing to send, and the
/// panel the recording runs in takes the place of the field.
class ComposeBar extends StatefulWidget {
  const ComposeBar({
    required this.compose,
    required this.onSend,
    this.onChanged,
    this.maxLength,
    this.exchange,
    this.showField = true,
    this.attachments,
    this.onSendVoice,
    this.onNotify,
    this.contactExtensions = true,
    super.key,
  });

  final ComposeController compose;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final int? maxLength;

  /// The bar above the field while a message is answered, changed or passed
  /// on; null when the text is a message of its own.
  final Widget? exchange;

  /// False while there is nothing to write: a message passed on goes as it is,
  /// confirmed from [exchange].
  final bool showField;

  /// What a message written here may carry and its limits; null where it
  /// carries no files, and the attach control is then not there.
  final AttachmentsInfo? attachments;

  /// Sends a voice message recorded here: a message of its own, with no text
  /// of the field and no other file. Null where none can be sent.
  final ValueChanged<ComposeAttachment>? onSendVoice;

  /// Says to the user why a picked file was not taken.
  final ValueChanged<MessagingNotification>? onNotify;

  /// Whether a contact sent from here carries the extension of the office it
  /// is in. In a chat the recipient is a colleague, who calls by it; an SMS or
  /// a group goes outside, where an extension is of no use, so its contacts
  /// carry full numbers only.
  final bool contactExtensions;

  @override
  State<ComposeBar> createState() => _ComposeBarState();
}

class _ComposeBarState extends State<ComposeBar> {
  // Read when a file is first picked, recorded or taken off, not with the
  // bar: a conversation that carries no files needs none of them, and the
  // end of the bar is no moment to look one up.
  AttachmentsOutboxRepository? _attachmentsOutboxRepositoryRead;
  AttachmentsOutboxRepository get _attachmentsOutboxRepository =>
      _attachmentsOutboxRepositoryRead ??= context.read<AttachmentsOutboxRepository>();
  AttachmentPicker get _picker => context.read<AttachmentPicker>();
  AttachmentPreparer get _preparer => context.read<AttachmentPreparer>();

  /// Picked files are being copied and read: a large video takes a while.
  bool _taking = false;

  /// The voice message being recorded: the id of the file it becomes and the
  /// file itself. Null while the field is shown.
  ({String id, File target})? _voice;

  @override
  void dispose() {
    // Files picked and never sent have no row and nobody else to remove them,
    // nor has a recording the bar goes from under. Nothing was picked or
    // recorded here while the repository was never read.
    final files = _attachmentsOutboxRepositoryRead;
    if (files != null) {
      files.discardPicked(widget.compose.attachments);
      final voice = _voice;
      if (voice != null) files.removeFiles(voice.id);
    }
    super.dispose();
  }

  static const _voiceContentType = 'audio/mp4';

  /// How long a voice message recorded here may run: what the core says a
  /// sound may last, and where a message has a size, what fits it at the
  /// bitrate a voice is recorded at - whichever ends first. The recording
  /// stops by itself there, and what was recorded stays to be sent.
  Duration? get _longestVoice {
    final limits = widget.attachments;
    final maxDurationMs = limits?.maxAudioDurationMs;
    final maxMessageSize = limits?.maxMessageSize;
    final byCore = maxDurationMs != null ? Duration(milliseconds: maxDurationMs) : null;
    final bySize = maxMessageSize != null ? VoiceRecorder.longestWithin(maxMessageSize) : null;
    if (byCore == null || bySize == null) return byCore ?? bySize;
    return byCore < bySize ? byCore : bySize;
  }

  /// Sends what is written. Where a message has a size and the picked files
  /// do not fit one, they would go as several - each charged for, so it is
  /// done only once the user has agreed; refused, everything stays in the bar.
  Future<void> _send() async {
    // Not while picked files are still being copied: what has appeared so far
    // would go and the rest stay in the bar, and where the user is asked
    // about several messages, more would go than were agreed to.
    if (_taking) return;
    final limits = widget.attachments;
    if (limits != null) {
      final checks = AttachmentChecks(limits);
      final count = checks.messagesOf(widget.compose.attachments).length;
      if (checks.asksBeforeSplitting && count > 1) {
        final l10n = context.l10n;
        final agreed = await ConfirmDialog.show(
          context,
          title: l10n.messaging_MessageListView_splitConfirmTitle(count),
          content: l10n.messaging_MessageListView_splitConfirmContent,
          confirmLabel: l10n.messaging_MessageListView_splitConfirmSend,
          cancelLabel: l10n.messaging_MessageListView_splitConfirmCancel,
        );
        if (agreed != true || !mounted) return;
      }
    }
    widget.onSend();
  }

  /// Whether the conversation takes voice messages, so the bar has the
  /// microphone.
  bool get _offersVoice {
    final limits = widget.attachments;
    return widget.onSendVoice != null && limits != null && limits.allows(AttachmentKind.voice);
  }

  /// A voice message goes alone, with nothing it would answer or change: the
  /// microphone stays in its place while a reply or an edit is open, turned
  /// off, so the end of the bar is not an empty slot.
  bool get _mayRecordVoice => widget.exchange == null && !_taking;

  /// Opens the voice panel, which starts recording, once the app may use the
  /// microphone. The microphone alone is asked for: the request the app
  /// makes on the way in asks for the camera and the contacts as well, which
  /// a voice message has no use for. Nothing of the panel is there while the
  /// prompt is up, so no time runs under it.
  Future<void> _recordVoice() async {
    final permissions = context.read<AppPermissions>();
    if (!await permissions.isPermissionGranted(Permission.microphone) &&
        await permissions.requestMicrophonePermission() != PermissionStatus.granted) {
      widget.onNotify?.call(const MicrophoneDeniedNotification());
      return;
    }
    if (!mounted) return;

    // Recorded straight into the folder of the file it becomes.
    final id = const Uuid().v4();
    setState(() => _voice = (id: id, target: _attachmentsOutboxRepository.voiceTarget(id)));
  }

  Future<void> _sendVoice(String id, VoiceRecording recording) async {
    setState(() => _voice = null);
    // A recording goes alone in its message. Where a message has a size the
    // recording stopped by itself in time ([_longestVoice]); checked all the
    // same, since the stop is counted and this is measured.
    final limits = widget.attachments;
    final size = await _sizeOf(recording.file);
    if (limits != null && limits.maxMessageSize != null) {
      final refusal = AttachmentChecks(limits).refusalOf(
        AttachmentKind.voice,
        size: size,
        durationMs: recording.duration.inMilliseconds,
        contentType: _voiceContentType,
      );
      if (refusal != null) {
        await _attachmentsOutboxRepository.removeFiles(id);
        widget.onNotify?.call(AttachmentRefusedNotification(refusal, recorded: true));
        return;
      }
    }
    widget.onSendVoice?.call(
      ComposeAttachment(
        id: id,
        kind: AttachmentKind.voice,
        fileName: 'voice.m4a',
        sourcePath: _attachmentsOutboxRepository.relative(id, AttachmentsOutboxRepository.voiceSourceName),
        file: recording.file,
        size: size,
        contentType: _voiceContentType,
        durationMs: recording.duration.inMilliseconds,
        waveform: recording.waveform,
      ),
    );
  }

  void _closeVoice(String id, {bool failed = false}) {
    setState(() => _voice = null);
    _attachmentsOutboxRepository.removeFiles(id);
    if (failed) widget.onNotify?.call(const VoiceRecordingFailedNotification());
  }

  Future<void> _attach() async {
    final limits = widget.attachments;
    if (limits == null) return;

    final source = await AttachMenu.show(context, AttachSource.offeredBy(limits));
    if (source == null || !mounted) return;
    if (source == AttachSource.cameraPhoto || source == AttachSource.cameraVideo) {
      if (!await _mayUseCamera(withSound: source == AttachSource.cameraVideo) || !mounted) return;
    }

    final maxVideoDurationMs = limits.maxVideoDurationMs;
    final List<PickedFile> picked;
    try {
      picked = switch (source) {
        AttachSource.gallery => await _picker.pickMedia(),
        AttachSource.cameraPhoto => [?await _picker.takePhoto()],
        AttachSource.cameraVideo => [
          ?await _picker.recordVideo(
            maxDuration: maxVideoDurationMs != null ? Duration(milliseconds: maxVideoDurationMs) : null,
          ),
        ],
        AttachSource.file => await _picker.pickFiles(),
        AttachSource.contact => [?await _pickContact()],
      };
    } catch (e, s) {
      // A picker that could not open - a permission refused, no camera.
      CrashlyticsUtils.recordError(e, stack: s, reason: 'ComposeBar: pick from ${source.name}');
      widget.onNotify?.call(const AttachmentUnreadableNotification());
      return;
    }
    if (!mounted || picked.isEmpty) return;

    final picker = _picker;
    setState(() => _taking = true);
    try {
      await _take(picked, limits);
    } finally {
      // The app has its own copies now, or has refused the files.
      await picker.forget();
      if (mounted) setState(() => _taking = false);
    }
  }

  /// Asks for what a camera entry needs and for nothing else of the app's
  /// permissions: the camera for a photo, the camera and the microphone for
  /// a video. Without the camera nothing is opened and the user is told. The
  /// microphone is asked for and not insisted on: the system camera records
  /// with its own on Android, and on iOS the video is then a silent one.
  Future<bool> _mayUseCamera({required bool withSound}) async {
    final permissions = context.read<AppPermissions>();
    if (await permissions.requestCameraPermission() != PermissionStatus.granted) {
      widget.onNotify?.call(const CameraDeniedNotification());
      return false;
    }
    if (withSound) await permissions.requestMicrophonePermission();
    return true;
  }

  /// Takes [picked] into the message being written: the app's own copy of
  /// each from here on - what a picker hands over is not there to stay -
  /// read by the platform and checked against [limits] before any work.
  Future<void> _take(List<PickedFile> picked, AttachmentsInfo limits) async {
    final checks = AttachmentChecks(limits);
    // Read before the first await: the bar may be gone by the next file, and
    // a gone widget's context looks nothing up.
    final preparer = _preparer;
    AttachmentRefusal? refused;
    var unreadable = false;

    for (final file in picked) {
      final result = await _takeOne(file, checks, preparer);
      // The bar went while the file was being taken: nothing more is.
      if (result == null) return;
      refused ??= result.refusal;
      if (result.unreadable) unreadable = true;
      if (result.taken case final taken?) widget.compose.addAttachment(taken);
    }

    if (refused != null) widget.onNotify?.call(AttachmentRefusedNotification(refused));
    if (unreadable) widget.onNotify?.call(const AttachmentUnreadableNotification());
  }

  /// Takes one picked [file], as [_take] says: answers the file for the
  /// message, or why it is not taken; null when the bar went meanwhile.
  Future<({ComposeAttachment? taken, AttachmentRefusal? refusal, bool unreadable})?> _takeOne(
    PickedFile file,
    AttachmentChecks checks,
    AttachmentPreparer preparer,
  ) async {
    if (!checks.limits.allows(file.kind)) {
      return (taken: null, refusal: AttachmentRefusal.kindNotAllowed, unreadable: false);
    }
    final id = const Uuid().v4();
    try {
      return await _takeAs(id, file, checks, preparer);
    } catch (e, s) {
      // The copy was not made or not read - no room left on the device, the
      // picked file gone from under the picker. What was written of it goes,
      // the file is said as one that cannot be read, and the next is taken.
      // The error's kind alone is logged: its text may carry the file's name.
      _logger.warning('A picked file was not taken: ${e.runtimeType}', null, s);
      await _attachmentsOutboxRepository.removeFiles(id);
      return mounted ? (taken: null, refusal: null, unreadable: true) : null;
    }
  }

  /// [_takeOne] of a file the conversation takes, into the folder [id].
  Future<({ComposeAttachment? taken, AttachmentRefusal? refusal, bool unreadable})?> _takeAs(
    String id,
    PickedFile file,
    AttachmentChecks checks,
    AttachmentPreparer preparer,
  ) async {
    final sourcePath = await _attachmentsOutboxRepository.adoptPicked(id, file.name, file.read());
    final source = _attachmentsOutboxRepository.file(sourcePath);

    // Where a message has a size a sound goes only converted: asked first,
    // so that one the device cannot convert is refused for its format, and
    // before any work.
    final converted = checks.goesOnlyConverted(file.kind);
    final convertible = !converted || await preparer.canConvertSound(source);

    var facts = const AttachmentFacts();
    if (convertible) {
      try {
        facts = await preparer.inspect(file.kind, source);
      } on AttachmentNotPrepared {
        await _attachmentsOutboxRepository.removeFiles(id);
        return (taken: null, refusal: null, unreadable: true);
      }
    }
    final size = await source.length();
    final contentType = _contentTypeOf(file, facts);
    final refusal = checks.refusalOf(
      file.kind,
      size: size,
      durationMs: facts.durationMs,
      contentType: contentType,
      convertible: convertible,
    );
    if (refusal != null || !mounted) {
      await _attachmentsOutboxRepository.removeFiles(id);
      if (!mounted) return null;
      return (taken: null, refusal: refusal, unreadable: false);
    }

    return (
      taken: ComposeAttachment(
        id: id,
        kind: file.kind,
        fileName: file.name,
        sourcePath: sourcePath,
        file: source,
        size: size,
        contentType: contentType,
        width: facts.width,
        height: facts.height,
        durationMs: facts.durationMs,
      ),
      refusal: null,
      unreadable: false,
    );
  }

  /// What the picked [file] is taken to be. Whether a picture moves, and so
  /// goes as it came, is what its bytes say ([AttachmentFacts.contentType]):
  /// its name is not believed in that - a picture named as a GIF is as often
  /// a WebP, and one named as a WebP as often does not move - so a name that
  /// says a format that moves says nothing of a picture found still.
  static String? _contentTypeOf(PickedFile file, AttachmentFacts facts) {
    if (file.kind != AttachmentKind.image) return file.contentType;
    return facts.contentType ?? (AnimatedPicture.mayMove(file.contentType) ? null : file.contentType);
  }

  /// The size of a picked file; a file gone from under the bar counts as none.
  static Future<int> _sizeOf(File file) async {
    try {
      return await file.length();
    } on FileSystemException {
      return 0;
    }
  }

  /// Lets the user choose a contact of the phone or of the directory, and
  /// makes its card: the name and the numbers, to be called by who gets it -
  /// the extension among them only where [ComposeBar.contactExtensions].
  ///
  /// The address books are those of the contacts section, one at a time, and
  /// the list opens on the book that section would open on: a person looks
  /// for somebody here where they would find them there. Switching here is
  /// for this one choice and is not remembered.
  Future<PickedFile?> _pickContact() async {
    final contactsRepository = context.read<ContactsRepository>();
    final contactsTab = context.read<FeatureAccess>().bottomMenuConfig.getTabEnabled<ContactsBottomMenuTab>();
    final sourceTypes = contactsTab?.contactSourceTypes ?? const <ContactSourceType>[];
    final remembered = context.read<ActiveContactsListRepository>().getSourceType();
    // An installation without a contacts section offers no book of its own;
    // the directory is what the other choosers of a contact list then.
    final sourceType = sourceTypes.shown(remembered) ?? ContactSourceType.external;
    final presence = PresenceViewParams.of(context);
    final contact = await showDialog<Contact>(
      context: context,
      builder: (_) => PresenceViewParams(
        hybridPresenceSupport: presence.hybridPresenceSupport,
        blfViaSipSupport: presence.blfViaSipSupport,
        presenceViaSipSupport: presence.presenceViaSipSupport,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 1, sigmaY: 1),
          child: Dialog(
            insetPadding: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ChooseContact(
                contactsRepository: contactsRepository,
                sourceType: sourceType,
                sourceTypes: sourceTypes,
              ),
            ),
          ),
        ),
      ),
    );
    if (contact == null) return null;

    final card = VCardContact(
      name: contact.displayTitle,
      numbers: [
        for (final phone in contact.phones)
          if (widget.contactExtensions || phone.label != kContactExtLabel) phone.number,
      ],
      emails: [for (final email in contact.emails) email.address],
    );
    final bytes = VCard.write(card);
    return PickedFile(
      name: VCard.fileNameOf(card),
      read: () => Stream.value(bytes),
      kind: AttachmentKind.contact,
      contentType: VCard.contentType,
    );
  }

  void _remove(ComposeAttachment attachment) {
    widget.compose.removeAttachment(attachment.id);
    _attachmentsOutboxRepository.discardPicked([attachment]);
  }

  @override
  Widget build(BuildContext context) {
    final compose = widget.compose;
    final offers = widget.attachments != null;

    return ListenableBuilder(
      listenable: compose,
      builder: (context, _) {
        final attachments = compose.attachments;
        final voice = _voice;
        return Column(
          // The bar is as tall as what it holds; a scaffold offers its bottom bar
          // the whole height of the screen.
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: _exchangeTransition,
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeOut,
              child: widget.exchange ?? const SizedBox(),
            ),
            if (_taking) const LinearProgressIndicator(minHeight: 2),
            if (attachments.isNotEmpty) _PickedFiles(attachments: attachments, onRemove: _remove),
            if (voice != null)
              _VoiceRecording(
                key: ValueKey(voice.id),
                target: voice.target,
                maxDuration: _longestVoice,
                onSend: (recording) => _sendVoice(voice.id, recording),
                onCancel: () => _closeVoice(voice.id),
                onFailed: () => _closeVoice(voice.id, failed: true),
              )
            else if (widget.showField)
              MessageTextField(
                controller: compose.input,
                onSend: _send,
                sendEnabled: !_taking,
                onChanged: widget.onChanged,
                maxLength: widget.maxLength,
                sendableEmpty: attachments.isNotEmpty,
                leading: offers ? _AttachButton(onPressed: _taking ? null : _attach) : null,
                trailing: _offersVoice ? _VoiceButton(onPressed: _mayRecordVoice ? _recordVoice : null) : null,
              ),
          ],
        );
      },
    );
  }

  static Widget _exchangeTransition(Widget child, Animation<double> animation) {
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.linear)),
      child: SizeTransition(sizeFactor: animation, child: child),
    );
  }
}

/// The microphone of the bar: off while a call has the real one.
class _VoiceButton extends StatelessWidget {
  const _VoiceButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final inCall = context.select<CallBloc, bool>((bloc) => bloc.state.isActive);
    return VoiceRecordButton(onPressed: inCall ? null : onPressed);
  }
}

/// The voice panel of the bar, told what interrupts a recording: a call, and
/// the app leaving the front.
class _VoiceRecording extends StatelessWidget {
  const _VoiceRecording({
    required this.target,
    required this.maxDuration,
    required this.onSend,
    required this.onCancel,
    required this.onFailed,
    super.key,
  });

  final File target;
  final Duration? maxDuration;
  final ValueChanged<VoiceRecording> onSend;
  final VoidCallback onCancel;
  final VoidCallback onFailed;

  @override
  Widget build(BuildContext context) {
    final inCall = context.select<CallBloc, bool>((bloc) => bloc.state.isActive);

    return ValueListenableBuilder<AppLifecycleState?>(
      valueListenable: context.read<AppLifecycle>().state,
      builder: (context, lifecycle, _) => VoicePanel(
        recorder: context.read<VoiceRecorder>(),
        target: target,
        maxDuration: maxDuration,
        interrupted: inCall || isAppLifecycleAway(lifecycle),
        onSend: onSend,
        onCancel: onCancel,
        onFailed: onFailed,
      ),
    );
  }
}

class _AttachButton extends StatelessWidget {
  const _AttachButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      label: context.l10n.messaging_SemanticsLabel_attach,
      identifier: messageAttachId,
      child: IconButton(
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: kMinInteractiveDimension, minHeight: kMinInteractiveDimension),
        icon: Icon(Icons.attach_file, size: 24, color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

/// The files picked for the message being written, each with the control
/// that takes it off again.
class _PickedFiles extends StatelessWidget {
  const _PickedFiles({required this.attachments, required this.onRemove});

  final List<ComposeAttachment> attachments;
  final ValueChanged<ComposeAttachment> onRemove;

  static const double _side = 72;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SemanticId(
      identifier: messagePickedFilesId,
      child: Container(
        height: _side + _PickedFile.overhang + 16,
        color: colorScheme.surface.withAlpha(200),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          itemCount: attachments.length,
          separatorBuilder: (context, index) => const SizedBox(width: 4),
          itemBuilder: (context, index) => _PickedFile(attachment: attachments[index], side: _side, onRemove: onRemove),
        ),
      ),
    );
  }
}

class _PickedFile extends StatelessWidget {
  const _PickedFile({required this.attachment, required this.side, required this.onRemove});

  final ComposeAttachment attachment;
  final double side;
  final ValueChanged<ComposeAttachment> onRemove;

  /// How far the remove mark stands out of the corner of the file, so that
  /// it lies on the corner and not over the middle of a small picture.
  static const double overhang = 8;
  static const double _removeMark = 22;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pixels = (side * MediaQuery.devicePixelRatioOf(context)).round();
    final face = _PickedFileFace(kind: attachment.kind, name: attachment.fileName, failed: attachment.failed);

    return SizedBox(
      width: side + overhang,
      height: side + overhang,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            bottom: 0,
            width: side,
            height: side,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: attachment.kind == AttachmentKind.image
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        // Decoded at the size it is shown: a photo of a phone
                        // is tens of megabytes decoded whole.
                        Image.file(
                          attachment.file,
                          fit: BoxFit.cover,
                          cacheWidth: pixels,
                          excludeFromSemantics: true,
                          errorBuilder: (context, error, stack) => face,
                        ),
                        // The file its message failed for: the one to take off.
                        if (attachment.failed)
                          ColoredBox(
                            color: theme.overMediaScrim,
                            child: Icon(Icons.error_outline, color: colorScheme.errorContainer),
                          ),
                      ],
                    )
                  : face,
            ),
          ),
          // A small mark on the corner; the square around it answers too, as
          // a target of the least size.
          Positioned(
            top: 0,
            right: 0,
            width: kMinInteractiveDimension,
            height: kMinInteractiveDimension,
            child: SemanticAction(
              label: context.l10n.messaging_SemanticsLabel_removeAttachment(attachment.fileName),
              identifier: messagePickedFileRemoveId,
              child: IconButton(
                onPressed: () => onRemove(attachment),
                padding: EdgeInsets.zero,
                alignment: Alignment.topRight,
                icon: SizedBox.square(
                  dimension: _removeMark,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: colorScheme.inverseSurface, shape: BoxShape.circle),
                    child: Icon(Icons.close, size: 14, color: colorScheme.onInverseSurface),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A picked file that is not shown as a picture: the icon of its kind over
/// its name, and in the error colours with the error mark in place of the
/// icon when its message failed for it.
class _PickedFileFace extends StatelessWidget {
  const _PickedFileFace({required this.kind, required this.name, this.failed = false});

  final AttachmentKind kind;
  final String name;
  final bool failed;

  /// The most letters of a name a face shows on its one line.
  static const _nameLength = 9;

  /// The name on one line with its middle cut out: the end of a name says
  /// what the file is.
  static String shortName(String name) {
    if (name.length <= _nameLength) return name;
    const tail = 5;
    return '${name.substring(0, _nameLength - tail - 1)}\u2026${name.substring(name.length - tail)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = failed ? colorScheme.onErrorContainer : null;

    return ColoredBox(
      color: failed ? colorScheme.errorContainer : colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: [
            Icon(failed ? Icons.error_outline : kind.icon, color: color),
            Text(
              shortName(name),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
