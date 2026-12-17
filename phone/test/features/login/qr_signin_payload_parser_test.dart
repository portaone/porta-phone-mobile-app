import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  QrSigninPayloadParser parser({List<QrSigninFormatConfig>? formats, String? expectedHost}) {
    return QrSigninPayloadParser.fromConfig(
      formats == null
          ? QrSigninConfig(enabled: true, expectedHost: expectedHost)
          : QrSigninConfig(enabled: true, formats: formats, expectedHost: expectedHost),
    );
  }

  group('QrSigninPayloadParser', () {
    group('decoder chain', () {
      test('rejects payloads no decoder recognizes', () {
        for (final raw in ['https://example.com', 'hello world', '', ':user:pass@EXAMPLE', '[1, 2]', '{"a": 1}']) {
          final result = parser().parse(raw);

          expect((result as QrSigninParseFailure).error, QrSigninParseError.unrecognized, reason: raw);
        }
      });

      test('only the configured formats are probed', () {
        final uriOnly = parser(formats: const [QrSigninFormatConfig(type: 'uri')]);
        final jsonPayload = jsonEncode({'t': 'app-signin', 'user': 'user123', 'password': 'p@ss'});

        expect((uriOnly.parse(jsonPayload) as QrSigninParseFailure).error, QrSigninParseError.unrecognized);
        expect(uriOnly.parse('csc:user:pass@EXAMPLE'), isA<QrSigninCredentials>());
      });

      test('unknown format types are ignored, and a uri entry without schemes falls back to csc', () {
        final result = parser(
          formats: const [
            QrSigninFormatConfig(type: 'xml'),
            QrSigninFormatConfig(type: 'uri'),
          ],
        ).parse('csc:user:pass@EXAMPLE');

        expect(result, isA<QrSigninCredentials>());
      });
    });

    group('uri format', () {
      test('parses the canonical provisioning URI', () {
        final result = parser().parse('csc:user123x777:p%40ss777@EXAMPLE');

        expect(result, isA<QrSigninCredentials>());
        final credentials = result as QrSigninCredentials;
        expect(credentials.userRef, 'user123x777');
        expect(credentials.password, 'p@ss777');
      });

      test('decodes percent-encoded reserved characters in both segments', () {
        final result = parser().parse('csc:user%3Aname%40host:p%40s%3As%3Fword@EXAMPLE');

        final credentials = result as QrSigninCredentials;
        expect(credentials.userRef, 'user:name@host');
        expect(credentials.password, 'p@s:s?word');
      });

      test('trims surrounding whitespace', () {
        final result = parser().parse('  csc:user:pass@EXAMPLE \n');

        expect(result, isA<QrSigninCredentials>());
      });

      test('matches the scheme case-insensitively', () {
        expect(parser().parse('CSC:user:pass@EXAMPLE'), isA<QrSigninCredentials>());
      });

      test('accepts any configured scheme', () {
        final result = parser(
          formats: const [
            QrSigninFormatConfig(type: 'uri', schemes: ['csc', 'acme']),
          ],
        ).parse('acme:user:pass@EXAMPLE');

        expect(result, isA<QrSigninCredentials>());
      });

      test('returns the user reference alone when the password is empty or omitted', () {
        for (final raw in ['csc:user:@EXAMPLE', 'csc:user@EXAMPLE']) {
          final result = parser().parse(raw);

          expect(result, isA<QrSigninUserRefOnly>(), reason: raw);
          expect((result as QrSigninUserRefOnly).userRef, 'user', reason: raw);
        }
      });

      test('checks the host against the expected one', () {
        final cases = <(String?, String), Matcher>{
          // A matching expected host, regardless of case.
          ('EXAMPLE', 'csc:user:pass@example'): isA<QrSigninCredentials>(),
          // The test-version host marker.
          ('EXAMPLE', 'csc:user:pass@EXAMPLE*'): isA<QrSigninCredentials>(),
          // A foreign host when an expected host is configured.
          ('EXAMPLE', 'csc:user:pass@OTHER'): isA<QrSigninParseFailure>().having(
            (failure) => failure.error,
            'error',
            QrSigninParseError.hostMismatch,
          ),
          // Any host when no expected host is configured.
          (null, 'csc:user:pass@ANY-HOST'): isA<QrSigninCredentials>(),
        };
        for (final MapEntry(key: (expectedHost, raw), value: matcher) in cases.entries) {
          expect(parser(expectedHost: expectedHost).parse(raw), matcher, reason: '$expectedHost $raw');
        }
      });

      test('ignores unknown query parameters', () {
        final result = parser().parse('csc:user:pass@EXAMPLE?brand=acme&note=x%20y');

        expect(result, isA<QrSigninCredentials>());
      });

      test('rejects core override parameters in any letter case or padded with whitespace', () {
        final queries = [
          for (final key in ['core', 'tenant', 'core_url', 'tenant_id']) '$key=value',
          for (final key in ['CORE', 'Core', 'TENANT', 'Core_Url', 'TENANT_ID']) 'brand=acme&$key=value',
          for (final key in ['+core', 'core+', 'tenant%20']) '$key=value',
        ];
        for (final query in queries) {
          final result = parser().parse('csc:user:pass@EXAMPLE?$query');

          expect((result as QrSigninParseFailure).error, QrSigninParseError.coreOverrideNotAllowed, reason: query);
        }
      });

      test('accepts the password method and rejects any other, in any letter case', () {
        expect(parser().parse('csc:user:pass@EXAMPLE?m=password'), isA<QrSigninCredentials>());
        expect(parser().parse('csc:user:pass@EXAMPLE?M=password'), isA<QrSigninCredentials>());

        for (final query in [
          'm=autoprovision',
          'M=autoprovision',
          'm=password&M=autoprovision',
          'M=autoprovision&m=password',
        ]) {
          final result = parser().parse('csc:user:pass@EXAMPLE?$query');

          expect((result as QrSigninParseFailure).error, QrSigninParseError.unsupportedMethod, reason: query);
        }
      });

      test('rejects malformed bodies and broken percent-encoding', () {
        for (final raw in [
          'csc:userpassEXAMPLE',
          'csc:user:pass@',
          'csc:@EXAMPLE',
          'csc::pass@EXAMPLE',
          'csc:user%G1:pass@EXAMPLE',
          'csc:user:pass@EXAMPLE?x=%zz',
        ]) {
          final result = parser().parse(raw);

          expect((result as QrSigninParseFailure).error, QrSigninParseError.malformed, reason: raw);
        }
      });
    });

    group('json format', () {
      String payload(Map<String, Object?> fields) => jsonEncode({'t': 'app-signin', ...fields});

      test('parses a marker-discriminated credentials object', () {
        final result = parser().parse(payload({'v': 1, 'user': 'user123', 'password': 'p@ssword'}));

        expect(result, isA<QrSigninCredentials>());
        final credentials = result as QrSigninCredentials;
        expect(credentials.userRef, 'user123');
        expect(credentials.password, 'p@ssword');
      });

      test('accepts a code issued with the former marker', () {
        final former = jsonEncode({'t': 'webtrit-signin', 'user': 'user123', 'password': 'p'});

        expect(parser().parse(former), isA<QrSigninCredentials>());
      });

      test('the version defaults to 1 when absent', () {
        expect(parser().parse(payload({'user': 'user123', 'password': 'p'})), isA<QrSigninCredentials>());
      });

      test('rejects an unsupported version', () {
        final result = parser().parse(payload({'v': 2, 'user': 'user123', 'password': 'p'}));

        expect((result as QrSigninParseFailure).error, QrSigninParseError.unsupportedVersion);
      });

      test('returns the user reference alone when the password is missing or empty', () {
        for (final fields in [
          {'user': 'user123'},
          {'user': 'user123', 'password': ''},
        ]) {
          final result = parser().parse(payload(fields));

          expect(result, isA<QrSigninUserRefOnly>(), reason: '$fields');
          expect((result as QrSigninUserRefOnly).userRef, 'user123');
        }
      });

      test('validates the host against the expected one', () {
        final pinned = parser(expectedHost: 'EXAMPLE');
        final matching = payload({'user': 'u', 'password': 'p', 'host': 'example'});
        final foreign = payload({'user': 'u', 'password': 'p', 'host': 'OTHER'});
        final absent = payload({'user': 'u', 'password': 'p'});

        expect(pinned.parse(matching), isA<QrSigninCredentials>());
        expect((pinned.parse(foreign) as QrSigninParseFailure).error, QrSigninParseError.hostMismatch);
        expect((pinned.parse(absent) as QrSigninParseFailure).error, QrSigninParseError.hostMismatch);
      });

      test('rejects core override fields in any letter case or padded with whitespace', () {
        for (final key in [
          'core',
          'tenant',
          'core_url',
          'tenant_id',
          'CORE',
          'Tenant',
          'Core_Url',
          'TENANT_ID',
          ' core',
        ]) {
          final result = parser().parse(payload({'user': 'u', 'password': 'p', key: 'value'}));

          expect((result as QrSigninParseFailure).error, QrSigninParseError.coreOverrideNotAllowed, reason: key);
        }
      });

      test('field names of the structure stay case-sensitive', () {
        final result = parser().parse(payload({'USER': 'u', 'password': 'p'}));

        expect((result as QrSigninParseFailure).error, QrSigninParseError.malformed);
      });

      test('ignores unknown fields', () {
        final result = parser().parse(payload({'user': 'u', 'password': 'p', 'brand': 'acme'}));

        expect(result, isA<QrSigninCredentials>());
      });

      test('rejects a missing or non-string user reference', () {
        for (final fields in [
          <String, Object?>{'password': 'p'},
          {'user': '', 'password': 'p'},
          {'user': 42, 'password': 'p'},
        ]) {
          final result = parser().parse(payload(fields));

          expect((result as QrSigninParseFailure).error, QrSigninParseError.malformed, reason: '$fields');
        }
      });

      test('JSON without the marker falls through as unrecognized', () {
        final result = parser().parse(jsonEncode({'user': 'u', 'password': 'p'}));

        expect((result as QrSigninParseFailure).error, QrSigninParseError.unrecognized);
      });

      test('a dialect with renamed fields is a structure parameter, not a new decoder', () {
        final dialect = QrSigninPayloadParser([
          JsonQrSigninPayloadDecoder(
            structure: const JsonQrSigninStructure(
              markerKey: 'kind',
              markerValue: 'acme-login',
              userKey: 'username',
              passwordKey: 'pwd',
            ),
          ),
        ]);

        final result = dialect.parse(jsonEncode({'kind': 'acme-login', 'username': 'user123', 'pwd': 'p@ss'}));

        expect(result, isA<QrSigninCredentials>());
        final credentials = result as QrSigninCredentials;
        expect(credentials.userRef, 'user123');
        expect(credentials.password, 'p@ss');
        // The default shape is not this dialect's payload.
        final standard = dialect.parse(jsonEncode({'t': 'app-signin', 'user': 'u', 'password': 'p'}));
        expect((standard as QrSigninParseFailure).error, QrSigninParseError.unrecognized);
      });
    });
  });
}
