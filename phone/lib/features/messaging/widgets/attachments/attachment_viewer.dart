import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/extensions/theme.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_actions.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_duration.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../messaging_popup_menu_item.dart';
import 'attachment_kind_view.dart';
import 'attachment_playback_button.dart';
import 'attachment_tile.dart';
import 'attachment_media_player.dart';
import 'zoomable_picture.dart';

/// What the menu of the viewer does with the file on the page.
enum _FileAction { download, saveToGallery, share }

/// The pictures and videos of a message, full screen, one page each.
///
/// A picture not on the device yet is downloaded when its page is shown, with
/// its thumbnail under the progress meanwhile. A video plays at once, from
/// its file when the device has it and from the core when it does not
/// ([AttachmentMediaPlayer]). The menu in the header keeps the file of the
/// page on the device, puts it into the gallery, or hands it to another app.
class AttachmentViewer extends StatefulWidget {
  const AttachmentViewer({
    required this.attachments,
    required this.initialIndex,
    required this.attachmentsRepository,
    required this.actions,
    this.playerOf = AttachmentMediaPlayer.of,
    this.soundTaken,
    this.soundTakenNow = false,
    super.key,
  });

  final List<MessageAttachment> attachments;
  final int initialIndex;
  final AttachmentsRepository attachmentsRepository;
  final AttachmentActions actions;

  /// Makes the player of a video page.
  final AttachmentMediaPlayerFactory playerOf;

  /// Whether something else has the sound - a call is active - each time it
  /// changes: a video that plays stops when it is taken, and none is started
  /// until it is free again.
  final Stream<bool>? soundTaken;

  /// The same as the viewer opens: a call may be under way already.
  final bool soundTakenNow;

