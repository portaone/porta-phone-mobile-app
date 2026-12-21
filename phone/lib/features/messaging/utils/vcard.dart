import 'dart:convert';

import 'package:webtrit_phone/features/keypad/utils/utils.dart';

/// A contact as a message carries it: a name and the numbers to call.
class VCardContact {
  const VCardContact({required this.name, this.numbers = const [], this.emails = const []});

  /// As it is shown; empty when the card names nobody.
  final String name;
  final List<String> numbers;
  final List<String> emails;

  @override
  bool operator ==(Object other) =>
      other is VCardContact && other.name == name && _same(other.numbers, numbers) && _same(other.emails, emails);

  @override
  int get hashCode => Object.hash(name, Object.hashAll(numbers), Object.hashAll(emails));

  @override
  String toString() => 'VCardContact($name, $numbers, $emails)';

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The vCard format, as far as a contact sent in a message needs it: one card
/// written by the app, and whatever cards another phone sent read back. A
/// file of another phone may hold several contacts, in version 2.1, 3.0 or
/// 4.0; only names, numbers and e-mail addresses are taken from it.
///
/// The file is written by its sender, who may not be this app: reading it
/// takes time in step with its length, and no more of it is kept than a
/// screen can show.
abstract final class VCard {
  static const contentType = 'text/vcard';

  /// The longest file read for cards. A card is a few kilobytes, more with a
  /// photo; a file far larger is not fetched or read whole to look for one.
  static const maxBytes = 1024 * 1024;

  /// The most contacts taken of one file, and the most numbers and e-mail
  /// addresses of one contact: more than a card a person sends holds, and
  /// few enough to lay out at once. The same as the core keeps when it
  /// writes a card anew from the one it was sent, so a card this app writes
  /// is never cut there; they hold here too, since a core that does not do
  /// that yet passes on whatever it was sent.
  static const maxContacts = 10;
  static const maxValues = 10;

  /// The card of [contact], version 3.0, as the bytes of its file.
  static List<int> write(VCardContact contact) {
    final lines = [
      'BEGIN:VCARD',
      'VERSION:3.0',
      'FN:${_escape(contact.name)}',
      // The structured name is required by the format; the app keeps one
      // display name, which goes whole into its first part.
      'N:${_escape(contact.name)};;;;',
      for (final number in contact.numbers.take(maxValues)) 'TEL:${_escape(number)}',
      for (final email in contact.emails.take(maxValues)) 'EMAIL:${_escape(email)}',
      'END:VCARD',
    ];
    return utf8.encode('${lines.join('\r\n')}\r\n');
  }

  /// A name a card of [contact] is stored under.
  static String fileNameOf(VCardContact contact) {
    final safe = contact.name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').trim();
    return '${safe.isEmpty ? 'contact' : safe}.vcf';
  }

