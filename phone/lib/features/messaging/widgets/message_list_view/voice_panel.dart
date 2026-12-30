import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_duration.dart';
import 'package:webtrit_phone/features/messaging/utils/voice_recorder.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../attachments/waveform_bars.dart';

/// The control that starts recording a voice message. It stands after the
/// message field while the field holds nothing to send, where the send arrow
/// stands once it does.
class VoiceRecordButton extends StatelessWidget {
  const VoiceRecordButton({required this.onPressed, super.key});

  /// Null while no voice message can be recorded: a call has the microphone.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: SemanticAction(
        label: context.l10n.messaging_SemanticsLabel_recordVoice,
        identifier: messageVoiceRecordId,
        child: IconButton(
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: kMinInteractiveDimension, minHeight: kMinInteractiveDimension),
          icon: const Icon(Icons.mic_none, size: 24),
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

/// The panel a voice message is recorded in, in place of the message field:
/// how long the recording runs, its wave as it comes, and the two things to
/// do with it - send it or throw it away. Opening the panel starts the
/// recording; there is no holding of a button.
///
/// The recording stops by itself at [maxDuration], when [interrupted] turns
/// true - a call came, or the app left the front - and when the system halts
/// it under the app ([VoiceRecorder.halted]: a cellular call, a headset
/// pulled out). What is recorded then stays in the panel, ready to be sent.
class VoicePanel extends StatefulWidget {
  const VoicePanel({
    required this.recorder,
    required this.target,
    required this.onSend,
    required this.onCancel,
    required this.onFailed,
    this.maxDuration,
    this.interrupted = false,
    super.key,
  });

  final VoiceRecorder recorder;

  /// The file the message is recorded into.
  final File target;

  /// The recording is to go as a voice message; the panel is done.
  final ValueChanged<VoiceRecording> onSend;

  /// Nothing is to go; whatever was recorded is thrown away by the panel, and
  /// what else belongs to the recording by who opened it.
  final VoidCallback onCancel;

  /// The recording did not start, or left no file; the panel is done.
  final VoidCallback onFailed;

  /// How long a voice message may last; null for no limit.
  final Duration? maxDuration;

  /// Something else needs the microphone or the app is out of sight.
  final bool interrupted;

  /// A recording shorter than this is a slip of the finger, not a message:
  /// sending it throws it away.
  static const minDuration = Duration(milliseconds: 500);

  /// How many of the last moments the live wave shows.
  static const _liveBars = 48;

  @override
  State<VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<VoicePanel> {
  /// The loudness of the last moments, oldest first, for the live wave.
  final _levels = List<double>.filled(VoicePanel._liveBars, 0, growable: true);
  StreamSubscription<double>? _levelsSub;
  StreamSubscription<void>? _haltedSub;
  Timer? _ticker;

  /// What was recorded, once the recording has stopped.
  VoiceRecording? _recording;

  /// The recording is being started or ended: the controls wait.
  bool _busy = true;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(VoicePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interrupted && !oldWidget.interrupted) _stop();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _levelsSub?.cancel();
    _haltedSub?.cancel();
    // The bar went from under a running recording: nothing is kept of it.
    if (!_closed && widget.recorder.isRecording) unawaited(widget.recorder.cancel());
    super.dispose();
  }

