import 'package:flutter/widgets.dart';

import 'package:webtrit_phone/models/models.dart';

/// What the user is composing in one conversation, the same whatever its
/// kind: the text in the field and the files picked to go with it.
///
/// It drives [ComposeBar] the way a [TextEditingController] drives a field:
/// the view that owns the conversation makes it, hands it to the bar and
/// disposes it. What only one kind of conversation has - the message a chat
/// message answers or changes - stays with that kind's view.
class ComposeController extends ChangeNotifier {
  /// The field the message is written in.
  final input = TextEditingController();

  final _attachments = <ComposeAttachment>[];

  /// The files picked to go with the message, in the order they were picked.
  List<ComposeAttachment> get attachments => List.unmodifiable(_attachments);

  /// The text to send: trimmed, or null when there is nothing to send.
  String? get content {
    final content = input.text.trim();
    return content.isEmpty ? null : content;
  }

  /// Whether there is a message to send: a text, files, or both.
  bool get hasSomething => content != null || _attachments.isNotEmpty;

  void addAttachment(ComposeAttachment attachment) {
    _attachments.add(attachment);
    notifyListeners();
  }

  /// Takes the file [id] out of the message; answers it, or null when it is
  /// not there.
  ComposeAttachment? removeAttachment(String id) {
    final index = _attachments.indexWhere((attachment) => attachment.id == id);
    if (index == -1) return null;
    final removed = _attachments.removeAt(index);
    notifyListeners();
    return removed;
  }

  /// Hands the picked files over to whoever sends the message: they are the
  /// message's from then on, and the bar is left without them.
  List<ComposeAttachment> takeAttachments() {
    final taken = List.of(_attachments);
    if (taken.isEmpty) return taken;
    _attachments.clear();
    notifyListeners();
    return taken;
  }

  /// Puts [attachments] in place of the picked files: the files of a failed
  /// message taken back to be changed. Answers the files they replace, which
  /// are nobody's from then on.
  List<ComposeAttachment> replaceAttachments(List<ComposeAttachment> attachments) {
    final replaced = List.of(_attachments);
    _attachments
      ..clear()
      ..addAll(attachments);
    notifyListeners();
    return replaced;
  }

  /// Empties the field.
  void clearText() => input.text = '';

  /// Puts a failed message back to be changed: [text] in the field and
  /// [files] in place of the picked ones. Answers the files they replace, as
  /// [replaceAttachments] does.
  List<ComposeAttachment> takeBack({required String text, required List<ComposeAttachment> files}) {
    final replaced = replaceAttachments(files);
    input.text = text;
    return replaced;
  }

  /// Empties the field and takes every file off. Answers the files taken
  /// off, as [replaceAttachments] does.
  List<ComposeAttachment> clearAll() {
    final replaced = replaceAttachments(const []);
    clearText();
    return replaced;
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }
}
