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
      VCardContact(name: 'Ann Lee', numbers: ['+1 202 555 0101']),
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

  test('a folded line is joined, and a tel: address gives its number', () {
    final contacts = read(
      'BEGIN:VCARD\r\nVERSION:4.0\r\nFN:Very Long\r\n  Name\r\nTEL;VALUE=uri:tel:+12025550103\r\nEND:VCARD\r\n',
    );

    expect(contacts.single.name, 'Very Long Name');
    expect(contacts.single.numbers, ['+12025550103']);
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
