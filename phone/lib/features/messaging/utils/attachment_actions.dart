import 'dart:io';

import 'package:gal/gal.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import 'package:webtrit_phone/models/models.dart';

/// What the user does with the file of an attachment once it is on the
/// device: open it in the app that takes its type, hand it to another app,
/// keep a picture or a video in the gallery.
///
/// The device keeps a file under the id of its attachment, with no name: for
/// another app it is copied out under the name it was sent with, which is
/// what tells that app the type.
class AttachmentActions {
  /// [copiesPath] is where a file is copied to under its own name before it
  /// is handed to another app: inside the cache of attachments
  /// (`AttachmentsRepository.copiesPath`), so that the copies are counted,
  /// trimmed and cleared with it, and go at sign-out.
  const AttachmentActions({required String copiesPath}) : _copiesPath = copiesPath;

  final String _copiesPath;

  /// Opens [file] of [attachment] in the app the system gives its type to.
  /// Answers false when no app takes it.
  Future<bool> open(File file, MessageAttachment attachment) async {
    final named = await _named(file, attachment);
    final result = await OpenFilex.open(named.path, type: attachment.contentType);
    return result.type == ResultType.done;
  }

  /// Offers [file] of [attachment] to the system's share sheet.
  Future<void> share(File file, MessageAttachment attachment) => shareAll([(file, attachment)]);

  /// Offers the files of several attachments to the system's share sheet at once.
  Future<void> shareAll(List<(File, MessageAttachment)> files) async {
    final shared = [
      for (final (file, attachment) in files)
        XFile((await _named(file, attachment)).path, mimeType: attachment.contentType),
    ];
    await SharePlus.instance.share(ShareParams(files: shared));
  }

  /// Offers the files of [attachments] that are on the core to the system's
  /// share sheet, each brought to the device by [fetch] first; nothing is
  /// offered when none is. An error of [fetch] reaches the caller.
  Future<void> shareReady(List<MessageAttachment> attachments, Future<File> Function(String id) fetch) async {
    final files = [
      for (final attachment in attachments)
        if (attachment.status == AttachmentStatus.ready) (await fetch(attachment.id), attachment),
    ];
    if (files.isNotEmpty) await shareAll(files);
  }

  /// Keeps [file], a picture or a video, in the gallery of the device.
  /// Answers false when the user does not let the app write there.
  Future<bool> saveToGallery(File file, MessageAttachment attachment) async {
    // Asked for when first needed: an old Android and iOS want the user's
    // word before anything is added to the gallery.
    if (!await Gal.hasPermission() && !await Gal.requestPermission()) return false;
    final named = await _named(file, attachment);
    if (attachment.kind == AttachmentKind.video) {
      await Gal.putVideo(named.path);
    } else {
      await Gal.putImage(named.path);
    }
    return true;
  }

  /// A copy of [file] under the name of [attachment], in a folder of its own:
  /// two attachments may share a name.
  Future<File> _named(File file, MessageAttachment attachment) async {
    final folder = Directory(p.join(_copiesPath, attachment.id));
    await folder.create(recursive: true);
    final target = File(p.join(folder.path, _nameOf(attachment)));
    if (!await target.exists() || await target.length() != await file.length()) await file.copy(target.path);
    return target;
  }

  /// The name it was sent with, never a path; one made of its kind where it
  /// came without.
  String _nameOf(MessageAttachment attachment) {
    final name = p.basename(attachment.fileName ?? '').replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
    return name.isEmpty || name == '.' || name == '..' ? attachment.kindName : name;
  }
}