  /// Opens the viewer over the whole screen on [opened] of [attachments];
  /// only the ready pictures and videos among them get a page.
  static Future<void> show(
    BuildContext context,
    List<MessageAttachment> attachments,
    MessageAttachment opened, {
    AttachmentMediaPlayerFactory playerOf = AttachmentMediaPlayer.of,
  }) {
    final media = [
      for (final attachment in attachments)
        if ((attachment.kind == AttachmentKind.image || attachment.kind == AttachmentKind.video) &&
            attachment.status == AttachmentStatus.ready)
          attachment,
    ];
    final index = media.indexWhere((attachment) => attachment.id == opened.id);
    if (index == -1) return Future.value();

    final attachmentsRepository = context.read<AttachmentsRepository>();
    final actions = context.read<AttachmentActions>();
    // A call takes the sound. Absent where no calls are made.
    final calls = context.readOrNull<CallBloc>();
    final soundTaken = calls?.stream.map((state) => state.isActive).distinct();
    // Clear under the viewer: a drag down fades its black page and shows the
    // conversation it was opened from.
    final clear = Theme.of(context).viewerBackground.withValues(alpha: 0);
    return showDialog<void>(
      context: context,
      // Over the conversation, in the navigator it is in, and so under the
      // call screen, which is a route of the same navigator: on the root one
      // the viewer would cover a call that comes in or is answered, with its
      // controls, until the user closed it.
      useRootNavigator: false,
      useSafeArea: false,
      barrierColor: clear,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: clear,
        child: AttachmentViewer(
          attachments: media,
          initialIndex: index,
          attachmentsRepository: attachmentsRepository,
          actions: actions,
          playerOf: playerOf,
          soundTaken: soundTaken,
          soundTakenNow: calls?.state.isActive ?? false,
        ),
      ),
    );
  }

  @override
  State<AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends State<AttachmentViewer> with SingleTickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  /// The page the pager last came to rest on. A picture is reset when the
  /// pager rests elsewhere, not when it is half way: a zoomed picture handed
  /// over to the next page is still in sight while it slides away.
  late int _rested = widget.initialIndex;

  /// The page whose picture is zoomed: the pager is then turned by that
  /// picture's pan alone, and does not take a drag of its own.
  int? _zoomedPage;

  /// How far a drag to close has moved the page, and what brings it back.
  final _dismissDrag = ValueNotifier<Offset>(Offset.zero);
  late final AnimationController _dismissBack = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..addListener(_onDismissBack);
  Offset _dismissFrom = Offset.zero;
  bool _closing = false;

  /// The id of the attachment a menu action runs on; null while none does.
  String? _busyWith;

  /// The header and the controls of a video are in sight; a tap on the page
  /// puts them away and brings them back.
  bool _chrome = true;

  MessageAttachment get _current => widget.attachments[_index];

  @override
  void dispose() {
    _dismissBack.dispose();
    _dismissDrag.dispose();
    _pages.dispose();
    super.dispose();
  }

  bool _onScrollEnd(ScrollEndNotification notification) {
    final page = _pages.hasClients ? _pages.page?.round() : null;
    if (page != null && page != _rested) {
      setState(() {
        _rested = page;
        if (_zoomedPage != page) _zoomedPage = null;
      });
    }
    return false;
  }

  void _onZoomChanged(int index, bool zoomed) {
    setState(() => _zoomedPage = zoomed ? index : (_zoomedPage == index ? null : _zoomedPage));
  }

  void _onDismissUpdate(Offset delta) {
    if (_closing) return;
    _dismissBack.stop();
    _dismissDrag.value += delta;
  }

  /// Closes the viewer when the drag went far enough down or was flung down;
  /// otherwise the page springs back.
  void _onDismissEnd(Velocity velocity) {
    if (_closing) return;
    final page = context.size ?? Size.zero;
    final drag = _dismissDrag.value;
    if (PictureZoom.shouldDismiss(drag: drag, velocity: velocity.pixelsPerSecond, page: page)) {
      _closing = true;
      Navigator.of(context).pop();
      return;
    }
    _dismissFrom = drag;
    unawaited(_dismissBack.forward(from: 0));
  }

  void _onDismissBack() {
    _dismissDrag.value = Offset.lerp(_dismissFrom, Offset.zero, Curves.easeOutCubic.transform(_dismissBack.value))!;
  }

  /// Runs [action] on the file of the page: brought to the device first when
  /// it is not there, with the progress in the header meanwhile.
  Future<void> _run(_FileAction action) async {
    if (_busyWith != null) return;
    final attachment = _current;
    final l10n = context.l10n;
    final snackBars = context.snackBars;
    setState(() => _busyWith = attachment.id);

    try {
      final file = await widget.attachmentsRepository.fetchFile(attachment.id);
      switch (action) {
        case _FileAction.download:
          snackBars.showSuccess(l10n.messaging_AttachmentViewer_downloaded);
        case _FileAction.saveToGallery:
          // Not saved where the user does not let the app into the gallery.
          if (await widget.actions.saveToGallery(file, attachment)) {
            snackBars.showSuccess(l10n.messaging_AttachmentViewer_savedToGallery);
          } else {
            snackBars.showError(l10n.messaging_AttachmentViewer_actionFailed);
          }
        case _FileAction.share:
          await widget.actions.share(file, attachment);
      }
    } catch (_) {
      snackBars.showError(l10n.messaging_AttachmentViewer_actionFailed);
    } finally {
      if (mounted) setState(() => _busyWith = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final busyWith = _busyWith;
    final count = widget.attachments.length;

    // A scaffold of its own: the outcome of a menu action is said in its
    // snack bar, over the viewer and not under it. The page is black in both
    // themes, as a picture is looked at, so the system bars get light icons.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // The black is drawn by the page itself, to fade under a drag to close.
        backgroundColor: theme.viewerBackground.withValues(alpha: 0),
        body: SemanticId(
          identifier: attachmentViewerId,
          child: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<Offset>(
                  valueListenable: _dismissDrag,
                  builder: (context, drag, _) => ColoredBox(
                    color: theme.viewerBackground.withValues(
                      alpha: PictureZoom.dismissOpacity(drag, MediaQuery.sizeOf(context)),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                // For the eye only: what it hides stays in the tree, so a
                // screen reader needs no such press and gets no nameless one.
                // A picture's double tap holds this tap for the double-tap
                // time at most; on a video page it fires at once.
                excludeFromSemantics: true,
                onTap: () => setState(() => _chrome = !_chrome),
                child: ValueListenableBuilder<Offset>(
                  valueListenable: _dismissDrag,
                  builder: (context, drag, child) => Transform.translate(offset: drag, child: child),
                  child: NotificationListener<ScrollEndNotification>(
                    onNotification: _onScrollEnd,
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: count,
                      // A zoomed picture pans; it turns the page itself past
                      // its edge.
                      physics: _zoomedPage == null ? null : const NeverScrollableScrollPhysics(),
                      onPageChanged: (index) => setState(() => _index = index),
                      itemBuilder: (context, index) {
                        final attachment = widget.attachments[index];
                        return attachment.kind == AttachmentKind.video
                            ? _VideoPage(
                                key: ValueKey(attachment.id),
                                attachment: attachment,
                                attachmentsRepository: widget.attachmentsRepository,
                                playerOf: widget.playerOf,
                                soundTaken: widget.soundTaken,
                                soundTakenNow: widget.soundTakenNow,
                                // The video of the page in front plays; one the
                                // user is only swiping past does not.
                                active: index == _index,
                                controls: _chrome,
                                onDismissUpdate: _onDismissUpdate,
                                onDismissEnd: _onDismissEnd,
                              )
                            : _PicturePage(
                                key: ValueKey(attachment.id),
                                attachment: attachment,
                                attachmentsRepository: widget.attachmentsRepository,
                                active: index == _rested,
                                onZoomChanged: (zoomed) => _onZoomChanged(index, zoomed),
                                onDismissUpdate: _onDismissUpdate,
                                onDismissEnd: _onDismissEnd,
                              );
                      },
                    ),
                  ),
                ),
              ),
              // Kept in the tree while out of sight: a screen reader still
              // finds the way out.
              IgnorePointer(
                ignoring: !_chrome,
                child: AnimatedOpacity(
                  opacity: _chrome ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [theme.overMediaScrim, theme.overMediaScrim.withValues(alpha: 0)],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            SemanticAction(
                              label: l10n.messaging_AttachmentViewer_close,
                              identifier: attachmentViewerCloseId,
                              child: IconButton(
                                onPressed: () => Navigator.of(context).pop(),
                                style: _overMediaButton(theme),
                                icon: const Icon(Icons.close),
                              ),
                            ),
                            Expanded(
                              child: count > 1
                                  ? Text(
                                      l10n.messaging_AttachmentViewer_position(_index + 1, count),
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        color: theme.overMediaContent,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            if (busyWith != null)
                              SizedBox.square(
                                dimension: kMinInteractiveDimension,
                                child: Center(
                                  child: ValueListenableBuilder<double?>(
                                    valueListenable: widget.attachmentsRepository.progressOf(busyWith),
                                    builder: (context, progress, _) => SizedBox.square(
                                      dimension: 24,
                                      child: CircularProgressIndicator(
                                        value: progress,
                                        strokeWidth: 3,
                                        color: theme.overMediaContent,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else
                              // The menu button marks its own node as a button with a
                              // menu state: without the merge the name would land on a
                              // separate node above the one that takes the press.
                              MergeSemantics(
                                child: Semantics(
                                  label: l10n.messaging_AttachmentViewer_menu,
                                  identifier: attachmentViewerMenuId,
                                  button: true,
                                  child: PopupMenuButton<_FileAction>(
                                    tooltip: l10n.messaging_AttachmentViewer_menu,
                                    icon: const Icon(Icons.more_vert),
                                    style: _overMediaButton(theme),
                                    position: PopupMenuPosition.under,
                                    onSelected: _run,
                                    itemBuilder: (context) => [
                                      // Nothing to bring for a file the device has.
                                      if (widget.attachmentsRepository.file(_current.id) == null)
                                        MessagingPopupMenuItem(
                                          identifier: attachmentViewerDownloadId,
                                          value: _FileAction.download,
                                          child: Text(l10n.messaging_AttachmentViewer_download),
                                        ),
                                      MessagingPopupMenuItem(
                                        identifier: attachmentViewerSaveToGalleryId,
                                        value: _FileAction.saveToGallery,
                                        child: Text(l10n.messaging_AttachmentViewer_saveToGallery),
                                      ),
                                      MessagingPopupMenuItem(
                                        identifier: attachmentViewerShareId,
                                        value: _FileAction.share,
                                        child: Text(l10n.messaging_AttachmentViewer_share),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A button of the header: a dark disc with a light icon, whatever the
  /// theme and whatever picture lies under it.
  static ButtonStyle _overMediaButton(ThemeData theme) =>
      IconButton.styleFrom(backgroundColor: theme.overMediaScrim, foregroundColor: theme.overMediaContent);
}

/// What a page shows in the middle when its file did not come: why, and the
/// control that tries again.
class _PageFailure extends StatelessWidget {
  const _PageFailure({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Read over whatever the page shows under it, a thumbnail included.
    return DecoratedBox(
      decoration: BoxDecoration(color: theme.overMediaScrim, borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.overMediaContent),
            ),
            const SizedBox(height: 8),
            // The button's own text is its name.
            SemanticAction(
              identifier: attachmentViewerRetryId,
              child: FilledButton.tonal(onPressed: onRetry, child: Text(context.l10n.messaging_ActionBtn_retry)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PicturePage extends StatefulWidget {
  const _PicturePage({
    required this.attachment,
    required this.attachmentsRepository,
    required this.active,
    required this.onZoomChanged,
    required this.onDismissUpdate,
    required this.onDismissEnd,
    super.key,
  });

  final MessageAttachment attachment;
  final AttachmentsRepository attachmentsRepository;

  /// The pager rests on this page.
  final bool active;
  final ValueChanged<bool> onZoomChanged;
  final ValueChanged<Offset> onDismissUpdate;
  final ValueChanged<Velocity> onDismissEnd;

  @override
  State<_PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends State<_PicturePage> {
  File? _file;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _file = widget.attachmentsRepository.file(widget.attachment.id);
    if (_file == null) _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _failed = false);
    try {
      final file = await widget.attachmentsRepository.fetchFile(widget.attachment.id);
      if (mounted) setState(() => _file = file);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final file = _file;
    if (file != null) {
      return ZoomablePicture(
        image: FileImage(file),
        active: widget.active,
        semanticLabel: l10n.messaging_Attachment_photo,
        onZoomChanged: widget.onZoomChanged,
        onDismissUpdate: widget.onDismissUpdate,
        onDismissEnd: widget.onDismissEnd,
      );
    }

    final thumbnail = widget.attachmentsRepository.thumbnail(widget.attachment.id);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumbnail != null)
          Image(image: AttachmentTile.thumbnailImage(thumbnail), fit: BoxFit.contain, excludeFromSemantics: true),
        Center(
          child: _failed
              ? _PageFailure(text: l10n.messaging_AttachmentViewer_failure, onRetry: _fetch)
              : ValueListenableBuilder<double?>(
                  valueListenable: widget.attachmentsRepository.progressOf(widget.attachment.id),
                  builder: (context, progress, _) =>
                      CircularProgressIndicator(value: progress, color: Theme.of(context).overMediaContent),
                ),
        ),
      ],
    );
  }
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({
    required this.attachment,
    required this.attachmentsRepository,
    required this.playerOf,
    required this.soundTaken,
    required this.soundTakenNow,
    required this.active,
    required this.controls,
    required this.onDismissUpdate,
    required this.onDismissEnd,
    super.key,
  });

  final MessageAttachment attachment;
  final AttachmentsRepository attachmentsRepository;
  final AttachmentMediaPlayerFactory playerOf;
  final Stream<bool>? soundTaken;
  final bool soundTakenNow;

  /// It is the page in front.
  final bool active;

  /// The controls are in sight, with the header of the viewer.
  final bool controls;

  /// A drag up or down, which closes the viewer: the one gesture of a picture
  /// a video takes.
  final ValueChanged<Offset> onDismissUpdate;
  final ValueChanged<Velocity> onDismissEnd;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  static const _soundIconSize = 96.0;

  late final AttachmentMediaPlayer _player = widget.playerOf(widget.attachment, widget.attachmentsRepository);
  StreamSubscription<bool>? _soundTakenSub;
  bool _opened = false;

  /// A call has the sound: the video is got ready and shown, and neither
  /// starts by itself nor at a press, until the call is over. Its sound would
  /// play over the call, and on iOS the player takes the audio session.
  late bool _soundTaken = widget.soundTakenNow;

  @override
  void initState() {
    super.initState();
    _soundTakenSub = widget.soundTaken?.listen(_onSoundTaken);
    if (widget.active) _open();
  }

  void _onSoundTaken(bool taken) {
    if (taken == _soundTaken) return;
    setState(() => _soundTaken = taken);
    if (taken) _pause();
  }

  @override
  void didUpdateWidget(_VideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    if (!widget.active) {
      _pause();
    } else if (!_opened) {
      _open();
    }
  }

  @override
  void dispose() {
    _soundTakenSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  // What a player answers its calls with is shown through its state; a call
  // that throws must not end as an unhandled error of the screen.
  void _open() {
    _opened = true;
    unawaited(_player.open(autoPlay: !_soundTaken).catchError((Object _) {}));
  }

  void _pause() {
    if (_player.isPlaying) unawaited(_player.pause().catchError((Object _) {}));
  }

  void _toggle() {
    if (_soundTaken && !_player.isPlaying) return;
    unawaited((_player.isPlaying ? _player.pause() : _player.play()).catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final thumbnail = widget.attachmentsRepository.thumbnail(widget.attachment.id);
    final listedMs = widget.attachment.durationMs;

    return SemanticId(
      identifier: attachmentViewerVideoId,
      child: GestureDetector(
        // The viewer's close button is the way out for a screen reader.
        excludeFromSemantics: true,
        onVerticalDragUpdate: (details) => widget.onDismissUpdate(details.delta),
        onVerticalDragEnd: (details) => widget.onDismissEnd(details.velocity),
        child: ListenableBuilder(
          listenable: _player,
          builder: (context, _) {
            final aspectRatio = _player.aspectRatio;
            final failed = _player.error != null;

            return Stack(
              fit: StackFit.expand,
              children: [
                if (_player.isReady && !_player.hasPicture)
                  // A sound that came in the container of a video: there is no
                  // picture to show, and the controls below are those of a sound
                  // already. Named as what it is, in place of an empty frame.
                  Center(
                    child: SemanticId(
                      identifier: attachmentViewerSoundId,
                      child: Icon(
                        AttachmentKind.audio.icon,
                        size: _soundIconSize,
                        color: theme.overMediaContent.withValues(alpha: 0.7),
                        semanticLabel: AttachmentKind.audio.label(l10n),
                      ),
                    ),
                  )
                else if (_player.isReady && aspectRatio != null)
                  Center(
                    child: AspectRatio(
                      aspectRatio: aspectRatio,
                      // The picture says nothing a screen reader could read.
                      child: ExcludeSemantics(child: _player.buildView(context)),
                    ),
                  )
                else if (thumbnail != null)
                  Image(
                    image: AttachmentTile.thumbnailImage(thumbnail),
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                if (failed)
                  Center(
                    child: _PageFailure(text: l10n.messaging_AttachmentViewer_videoFailure, onRetry: _open),
                  )
                else if (!_player.isReady || _player.isBuffering)
                  Center(child: CircularProgressIndicator(color: theme.overMediaContent)),
                if (!failed)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: IgnorePointer(
                      ignoring: !widget.controls,
                      child: AnimatedOpacity(
                        opacity: widget.controls ? 1 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [theme.overMediaScrim, theme.overMediaScrim.withValues(alpha: 0)],
                            ),
                          ),
                          child: SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                              child: _VideoControls(
                                playing: _player.isPlaying,
                                position: _player.position,
                                // The length the message listed, until the player
                                // has measured the video itself.
                                duration:
                                    _player.duration ?? (listedMs != null ? Duration(milliseconds: listedMs) : null),
                                onToggle: _soundTaken ? null : _toggle,
                                onSeek: _player.seek,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The controls of a video on its page: play and pause, how far it is, the
/// track and how long it lasts, on one line over the picture.
class _VideoControls extends StatelessWidget {
  const _VideoControls({
    required this.playing,
    required this.position,
    required this.duration,
    required this.onToggle,
    required this.onSeek,
  });

  final bool playing;
  final Duration position;

  /// Null while nobody knows it: no time is drawn then.
  final Duration? duration;

  /// Null turns the play control off.
  final VoidCallback? onToggle;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final duration = this.duration;
    final shown = duration != null && position > duration ? duration : position;
    // The figures of one width: the times do not shift as the video runs.
    final timeStyle = theme.textTheme.labelMedium?.copyWith(
      color: theme.overMediaContent,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    // A slider grows to the height it is given: unbounded, it would lie over
    // the whole page and take every swipe.
    return SizedBox(
      height: kMinInteractiveDimension,
      child: Row(
        children: [
          AttachmentPlaybackButton(playing: playing, onPressed: onToggle),
          const SizedBox(width: 12),
          // Drawn for the eye only. Read out, `0:10` is a time of day; the
          // slider says the same in words.
          if (duration != null) ExcludeSemantics(child: Text(drawnAttachmentDuration(shown), style: timeStyle)),
          Expanded(
            child: Slider(
              value: duration == null ? 0 : shown.inMilliseconds.toDouble(),
              max: (duration?.inMilliseconds.toDouble() ?? 0).clamp(1, double.infinity),
              onChanged: (value) => onSeek(Duration(milliseconds: value.toInt())),
              activeColor: theme.overMediaContent,
              inactiveColor: theme.overMediaContent.withValues(alpha: 0.3),
              // Without it a screen reader says where the thumb is as a
              // percentage, which tells nobody how far into the video they are.
              semanticFormatterCallback: duration == null
                  ? null
                  : (value) => l10n.messaging_SemanticsValue_attachmentPlaybackPosition(
                      spokenAttachmentDuration(l10n, Duration(milliseconds: value.toInt())),
                      spokenAttachmentDuration(l10n, duration),
                    ),
            ),
          ),
          if (duration != null) ExcludeSemantics(child: Text(drawnAttachmentDuration(duration), style: timeStyle)),
        ],
      ),
    );
  }
}
