import 'package:freezed_annotation/freezed_annotation.dart';

part 'attachment.g.dart';

/// A file of a message, as the core describes it: in a message, and in the
/// answer to an upload.
///
/// [kind] and [status] stay the core's own words. Both lists grow, and a value
/// this client does not know must pass through it untouched: the app shows an
/// unknown kind as a file and an unknown status as a placeholder.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class Attachment {
  const Attachment({
    required this.id,
    this.position = 0,
    required this.kind,
    required this.status,
    this.fileName,
    this.contentType,
    this.size,
    this.metadata = const AttachmentMetadata(),
    this.thumbnail,
  });

  /// The core's id of the attachment; it never changes.
  final String id;

  /// Its place among the attachments of its message.
  final int position;

  final String kind;
  final String status;

  /// Null when the sender gave none.
  final String? fileName;

  /// Null while there is no file.
  final String? contentType;

  /// Bytes; null while there is no file.
  final int? size;

  @JsonKey(fromJson: _metadataFromJson)
  final AttachmentMetadata metadata;

  /// Null when the sender sent no thumbnail.
  final AttachmentThumbnail? thumbnail;

  factory Attachment.fromJson(Map<String, Object?> json) => _$AttachmentFromJson(json);

  Map<String, Object?> toJson() => _$AttachmentToJson(this);
}

AttachmentMetadata _metadataFromJson(Object? json) =>
    json is Map<String, Object?> ? AttachmentMetadata.fromJson(json) : const AttachmentMetadata();

/// What the sender's client said of the file; each value null when not known.
@JsonSerializable(fieldRename: FieldRename.snake)
class AttachmentMetadata {
  const AttachmentMetadata({this.width, this.height, this.durationMs, this.preview, this.waveform});

  /// The display size, after rotation.
  final int? width;
  final int? height;
  final int? durationMs;

  /// A thumbhash of the picture.
  final String? preview;

  /// Of a voice message: 64 values, one byte each, base64.
  final String? waveform;

  factory AttachmentMetadata.fromJson(Map<String, Object?> json) => _$AttachmentMetadataFromJson(json);

  Map<String, Object?> toJson() => _$AttachmentMetadataToJson(this);
}

/// The thumbnail the sender's client made, by its own size.
@JsonSerializable(fieldRename: FieldRename.snake)
class AttachmentThumbnail {
  const AttachmentThumbnail({this.contentType, this.width, this.height});

  final String? contentType;
  final int? width;
  final int? height;

  factory AttachmentThumbnail.fromJson(Map<String, Object?> json) => _$AttachmentThumbnailFromJson(json);

  Map<String, Object?> toJson() => _$AttachmentThumbnailToJson(this);
}

/// A short-lived link to the file and to the thumbnail of one attachment.
///
/// Never stored and never logged with its query: the token in it is the access.
@JsonSerializable(fieldRename: FieldRename.snake)
class AttachmentLink {
  const AttachmentLink({required this.id, this.url, this.thumbnailUrl, required this.expiresAt});

  final String id;

  /// Null when the attachment has no file.
  final String? url;

  /// Null when it has no thumbnail.
  final String? thumbnailUrl;

  final DateTime expiresAt;

  factory AttachmentLink.fromJson(Map<String, Object?> json) => _$AttachmentLinkFromJson(json);

  Map<String, Object?> toJson() => _$AttachmentLinkToJson(this);
}

/// The thumbnail sent beside an uploaded file: a JPEG with its own size.
class AttachmentUploadThumbnail {
  const AttachmentUploadThumbnail({required this.bytes, required this.width, required this.height});

  final List<int> bytes;
  final int width;
  final int height;
}
