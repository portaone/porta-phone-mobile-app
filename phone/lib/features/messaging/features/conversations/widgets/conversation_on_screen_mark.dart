import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// Tells [AttachmentsOnScreenRepository] that the row of [conversation] is
/// on screen in a list of conversations while [child] is built. A list
/// builds its rows a little ahead of what it shows, so this is "on screen,
/// with a small margin". Without a repository above it tells nothing.
class ConversationOnScreenMark extends StatefulWidget {
  const ConversationOnScreenMark({required this.conversation, required this.child, super.key});

  final ConversationOnScreen conversation;
  final Widget child;

  @override
  State<ConversationOnScreenMark> createState() => _ConversationOnScreenMarkState();
}

class _ConversationOnScreenMarkState extends State<ConversationOnScreenMark> {
  late final AttachmentsOnScreenRepository? _attachmentsOnScreenRepository = context
      .read<AttachmentsOnScreenRepository?>();

  @override
  void initState() {
    super.initState();
    _attachmentsOnScreenRepository?.showConversation(widget.conversation);
  }

  @override
  void didUpdateWidget(ConversationOnScreenMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation == widget.conversation) return;
    _attachmentsOnScreenRepository?.hideConversation(oldWidget.conversation);
    _attachmentsOnScreenRepository?.showConversation(widget.conversation);
  }

  @override
  void dispose() {
    _attachmentsOnScreenRepository?.hideConversation(widget.conversation);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
