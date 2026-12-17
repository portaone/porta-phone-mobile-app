import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // ---------------------------------------------------------------------------
  // getCallDeliveryMode (Android only)
  // ---------------------------------------------------------------------------

  group(
    'getCallDeliveryMode (Android only)',
    skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android,
    () {
      final permissions = WebtritCallkeepPermissions();

      // The file never calls Callkeep.setUp: the permissions API is standalone.
      testWidgets('returns telecom or standalone on a real Android device, the same on a second call, without setUp', (
        WidgetTester _,
      ) async {
        final mode = await permissions.getCallDeliveryMode();
        expect(CallkeepAndroidCallDeliveryMode.values, contains(mode));
        expect(
          mode == CallkeepAndroidCallDeliveryMode.telecom || mode == CallkeepAndroidCallDeliveryMode.standalone,
          isTrue,
          reason: 'unknown is reserved for non-Android platforms; a real device must report telecom or standalone',
        );

        final second = await permissions.getCallDeliveryMode();
        expect(second, equals(mode));
      });
    },
  );

  // ---------------------------------------------------------------------------
  // non-Android behaviour
  // ---------------------------------------------------------------------------

  group('getCallDeliveryMode non-Android', skip: !kIsWeb && defaultTargetPlatform == TargetPlatform.android, () {
    testWidgets('returns unknown on non-Android platforms', (WidgetTester _) async {
      final mode = await WebtritCallkeepPermissions().getCallDeliveryMode();
      expect(mode, CallkeepAndroidCallDeliveryMode.unknown);
    });
  });
}
