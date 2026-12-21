/// What the prepare stage made of a file: the file to upload and its
/// thumbnail, as paths relative to the outbox folder, and what is known of
/// the file.
class PreparedOutboxFile {
  const PreparedOutboxFile({
    required this.preparedPath,
    required this.contentType,
    required this.size,
    this.thumbnailPath,
    this.thumbnailWidth,
    this.thumbnailHeight,
    this.width,
    this.height,
    this.durationMs,
    this.preview,
    this.fileName,
  });

  final String preparedPath;
  final String contentType;
  final int size;
  final String? thumbnailPath;
  final int? thumbnailWidth;
  final int? thumbnailHeight;
  final int? width;
  final int? height;
  final int? durationMs;
  final String? preview;

  /// The name the file is sent under where preparing changed its format;
  /// null keeps the name it was picked under.
  final String? fileName;
}
