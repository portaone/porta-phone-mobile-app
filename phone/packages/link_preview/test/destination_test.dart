import 'package:link_preview/link_preview.dart';
import 'package:test/test.dart';

void main() {
  bool previewable(String url) => isPreviewable(Uri.parse(url));

  group('isPreviewable', () {
    test('refuses what a preview may not be fetched from', () {
      final refused = <String, List<String>>{
        'no scheme': ['httpbin.org/get'],
        'plain http': ['http://example.com'],
        'another scheme': ['ftp://example.com/file'],
        'localhost': ['https://localhost/admin'],
        'an uppercase host is still checked': ['https://LOCALHOST/'],
        'a .local name': ['https://printer.local/'],
        'a .localhost name': ['https://app.localhost/'],
        'a .internal name': ['https://metadata.google.internal/'],
        'loopback': ['https://127.0.0.1/'],
        'a private 10/8 address': ['https://10.1.2.3/'],
        'a private 172.16/12 address': ['https://172.20.0.1/'],
        'the private 172.16/12 boundaries are exact': ['https://172.16.0.0/', 'https://172.31.255.255/'],
        'a private 192.168/16 address': ['https://192.168.1.1/'],
        'link-local': ['https://169.254.169.254/latest/meta-data'],
        'carrier-grade NAT': ['https://100.64.0.1/'],
        'the unspecified address': ['https://0.0.0.0/'],
        'multicast and reserved IPv4': ['https://224.0.0.1/', 'https://255.255.255.255/'],
        'IPv6 loopback': ['https://[::1]/'],
        'IPv6 unique local': ['https://[fd00::1]/'],
        'IPv6 link-local': ['https://[fe80::1]/'],
        'IPv6 multicast': ['https://[ff02::1]/'],
        'IPv4-mapped private': ['https://[::ffff:192.168.1.1]/'],
        'reserved top-level names': [
          for (final host in ['a.test', 'a.invalid', 'x.onion', 'router.home.arpa']) 'https://$host/',
        ],
        'no host': ['https:///path'],
        'a trailing dot does not get a name or an address past the checks': [
          for (final host in [
            'localhost.',
            'LOCALHOST.',
            'printer.local.',
            'router.home.arpa.',
            '127.0.0.1.',
            '10.0.0.1.',
            'a.test.',
          ])
            'https://$host/',
        ],
        // A browser and the system resolver read all of these as an address, most of them as 127.0.0.1.
        'an IPv4 address written in any but the canonical form': [
          for (final host in [
            '127.1',
            '2130706433',
            '0x7f000001',
            '0x7F000001',
            '0177.0.0.1',
            '0x7f.0.0.1',
            '127.0.0.01',
            '8.8.8.08',
            '1.2.3.4.5',
            '256.1.1.1',
            '0x',
          ])
            'https://$host/',
        ],
      };

      for (final MapEntry(key: description, value: urls) in refused.entries) {
        for (final url in urls) {
          expect(previewable(url), isFalse, reason: '$description: $url');
        }
      }
    });

    test('allows https to a public name or address', () {
      final allowed = <String, List<String>>{
        'a public name': ['https://example.com/a'],
        'just outside the private 172.16/12 range': ['https://172.15.255.255/', 'https://172.32.0.0/'],
        'an IPv4-mapped public address': ['https://[::ffff:8.8.8.8]/'],
        'a public IPv4 address in the canonical form': ['https://93.184.216.34/', 'https://8.8.8.8/'],
        'a public IPv6 address': ['https://[2606:2800:220:1::1]/'],
        'names with digits are names': [
          for (final host in ['a1.example.com', '123abc.com', 'example.com1', 'x0.example.org']) 'https://$host/',
        ],
        'a public name with a trailing dot': ['https://example.com./a'],
      };

      for (final MapEntry(key: description, value: urls) in allowed.entries) {
        for (final url in urls) {
          expect(previewable(url), isTrue, reason: '$description: $url');
        }
      }
    });
  });
}
