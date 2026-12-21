// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attachment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Attachment _$AttachmentFromJson(Map<String, dynamic> json) => Attachment(
  id: json['id'] as String,
  position: (json['position'] as num?)?.toInt() ?? 0,
  kind: json['kind'] as String,
  status: json['status'] as String,
  fileName: json['file_name'] as String?,
  contentType: json['content_type'] as String?,
  size: (json['size'] as num?)?.toInt(),
  metadata: json['metadata'] == null
      ? const AttachmentMetadata()
      : _metadataFromJson(json['metadata']),
  thumbnail: json['thumbnail'] == null
      ? null
      : AttachmentThumbnail.fromJson(json['thumbnail'] as Map<String, dynamic>),
);

Map<String, dynamic> _$AttachmentToJson(Attachment instance) =>
    <String, dynamic>{
      'id': instance.id,
      'position': instance.position,
      'kind': instance.kind,
      'status': instance.status,
      'file_name': instance.fileName,
      'content_type': instance.contentType,
      'size': instance.size,
      'metadata': instance.metadata.toJson(),
      'thumbnail': instance.thumbnail?.toJson(),
    };

AttachmentMetadata _$AttachmentMetadataFromJson(Map<String, dynamic> json) =>
    AttachmentMetadata(
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      durationMs: (json['duration_ms'] as num?)?.toInt(),
      preview: json['preview'] as String?,
      waveform: json['waveform'] as String?,
    );

Map<String, dynamic> _$AttachmentMetadataToJson(AttachmentMetadata instance) =>
    <String, dynamic>{
      'width': instance.width,
      'height': instance.height,
      'duration_ms': instance.durationMs,
      'preview': instance.preview,
      'waveform': instance.waveform,
    };

AttachmentThumbnail _$AttachmentThumbnailFromJson(Map<String, dynamic> json) =>
    AttachmentThumbnail(
      contentType: json['content_type'] as String?,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
    );

Map<String, dynamic> _$AttachmentThumbnailToJson(
  AttachmentThumbnail instance,
) => <String, dynamic>{
  'content_type': instance.contentType,
  'width': instance.width,
  'height': instance.height,
};

AttachmentLink _$AttachmentLinkFromJson(Map<String, dynamic> json) =>
    AttachmentLink(
      id: json['id'] as String,
      url: json['url'] as String?,
      thumbnailUrl: json['thumbnail_url'] as String?,
      expiresAt: DateTime.parse(json['expires_at'] as String),
    );

Map<String, dynamic> _$AttachmentLinkToJson(AttachmentLink instance) =>
    <String, dynamic>{
      'id': instance.id,
      'url': instance.url,
      'thumbnail_url': instance.thumbnailUrl,
      'expires_at': instance.expiresAt.toIso8601String(),
    };
