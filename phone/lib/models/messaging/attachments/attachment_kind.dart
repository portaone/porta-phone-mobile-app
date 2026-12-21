/// How an attachment is shown, and the category an operator allows.
///
/// The core's list grows: a kind this build does not know is shown as [file]
/// ([AttachmentKind.of]), while the core's own word is kept where it is stored.
enum AttachmentKind {
  image,
  video,
  voice,
  audio,
  document,
  contact,
  file;

  static AttachmentKind of(String name) => values.asNameMap()[name] ?? file;
}

/// What there is to show of an attachment.
///
/// The core's list grows: a status this build does not know reads as
/// [unknown], shown as a placeholder with no actions.
enum AttachmentStatus {
  importing('importing'),
  importFailed('import_failed'),
  processing('processing'),
  processingFailed('processing_failed'),
  ready('ready'),
  unknown('');

  const AttachmentStatus(this.wireName);

  /// The core's word for the status.
  final String wireName;

  static AttachmentStatus of(String name) {
    for (final status in values) {
      if (status.wireName == name) return status;
    }
    return unknown;
  }
}
