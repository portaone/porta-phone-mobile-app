/// A picture that moves - a GIF, an animated WebP - as the app tells it and
/// names it: its motion survives no re-encoding, so it is sent as it came
/// and under its own content type, and it is shown from its file, since a
/// thumbnail is one still frame.
///
/// A file is told by its first bytes, never by its name: a picture named as
/// a GIF by a keyboard of them is as often a WebP, and a WebP as often does
/// not move at all.
abstract final class AnimatedPicture {
  static const gif = 'image/gif';
  static const webp = 'image/webp';

  /// How many bytes of the head of a file [contentTypeOf] reads at most.
  static const headLength = 21;

  /// Whether a picture of [contentType] may move, and so goes as it came
  /// and is drawn from its file. Of the app's own pictures a WebP has this
  /// type only when it moves - a still one is re-encoded and goes as a
  /// JPEG - while another client may send a still one under it.
  static bool mayMove(String? contentType) {
    final type = contentType?.toLowerCase();
    return type == gif || type == webp;
  }

  /// Whether a picture of [contentType] goes as it came in a message with a
  /// size too, the kind a mobile operator carries: a GIF. An animated WebP
  /// does not: operators are not known to carry the format, so there it is
  /// re-encoded as a still picture is, and arrives without its motion
  /// rather than not at all.
  static bool goesAsItCameWithSize(String? contentType) => contentType?.toLowerCase() == gif;

  /// The content type a picture whose file starts with [head] is sent under
  /// as it came; null for one that is no animation, which is re-encoded.
  ///
  /// A GIF is any file with its signature, of one frame too. A WebP is one
  /// in the extended form whose header has the animation flag: a RIFF
  /// container of the form `WEBP`, the chunk `VP8X` first, bit 0x02 of the
  /// byte of flags that follows the chunk's size.
  static String? contentTypeOf(List<int> head) {
    if (_at(head, 0, 'GIF8')) return gif;
    final extended = _at(head, 0, 'RIFF') && _at(head, 8, 'WEBP') && _at(head, 12, 'VP8X');
    if (extended && head.length > _webpFlags && head[_webpFlags] & _webpAnimation != 0) return webp;
    return null;
  }

  static const _webpFlags = 20;
  static const _webpAnimation = 0x02;

  static bool _at(List<int> head, int offset, String ascii) {
    if (head.length < offset + ascii.length) return false;
    for (var i = 0; i < ascii.length; i++) {
      if (head[offset + i] != ascii.codeUnitAt(i)) return false;
    }
    return true;
  }
}
