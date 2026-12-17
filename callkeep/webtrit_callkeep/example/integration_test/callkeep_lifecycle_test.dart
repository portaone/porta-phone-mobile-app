import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'helpers/callkeep_test_helpers.dart';

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Callkeep callkeep;
  var globalTearDownNeeded = true;

  setUp(() async {
    globalTearDownNeeded = true;
    callkeep = Callkeep();
    await callkeep.setUp(kTestOptions);
  });

  tearDown(() async {
    callkeep.setDelegate(null);
    if (globalTearDownNeeded) {
      try {
        await callkeep.tearDown().timeout(const Duration(seconds: 15));
      } catch (_) {}
    }
    await Future.delayed(kTearDownSettle);
  });

  // -------------------------------------------------------------------------
  // isSetUp state machine
  //
  // statusStream and currentStatus are kept in Dart by Callkeep itself; they are checked
  // against a fake platform in webtrit_callkeep/test/callkeep_status_test.dart.
  // -------------------------------------------------------------------------

  group('isSetUp state machine', () {
    testWidgets('isSetUp returns false after each tearDown and true after the setUp between', (WidgetTester _) async {
      // Android: ForegroundService persists after tearDown, so isSetUp() stays true. Only
      // assert where tearDown fully stops the platform side (iOS CallKit, web).
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        markTestSkipped('Android ForegroundService persists; isSetUp always true');
        return;
      }
      globalTearDownNeeded = false;
      await callkeep.tearDown();
      expect(await callkeep.isSetUp(), isFalse);

      await callkeep.setUp(kTestOptions);
      expect(await callkeep.isSetUp(), isTrue);

      await callkeep.tearDown();
      expect(await callkeep.isSetUp(), isFalse);
    });
  });

  // -------------------------------------------------------------------------
  // Multiple setUp/tearDown cycles
  // -------------------------------------------------------------------------

  group('multiple setUp/tearDown cycles', () {
    testWidgets('two tearDown and setUp cycles leave callkeep set up and active', (WidgetTester _) async {
      globalTearDownNeeded = false;

      // Cycle 1
      await callkeep.tearDown();
      expect(callkeep.currentStatus, CallkeepStatus.uninitialized);
      await callkeep.setUp(kTestOptions);
      expect(await callkeep.isSetUp(), isTrue);
      expect(callkeep.currentStatus, CallkeepStatus.active);

      // Cycle 2
      await callkeep.tearDown();
      await callkeep.setUp(kTestOptions);
      expect(await callkeep.isSetUp(), isTrue);
      expect(callkeep.currentStatus, CallkeepStatus.active);

      await callkeep.tearDown();
    });
  });
}
