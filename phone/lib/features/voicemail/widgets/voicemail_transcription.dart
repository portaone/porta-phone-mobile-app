import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The text of a message under its player: one line of it, or all of it once
/// opened, with the button that opens and closes it.
///
/// The button is under every text, a short one too: opening is also how a
/// message is marked read, and it has to be the same everywhere. A short text
/// gets an empty line when opened, so the press is always answered.
///
/// While the text is being read its place is kept, so the rows below do not
/// jump when it comes. A message without a text draws nothing.
class VoicemailTranscription extends StatefulWidget {
  /// Beside the player on a phone: the text starts [leadingWidth] and
  /// [trackGap] from the edge, where the waveform above it does, and there is
  /// a button to copy it - a long press on the row picks the message.
  const VoicemailTranscription({
    super.key,
    required this.voicemail,
    required this.open,
    required this.loading,
    required this.onNeeded,
    required this.onToggled,
    required this.leadingWidth,
    required this.trackGap,
  }) : _watch = false;

  /// Under the player on a watch: centred, across the face, nothing to copy.
  const VoicemailTranscription.watch({
    super.key,
    required this.voicemail,
    required this.open,
    required this.loading,
    required this.onNeeded,
    required this.onToggled,
  }) : _watch = true,
       leadingWidth = 0,
       trackGap = 0;

  final Voicemail voicemail;
  final bool open;

  /// Whether the text is still to come.
  final bool loading;

  /// Asks for the text: this message is on screen and its text was not read.
  final ValueChanged<Voicemail> onNeeded;

  /// Opens the text, or closes it.
  final void Function(Voicemail voicemail, bool open) onToggled;

  final double leadingWidth;
  final double trackGap;
  final bool _watch;

  @override
  State<VoicemailTranscription> createState() => _VoicemailTranscriptionState();
}

class _VoicemailTranscriptionState extends State<VoicemailTranscription> {
  @override
  void initState() {
    super.initState();
    if (widget.loading) widget.onNeeded(widget.voicemail);
  }

  @override
  void didUpdateWidget(VoicemailTranscription oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The list reuses its rows, so this may be another message now.
    final sameWait = oldWidget.loading && oldWidget.voicemail.id == widget.voicemail.id;
    if (widget.loading && !sameWait) widget.onNeeded(widget.voicemail);
  }

  void _toggle() => widget.onToggled(widget.voicemail, !widget.open);

  @override
  Widget build(BuildContext context) {
    final text = widget.voicemail.transcriptionText;
    if (text == null && !widget.loading) return const SizedBox.shrink();

    final watch = widget._watch;
    final body = text == null
        ? _TranscriptionPlaceholder(centered: watch)
        : _TranscriptionText(text: text, open: widget.open, centered: watch, copyable: !watch, onToggle: _toggle);
    if (watch) return body;

    final themeData = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: widget.leadingWidth,
          height: _lineHeight(context),
          child: Icon(
            Icons.notes,
            size: 16,
            color: themeData.colorScheme.onSurfaceVariant,
            // Said of a text, so not before there is one.
            semanticLabel: text == null ? null : context.l10n.voicemail_SemanticsLabel_transcription,
          ),
        ),
        SizedBox(width: widget.trackGap),
        Expanded(child: body),
      ],
    );
  }
}

TextStyle _textStyle(BuildContext context) => Theme.of(context).textTheme.bodyMedium!;

/// The height of one line of the text at the text size the person has set.
double _lineHeight(BuildContext context) {
  final style = _textStyle(context);
  return MediaQuery.textScalerOf(context).scale(style.fontSize!) * (style.height ?? 1.43);
}

class _TranscriptionText extends StatelessWidget {
  const _TranscriptionText({
    required this.text,
    required this.open,
    required this.centered,
    required this.copyable,
    required this.onToggle,
  });

  final String text;
  final bool open;
  final bool centered;
  final bool copyable;
  final VoidCallback onToggle;

  void _copy(BuildContext context) {
    context.showFloatingSnackBar(context.l10n.copyToClipboard_floatingSnackBar);
    Clipboard.setData(ClipboardData(text: text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: _lineHeight(context) * (open ? 2 : 1)),
          child: Text(
            text,
            maxLines: open ? null : 1,
            overflow: open ? null : TextOverflow.ellipsis,
            textAlign: centered ? TextAlign.center : null,
            style: _textStyle(context),
          ),
        ),
        // Wraps where a large text size leaves no room for both.
        Wrap(
          spacing: 24,
          children: [
            // The state is inside, where it joins the button: outside it would
            // land on the whole row.
            SemanticAction(
              identifier: voicemailTranscriptionToggleId,
              child: Semantics(
                expanded: open,
                child: TextButton(
                  style: _TranscriptionButtonStyle.of(context),
                  onPressed: onToggle,
                  child: Text(open ? l10n.voicemail_Label_showLess : l10n.voicemail_Label_showMore),
                ),
              ),
            ),
            if (open && copyable)
              SemanticAction(
                identifier: voicemailTranscriptionCopyId,
                child: TextButton.icon(
                  style: _TranscriptionButtonStyle.of(context),
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(l10n.voicemail_Label_copyTranscription),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Quiet buttons that start where the text does: no padding of their own at
/// the sides, and the whole height of a touch target.
abstract final class _TranscriptionButtonStyle {
  static ButtonStyle of(BuildContext context) {
    final themeData = Theme.of(context);
    return TextButton.styleFrom(
      foregroundColor: themeData.colorScheme.onSurface,
      textStyle: themeData.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      padding: EdgeInsets.zero,
      minimumSize: const Size(kMinInteractiveDimension, kMinInteractiveDimension),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

/// Stands where the text will: as tall as a closed one with its button.
class _TranscriptionPlaceholder extends StatelessWidget {
  const _TranscriptionPlaceholder({required this.centered});

  final bool centered;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: voicemailTranscriptionLoadingKey,
      height: _lineHeight(context) + kMinInteractiveDimension,
      child: Column(
        crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _lineHeight(context),
            child: const Center(widthFactor: 1, child: _TranscriptionBar(widthFactor: 0.94)),
          ),
          const Expanded(child: Center(widthFactor: 1, child: _TranscriptionBar(widthFactor: 0.3))),
        ],
      ),
    );
  }
}

class _TranscriptionBar extends StatelessWidget {
  const _TranscriptionBar({required this.widthFactor});

  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: SizedBox(width: constraints.maxWidth * widthFactor, height: 10, child: const Shimmer()),
      ),
    );
  }
}