  /// The contacts of the file [bytes]; empty when it holds no card.
  static List<VCardContact> read(List<int> bytes) {
    final contacts = <VCardContact>[];
    String? formatted;
    String? structured;
    var numbers = <String>[];
    var emails = <String>[];
    var inCard = false;

    for (final line in _unfold(utf8.decode(bytes, allowMalformed: true))) {
      if (contacts.length >= maxContacts) break;
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      // A group before the name ("item1.TEL") and parameters after it say
      // nothing a call needs.
      final head = line.substring(0, colon).split(';');
      final name = head.first.split('.').last.toUpperCase();
      final quotedPrintable = head.skip(1).any((p) => p.toUpperCase().contains('QUOTED-PRINTABLE'));
      var value = line.substring(colon + 1);
      if (quotedPrintable) value = _decodeQuotedPrintable(value);

      switch (name) {
        case 'BEGIN' when value.trim().toUpperCase() == 'VCARD':
          inCard = true;
          formatted = structured = null;
          numbers = [];
          emails = [];
        case 'END' when inCard && value.trim().toUpperCase() == 'VCARD':
          inCard = false;
          contacts.add(VCardContact(name: formatted ?? structured ?? '', numbers: numbers, emails: emails));
        case 'FN' when inCard:
          final text = _unescape(value).trim();
          if (text.isNotEmpty) formatted = text;
        case 'N' when inCard:
          // Family name; given name; further names; prefixes; suffixes.
          final parts = value.split(';').map((part) => _unescape(part).trim()).toList();
          final text = [
            if (parts.length > 3) parts[3],
            if (parts.length > 1) parts[1],
            if (parts.length > 2) parts[2],
            parts[0],
            if (parts.length > 4) parts[4],
          ].where((part) => part.isNotEmpty).join(' ');
          if (text.isNotEmpty) structured = text;
        case 'TEL' when inCard:
          // Version 4.0 may write a number as a "tel:" address. Of what is
          // left only what the keypad takes is kept - digits, "*", "#" and
          // "+": the text is the sender's, and it is shown and called as a
          // number, so it is one by the rule the user's own typing follows.
          final number = PhoneNormalizingFormatter.sanitize(
            _unescape(value).trim().replaceFirst(RegExp('^tel:', caseSensitive: false), ''),
          );
          if (number.isNotEmpty && numbers.length < maxValues && !numbers.contains(number)) numbers.add(number);
        case 'EMAIL' when inCard:
          final email = _unescape(value).trim();
          if (email.isNotEmpty && emails.length < maxValues && !emails.contains(email)) emails.add(email);
      }
    }
    return contacts;
  }

  /// The lines of a file, a line continued on the next - which then begins
  /// with a space or a tab, or follows a quoted-printable "=" - joined back.
  ///
  /// A line is kept as its pieces until it ends: a photo is thousands of
  /// continued lines, and joining each to the text so far, or looking through
  /// that text for the encoding again, would copy or read all of it every
  /// time - seconds of a frozen screen for a file of a megabyte.
  static List<String> _unfold(String text) {
    final lines = <String>[];
    // The line being joined: its pieces, none of them empty, whether it
    // names the quoted-printable encoding, and its last characters - a fold
    // may cut that name in two, so each piece is looked through with the end
    // of what came before it.
    const encoding = 'QUOTED-PRINTABLE';
    var pieces = <String>[];
    var quotedPrintable = false;
    var end = '';

    void add(String piece) {
      if (piece.isEmpty) return;
      pieces.add(piece);
      if (quotedPrintable) return;
      quotedPrintable = '$end$piece'.toUpperCase().contains(encoding);
      final seen = '$end$piece';
      end = seen.length < encoding.length ? seen : seen.substring(seen.length - encoding.length + 1);
    }

    var started = false;
    for (final raw in const LineSplitter().convert(text)) {
      final softBreak = quotedPrintable && pieces.isNotEmpty && pieces.last.endsWith('=');
      if (started && (raw.startsWith(' ') || raw.startsWith('\t'))) {
        add(raw.substring(1));
      } else if (softBreak) {
        // Without the "=" that broke the line.
        final last = pieces.removeLast();
        add(last.substring(0, last.length - 1));
        add(raw);
      } else {
        if (started) lines.add(pieces.join());
        started = true;
        pieces = [];
        quotedPrintable = false;
        end = '';
        add(raw);
      }
    }
    if (started) lines.add(pieces.join());
    return lines;
  }

  static String _decodeQuotedPrintable(String value) {
    final bytes = <int>[];
    for (var i = 0; i < value.length; i++) {
      final hex = value[i] == '=' && i + 2 < value.length
          ? int.tryParse(value.substring(i + 1, i + 3), radix: 16)
          : null;
      if (hex != null) {
        bytes.add(hex);
        i += 2;
      } else {
        bytes.addAll(utf8.encode(value[i]));
      }
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static String _escape(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll(';', r'\;')
        .replaceAll(',', r'\,')
        .replaceAll(RegExp(r'\r\n|\r|\n'), r'\n');
  }

  static String _unescape(String value) {
    return value.replaceAllMapped(RegExp(r'\\(.)'), (match) {
      final escaped = match.group(1)!;
      return escaped == 'n' || escaped == 'N' ? '\n' : escaped;
    });
  }
}
