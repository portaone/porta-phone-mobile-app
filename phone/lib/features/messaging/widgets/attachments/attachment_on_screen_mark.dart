import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// Tells [AttachmentsOnScreenRepository] that the tile of [entry] is on
/// screen while [child] is built: from its first build to its disposal. A
/// list builds its items a little ahead of what it shows, so this is "on
/// screen, with a small margin". Without a repository above, or without an
/// [entry], it tells nothing.
class AttachmentOnScreenMark extends StatefulWidget {
  const AttachmentOnScreenMark({required this.entry, required this.child, super.key});

  final AttachmentOnScreen? entry;
  final Widget child;

  @override
  State<AttachmentOnScreenMark> createState() => _AttachmentOnScreenMarkState();
}

class _AttachmentOnScreenMarkState extends State<AttachmentOnScreenMark> {
  late final AttachmentsOnScreenRepository? _attachmentsOnScreenRepository = context
      .read<AttachmentsOnScreenRepository?>();

  @override
  void initState() {
    super.initState();
    _show(widget.entry);
  }

  @override
  void didUpdateWidget(AttachmentOnScreenMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An update of the message may make the attachment ready. The new one is
    // shown before the old one is hidden: for the same attachment the count
    // never drops to none, so no state without it is told in between, which
    // would read as the tile leaving the screen.
    if (oldWidget.entry == widget.entry) return;
    _show(widget.entry);
    _hide(oldWidget.entry);
  }

  @override
  void dispose() {
    _hide(widget.entry);
    super.dispose();
  }

  void _show(AttachmentOnScreen? entry) {
    if (entry != null) _attachmentsOnScreenRepository?.showAttachment(entry);
  }

  void _hide(AttachmentOnScreen? entry) {
    if (entry != null) _attachmentsOnScreenRepository?.hideAttachment(entry.id);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