  Future<void> _start() async {
    try {
      // Whatever needs the microphone has it already: nothing is recorded.
      if (widget.interrupted) throw const VoiceRecorderException('interrupted');
      await widget.recorder.start(widget.target);
    } catch (e, s) {
      if (e is! VoiceRecorderException) CrashlyticsUtils.recordError(e, stack: s, reason: 'VoicePanel: start');
      _fail();
      return;
    }
    if (!mounted) {
      // The panel went while the recording was being started, too early for
      // its dispose to see one running: the recorder outlives the screen, so
      // left alone it would hold the microphone and refuse the next start.
      unawaited(widget.recorder.cancel());
      return;
    }

    _levelsSub = widget.recorder.levels.listen((level) {
      if (!mounted) return;
      setState(() {
        _levels
          ..removeAt(0)
          ..add(level);
      });
    });
    // Halted by the system, nothing more is recorded: ended here, as for a
    // call of the app's own, so the panel shows what there is and its time.
    _haltedSub = widget.recorder.halted.listen((_) => _stop());
    // The time on the panel, and the limit of a message.
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted) return;
      final maxDuration = widget.maxDuration;
      if (maxDuration != null && widget.recorder.elapsed >= maxDuration) {
        _stop();
      } else {
        setState(() {});
      }
    });
    setState(() => _busy = false);
    // What interrupts may have come while the recording was being started.
    if (widget.interrupted) unawaited(_stop());
  }

  /// Ends the running recording and keeps it in the panel.
  Future<VoiceRecording?> _stop() async {
    final kept = _recording;
    if (kept != null || _busy || _closed) return kept;

    _ticker?.cancel();
    setState(() => _busy = true);
    try {
      final recording = await widget.recorder.stop();
      if (recording == null) throw const VoiceRecorderException('not_recording');
      _recording = recording;
      if (mounted) setState(() => _busy = false);
      return recording;
    } catch (e, s) {
      if (e is! VoiceRecorderException) CrashlyticsUtils.recordError(e, stack: s, reason: 'VoicePanel: stop');
      _fail();
      return null;
    }
  }

  Future<void> _send() async {
    final recording = await _stop();
    // Gone while the recording was ending: its bar is gone too, and removes
    // the file with itself.
    if (recording == null || _closed || !mounted) return;
    if (recording.duration < VoicePanel.minDuration) {
      _cancel();
      return;
    }
    _closed = true;
    widget.onSend(recording);
  }

  Future<void> _cancel() async {
    if (_closed) return;
    _closed = true;
    _ticker?.cancel();
    await widget.recorder.cancel();
    // Gone meanwhile with its bar, there is nobody left to close it.
    if (mounted) widget.onCancel();
  }

  void _fail() {
    if (_closed) return;
    _closed = true;
    _ticker?.cancel();
    if (mounted) widget.onFailed();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final recording = _recording;
    final elapsed = recording?.duration ?? widget.recorder.elapsed;
    final bars = recording != null ? VoiceRecorder.barsOf(recording.waveform) ?? _levels : _levels;
    const side = kMinInteractiveDimension;

    return SemanticId(
      identifier: messageVoicePanelId,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        color: colorScheme.surface.withAlpha(200),
        child: Row(
          children: [
            SemanticAction(
              label: l10n.messaging_VoicePanel_cancel,
              identifier: messageVoiceCancelId,
              child: IconButton(
                onPressed: _busy ? null : _cancel,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: side, minHeight: side),
                icon: const Icon(Icons.delete_outline, size: 24),
                color: colorScheme.error,
              ),
            ),
            const SizedBox(width: 8),
            // Read as a length, not as the time of day "0:12" would be.
            Semantics(
              label: recording != null
                  ? l10n.messaging_VoicePanel_recorded(spokenAttachmentDuration(l10n, elapsed))
                  : l10n.messaging_VoicePanel_recording(spokenAttachmentDuration(l10n, elapsed)),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      recording != null ? Icons.stop_circle_outlined : Icons.fiber_manual_record,
                      size: 12,
                      color: recording != null ? colorScheme.onSurfaceVariant : colorScheme.error,
                    ),
                    const SizedBox(width: 4),
                    Text(drawnAttachmentDuration(elapsed), style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ExcludeSemantics(child: WaveformBars(bars: List.of(bars))),
            ),
            const SizedBox(width: 8),
            SemanticAction(
              label: l10n.messaging_VoicePanel_send,
              identifier: messageVoiceSendId,
              child: IconButton(
                onPressed: _busy ? null : _send,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: side, minHeight: side),
                icon: const Icon(Icons.send, size: 24),
                color: colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
