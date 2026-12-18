import 'package:equatable/equatable.dart';

import 'attachment_kind.dart';

/// A file of a stored message, as the core describes it.
///
/// It carries no link: a link lives an hour and a message is kept for weeks,
/// so a link is asked for right before a download.
class MessageAttachment extends Equatable {
  const MessageAttachment({
    required this.id,
    required this.position,
    required this.kindName,
    required this.statusName,
    this.fileName,
    this.contentType,
    this.size,
    this.width,
    this.height,
    this.durationMs,
    this.preview,
    this.waveform,
    this.thumbnailContentType,
    this.thumbnailWidth,
    this.thumbnailHeight,
  });

  /// The core's id; it never changes.
  final String id;

  /// Its place among the attachments of its message.
  final int position;

  /// The core's own words, kept as they came so that a value this build does
  /// not know survives being stored; [kind] and [status] give them a meaning.
  final String kindName;
  final String statusName;

  final String? fileName;
  final String? contentType;
  final int? size;

  /// The display size, after rotation; null when the sender did not say.
  final int? width;
  final int? height;
  final int? durationMs;

  /// A thumbhash of the picture.
  final String? preview;

  /// Of a voice message: 64 values, base64.
  final String? waveform;

  /// Null when the sender sent no thumbnail.
  final String? thumbnailContentType;
  final int? thumbnailWidth;
  final int? thumbnailHeight;

  AttachmentKind get kind => AttachmentKind.of(kindName);

  AttachmentStatus get status => AttachmentStatus.of(statusName);

  bool get hasThumbnail => thumbnailContentType != null;

  /// The largest picture shown in its tile from its own file when it has no
  /// thumbnail: the most one message of a mobile operator carries with the
  /// providers at hand. A larger one stays a placeholder until it is opened.
  static const ownFileTileMaxBytes = 5 * 1000 * 1000;

  /// A picture that came with no thumbnail - nothing makes one for the media
  /// of an incoming MMS - and is small enough to be shown in its tile from
  /// its own file, fetched like a thumbnail.
  bool get showsOwnFileInTile {
    final size = this.size;
    return kind == AttachmentKind.image &&
        status == AttachmentStatus.ready &&
        !hasThumbnail &&
        size != null &&
        size <= ownFileTileMaxBytes;
  }

  /// Width over height as it is shown, or null when the sender did not say.
  double? get aspectRatio {
    final width = this.width ?? thumbnailWidth;
    final height = this.height ?? thumbnailHeight;
    if (width == null || height == null || width <= 0 || height <= 0) return null;
    return width / height;
  }

  @override
  List<Object?> get props => [
    id,
    position,
    kindName,
    statusName,
    fileName,
    contentType,
    size,
    width,
    height,
    durationMs,
    preview,
    waveform,
    thumbnailContentType,
    thumbnailWidth,
    thumbnailHeight,
  ];

  @override
  bool get stringify => true;
}
