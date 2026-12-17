import 'package:test/test.dart';
import 'package:theme_schema/theme_schema.dart';

/// `resultStrategy` was added to embedded resources after configurations were already out
/// there, and configurations outlive the builds that read them; both directions must load.
void main() {
  EmbeddedResource parse(Map<String, Object?> extra) =>
      EmbeddedResource.fromJson({'id': 'login', 'uri': 'https://example.com/login', ...extra});

  group('resultStrategy of an embedded resource', () {
    test('is unset, not an error, for a value from a newer configuration', () {
      expect(parse({'resultStrategy': 'somethingNewer'}).resultStrategy, isNull);
    });
  });
}
