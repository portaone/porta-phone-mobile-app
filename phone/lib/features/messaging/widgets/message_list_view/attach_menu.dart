import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// Where a file for a message is taken from.
enum AttachSource {
  /// The gallery: pictures and videos, compressed before they go.
  gallery,

  /// The system camera, for a photo.
  cameraPhoto,

  /// The system camera, for a video.
  cameraVideo,

  /// The system file picker: anything, sent as it is.
  file,

  /// A contact of the phone or of the directory.
  contact;

  /// The sources a conversation with [limits] offers: one that could only
  /// give kinds the conversation does not carry is left out.
  static List<AttachSource> offeredBy(AttachmentsInfo limits) {
    final media = limits.allows(AttachmentKind.image) || limits.allows(AttachmentKind.video);
    final files =
        limits.allows(AttachmentKind.audio) ||
        limits.allows(AttachmentKind.document) ||
        limits.allows(AttachmentKind.file);
    return [
      if (media) gallery,
      if (limits.allows(AttachmentKind.image)) cameraPhoto,
      if (limits.allows(AttachmentKind.video)) cameraVideo,
      if (files) file,
      if (limits.allows(AttachmentKind.contact)) contact,
    ];
  }
}

/// The menu of the attach control: the sources a file can be taken from.
class AttachMenu extends StatelessWidget {
  const AttachMenu({required this.sources, super.key});

  final List<AttachSource> sources;

  /// Shows the menu from the bottom; answers the source chosen, or null.
  static Future<AttachSource?> show(BuildContext context, List<AttachSource> sources) {
    // The app's own way to a sheet: it names the barrier behind it.
    return context.showModalBottomSheet<AttachSource>(
      showDragHandle: true,
      builder: (context) => AttachMenu(sources: sources),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return SafeArea(
      child: SemanticId(
        identifier: messageAttachMenuId,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final source in sources)
              SemanticAction(
                identifier: switch (source) {
                  AttachSource.gallery => messageAttachGalleryId,
                  AttachSource.cameraPhoto => messageAttachCameraPhotoId,
                  AttachSource.cameraVideo => messageAttachCameraVideoId,
                  AttachSource.file => messageAttachFileId,
                  AttachSource.contact => messageAttachContactId,
                },
                // The tile's own text is its name.
                child: ListTile(
                  leading: Icon(switch (source) {
                    AttachSource.gallery => Icons.photo_library_outlined,
                    AttachSource.cameraPhoto => Icons.photo_camera_outlined,
                    AttachSource.cameraVideo => Icons.videocam_outlined,
                    AttachSource.file => Icons.insert_drive_file_outlined,
                    AttachSource.contact => Icons.person_outline,
                  }),
                  title: Text(switch (source) {
                    AttachSource.gallery => l10n.messaging_AttachMenu_gallery,
                    AttachSource.cameraPhoto => l10n.messaging_AttachMenu_cameraPhoto,
                    AttachSource.cameraVideo => l10n.messaging_AttachMenu_cameraVideo,
                    AttachSource.file => l10n.messaging_AttachMenu_file,
                    AttachSource.contact => l10n.messaging_AttachMenu_contact,
                  }),
                  onTap: () => Navigator.of(context).pop(source),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
