import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mime/mime.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

/// A file the user picked, before the app has a copy of its own: a name, the
/// way to read it, and what it goes as. What a picker hands over may be a
/// temporary copy or a file of another app reached by a URI, so it is only
/// ever read once.
class PickedFile {
  const PickedFile({required this.name, required this.read, required this.kind, this.contentType});

  final String name;
  final Stream<List<int>> Function() read;

  /// What it goes as. What it was picked with decides: a photo picked from
  /// the gallery is a picture and is compressed, the same photo picked as a
  /// file goes as it is.
  final AttachmentKind kind;

  /// What the name says the file is; null when it says nothing.
  final String? contentType;
}

/// Lets the user pick what a message will carry: with the system pickers
/// (`file_picker`, and on Android the system photo picker through
/// `image_picker`) and the system camera (`image_picker`).
class AttachmentPicker {
  AttachmentPicker();

  /// The copies `image_picker` left in the app's cache for what it handed
  /// over, kept until [forget].
  final List<String> _handedOver = [];

  /// Names an office or text document is told by: text has no signature and
  /// an office file may look like any archive, so the core takes a document
  /// by its name as well.
  static const _documentExtensions = {
    'txt', 'csv', 'pdf', 'rtf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'odt', 'ods', 'odp', //
  };

  /// Pictures and videos from the gallery; empty when the user picked none.
  ///
  /// On Android it is the system photo picker. The plain "get content"
  /// request a file picker makes for media does not work for this app: its
  /// activity is a task of its own (calls need that), and where several apps
  /// answer the request the system passes it through a chooser that forwards
  /// the answer, which is then lost between the two tasks - the picker closes
  /// and nothing comes back. The photo picker is asked directly, and where a
  /// device has none the request falls back to the documents screen, which
  /// is asked directly too.
  Future<List<PickedFile>> pickMedia() async {
    if (PlatformInfo.isAndroid) {
      final platform = ImagePickerPlatform.instance;
      if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
      final files = await ImagePicker().pickMultipleMedia();
      return [for (final file in files) _handed(file, video: AttachmentKind.video, other: AttachmentKind.image)];
    }

    final files = await FilePicker.pickFiles(type: FileType.media);
    return [
      for (final file in files)
        _picked(file.name, file.readAsByteStream, video: AttachmentKind.video, other: AttachmentKind.image),
    ];
  }

  /// Any files, each sent as it is: a sound as audio, a document as a
  /// document, anything else - a picture or a video too - as a file.
  Future<List<PickedFile>> pickFiles() async {
    final files = await FilePicker.pickFiles();
    return [for (final file in files) _asFile(file.name, file.readAsByteStream)];
  }

  /// A photo taken now with the system camera; null when the user took none.
  Future<PickedFile?> takePhoto() async {
    final photo = await ImagePicker().pickImage(source: ImageSource.camera);
    if (photo == null) return null;
    return _handed(photo, video: AttachmentKind.image, other: AttachmentKind.image);
  }

  /// A video recorded now with the system camera, at most [maxDuration] long;
  /// null when the user recorded none.
  Future<PickedFile?> recordVideo({Duration? maxDuration}) async {
    final video = await ImagePicker().pickVideo(source: ImageSource.camera, maxDuration: maxDuration);
    if (video == null) return null;
    return _handed(video, video: AttachmentKind.video, other: AttachmentKind.video);
  }

  /// Removes the copies the system picker made for what was picked: called
  /// once the app has its own, or they stay in the app's cache for good - a
  /// copy of a long video is tens of megabytes.
  Future<void> forget() async {
    final handedOver = [..._handedOver];
    _handedOver.clear();
    for (final path in handedOver) {
      try {
        await File(path).delete();
      } catch (_) {
        // Gone already, or not the app's to remove.
      }
    }
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (_) {
      // Nothing to remove where the platform keeps no such copies.
    }
  }

  /// A file `image_picker` handed over: a copy in the app's cache, which
  /// stays there until [forget] removes it.
  PickedFile _handed(XFile file, {required AttachmentKind video, required AttachmentKind other}) {
    _handedOver.add(file.path);
    return _picked(file.name, file.openRead, video: video, other: other);
  }

  PickedFile _picked(
    String name,
    Stream<List<int>> Function() read, {
    required AttachmentKind video,
    required AttachmentKind other,
  }) {
    final contentType = lookupMimeType(name);
    final kind = contentType != null && contentType.startsWith('video/') ? video : other;
    return PickedFile(name: name, read: read, kind: kind, contentType: contentType);
  }

  PickedFile _asFile(String name, Stream<List<int>> Function() read) {
    final contentType = lookupMimeType(name);
    final extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final AttachmentKind kind;
    if (contentType != null && contentType.startsWith('audio/')) {
      kind = AttachmentKind.audio;
    } else if (_documentExtensions.contains(extension)) {
      kind = AttachmentKind.document;
    } else {
      kind = AttachmentKind.file;
    }
    return PickedFile(name: name, read: read, kind: kind, contentType: contentType);
  }
}
