import 'package:equatable/equatable.dart';

import 'attachment_kind.dart';

/// What the files of attachments kept on the device are, as the user tells
/// them apart when asking what takes the space. The order is the order they
/// are shown in, and it does not change with their sizes: a part keeps its
/// place and its colour whatever the others weigh.
enum AttachmentsCachePart {
  videos,
  photos,

  /// Voice messages and audio files alike.
  audio,

  /// Documents, contacts and files of any other kind.
  files,

  /// What a player kept of files it read in part, not yet whole files.
  partlyDownloaded,

  /// Thumbnails, and files whose message the device no longer has.
  other;

  static AttachmentsCachePart of(AttachmentKind kind) => switch (kind) {
    AttachmentKind.video => videos,
    AttachmentKind.image => photos,
    AttachmentKind.voice || AttachmentKind.audio => audio,
    AttachmentKind.document || AttachmentKind.contact || AttachmentKind.file => files,
  };
}

/// How many bytes each part of the cache of attachments takes.
class AttachmentsCacheUsage extends Equatable {
  const AttachmentsCacheUsage(this._bytes);

  static const empty = AttachmentsCacheUsage({});

  final Map<AttachmentsCachePart, int> _bytes;

  int of(AttachmentsCachePart part) => _bytes[part] ?? 0;

  int get total => _bytes.values.fold(0, (sum, bytes) => sum + bytes);

  /// The parts that take something, in their fixed order.
  List<AttachmentsCachePart> get parts => [
    for (final part in AttachmentsCachePart.values)
      if (of(part) > 0) part,
  ];

  @override
  List<Object?> get props => [for (final part in AttachmentsCachePart.values) of(part)];
}
