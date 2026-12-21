/// A short-lived link to the file and the thumbnail of one attachment.
class AttachmentLink {
  const AttachmentLink({required this.url, required this.thumbnailUrl, required this.expiresAt});

  /// Null when the attachment has no file.
  final String? url;

  /// Null when it has no thumbnail.
  final String? thumbnailUrl;
  final DateTime expiresAt;
}
