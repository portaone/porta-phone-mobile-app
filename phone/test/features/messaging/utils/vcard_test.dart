import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/utils/vcard.dart';

void main() {
  List<VCardContact> read(String text) => VCard.read(utf8.encode(text));

  test('what is written is read back', () {
    const contact = VCardContact(
      name: 'Doe; John, "JD"',
      numbers: ['+12025550101', '1123'],
      emails: ['john@example.com'],
    );

    expect(VCard.read(VCard.write(contact)), [contact]);
  });

  test('a file of another phone may hold several contacts', () {
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Ann Lee\r\nTEL;TYPE=CELL:+1 202 555 0101\r\nEND:VCARD\r\n'
      'BEGIN:VCARD\r\nVERSION:3.0\r\nN:Stone;Bob;;;\r\nitem1.TEL;type=pref:+12025550102\r\nEND:VCARD\r\n',
    );

    expect(contacts, const [
      // Written with spaces; kept as the digits it dials.
      VCardContact(name: 'Ann Lee', numbers: ['+12025550101']),
      VCardContact(name: 'Bob Stone', numbers: ['+12025550102']),
    ]);
  });

  test('the formatted name wins over the structured one', () {
    expect(read('BEGIN:VCARD\nN:Lee;Ann;;;\nFN:Annie\nEND:VCARD\n').single.name, 'Annie');
  });

  test('a version 2.1 name in quoted-printable is decoded, over a soft line break too', () {
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:2.1\r\n'
      'FN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=D0=9E=D0=BB=\r\n=D1=8F\r\n'
      'TEL;CELL:+380501234567\r\nEND:VCARD\r\n',
    );

    expect(contacts.single.name, 'Оля');
    expect(contacts.single.numbers, ['+380501234567']);
  });

  test('the name of the encoding cut by a fold is still read', () {
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:2.1\r\n'
      'FN;CHARSET=UTF-8;ENCODING=QUOTED-\r\n PRINTABLE:=41=\r\n=42\r\n'
      'END:VCARD\r\n',
    );

    expect(contacts.single.name, 'AB');
  });

  test('a folded line is joined, and a tel: address gives its number', () {
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:4.0\r\nFN:Very Long\r\n  Name\r\nTEL;VALUE=uri:tel:+12025550103\r\nEND:VCARD\r\n',
    );

    expect(contacts.single.name, 'Very Long Name');
    expect(contacts.single.numbers, ['+12025550103']);
  });

  test('a card with a large photo, folded or in quoted-printable, is read in step with its length', () {
    // A megabyte in lines of twenty characters: joined one by one to the text
    // so far it would be tens of gigabytes of copying.
    final folded = List.filled(50000, ' ${'A' * 20}').join('\r\n');
    final soft = List.filled(50000, '${'=41' * 6}=').join('\r\n');
    final watch = Stopwatch()..start();
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Photo\r\n'
      'PHOTO;ENCODING=b;TYPE=JPEG:AAAA\r\n$folded\r\n'
      'NOTE;ENCODING=QUOTED-PRINTABLE:$soft\r\n=41\r\n'
      'TEL:+12025550101\r\nEND:VCARD\r\n',
    );

    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(contacts.single, const VCardContact(name: 'Photo', numbers: ['+12025550101']));
  });

  test('a card is written with no more numbers and addresses than one is read with', () {
    final contact = VCardContact(
      name: 'Many',
      numbers: [for (var i = 0; i < 30; i++) '+1202555${i.toString().padLeft(4, '0')}'],
      emails: [for (var i = 0; i < 30; i++) 'a$i@example.com'],
    );

    final written = VCard.read(VCard.write(contact)).single;

    expect(written.numbers, contact.numbers.take(VCard.maxValues));
    expect(written.emails, contact.emails.take(VCard.maxValues));
  });

  test('no more contacts, numbers or addresses are taken than a screen can show', () {
    final numbers = [for (var i = 0; i < 300; i++) 'TEL:+1202555${i.toString().padLeft(4, '0')}'].join('\r\n');
    final emails = [for (var i = 0; i < 300; i++) 'EMAIL:a$i@example.com'].join('\r\n');
    final card = 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Many\r\n$numbers\r\n$emails\r\nEND:VCARD\r\n';
    final contacts = read(card * 200);

    expect(contacts, hasLength(VCard.maxContacts));
    expect(contacts.first.numbers, hasLength(VCard.maxValues));
    expect(contacts.first.numbers.first, '+12025550000');
    expect(contacts.first.emails, hasLength(VCard.maxValues));
  });

  test('a number is kept as the keypad would take it, and what is no number is dropped', () {
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Ann\r\n'
      'TEL:+1 (202) 555-0101\r\n'
      'TEL:sip:someone@example.com\r\n'
      'TEL:*72555411\r\n'
      'TEL:1123 ext. 5\r\n'
      'TEL:+12025550101\r\n'
      'END:VCARD\r\n',
    );

    // The second holds no digit that survives as a number; the last is the first again.
    expect(contacts.single.numbers, ['+12025550101', '*72555411', '11235']);
  });

  test('what holds no card gives no contact', () {
    expect(read('just some text'), isEmpty);
    expect(VCard.read(const [0xff, 0xfe, 0x00]), isEmpty);
  });

  test('a file name never holds what a path cannot', () {
    expect(VCard.fileNameOf(const VCardContact(name: 'A/B: C?')), 'A B  C.vcf');
    expect(VCard.fileNameOf(const VCardContact(name: '')), 'contact.vcf');
  });
}
