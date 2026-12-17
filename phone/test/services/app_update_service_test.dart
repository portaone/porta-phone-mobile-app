import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:in_app_update/in_app_update.dart';

import 'package:webtrit_phone/services/services.dart';

import '../mocks/app_update_info.dart';

void main() {
  late List<String> calls;
  late AppUpdateInfo info;
  late AppUpdateResult flexibleResult;

  AppUpdateService buildService({CanProceedWithUpdate? canProceed}) {
    return AppUpdateService(
      canProceed: canProceed,
      checkForUpdate: () async {
        calls.add('check');
        return info;
      },
      performImmediateUpdate: () async {
        calls.add('immediate');
        return AppUpdateResult.success;
      },
      startFlexibleUpdate: () async {
        calls.add('startFlexible');
        return flexibleResult;
      },
      completeFlexibleUpdate: () async {
        calls.add('completeFlexible');
      },
    );
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls = [];
    info = appUpdateInfo();
    flexibleResult = AppUpdateResult.success;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('no-op on non-Android platforms', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    await buildService().check();

    expect(calls, isEmpty);
  });

  test('no update available results in check only', () async {
    final finished = await buildService().check();

    expect(finished, isTrue);
    expect(calls, ['check']);
  });

  test('default priority runs the flexible flow and installs on success', () async {
    info = appUpdateInfo(
      updateAvailability: UpdateAvailability.updateAvailable,
      immediateUpdateAllowed: true,
      flexibleUpdateAllowed: true,
      availableVersionCode: 42,
    );

    await buildService().check();

    expect(calls, ['check', 'startFlexible', 'completeFlexible']);
  });

  test('priority at the threshold escalates to the immediate flow', () async {
    info = appUpdateInfo(
      updateAvailability: UpdateAvailability.updateAvailable,
      immediateUpdateAllowed: true,
      flexibleUpdateAllowed: true,
      updatePriority: 4,
    );

    await buildService().check();

    expect(calls, ['check', 'immediate']);
  });

  test('immediate is used when flexible is not allowed regardless of priority', () async {
    info = appUpdateInfo(
      updateAvailability: UpdateAvailability.updateAvailable,
      immediateUpdateAllowed: true,
      flexibleUpdateAllowed: false,
    );

    await buildService().check();

    expect(calls, ['check', 'immediate']);
  });

  test('a declined or failed flexible update ends the check without installing', () async {
    info = appUpdateInfo(
      updateAvailability: UpdateAvailability.updateAvailable,
      flexibleUpdateAllowed: true,
      availableVersionCode: 42,
    );
    for (final result in [AppUpdateResult.userDeniedUpdate, AppUpdateResult.inAppUpdateFailed]) {
      calls = [];
      flexibleResult = result;

      final finished = await buildService().check();

      expect(finished, isTrue, reason: '$result');
      expect(calls, ['check', 'startFlexible'], reason: '$result');
    }
  });

  test('download completed while away triggers install without a new prompt', () async {
    info = appUpdateInfo(installStatus: InstallStatus.downloaded);

    await buildService().check();

    expect(calls, ['check', 'completeFlexible']);
  });

  test('interrupted immediate update is resumed', () async {
    info = appUpdateInfo(updateAvailability: UpdateAvailability.developerTriggeredUpdateInProgress);

    await buildService().check();

    expect(calls, ['check', 'immediate']);
  });

  test('platform errors are swallowed and the next check still runs', () async {
    var shouldThrow = true;
    final service = AppUpdateService(
      checkForUpdate: () async {
        calls.add('check');
        if (shouldThrow) throw PlatformException(code: 'API_NOT_AVAILABLE');
        return info;
      },
      performImmediateUpdate: () async => AppUpdateResult.success,
      startFlexibleUpdate: () async => flexibleResult,
      completeFlexibleUpdate: () async {},
    );

    expect(await service.check(), isTrue, reason: 'a Play failure is not worth repeating');

    shouldThrow = false;
    await service.check();

    expect(calls, ['check', 'check']);
  });

  group('when an update may not take the screen', () {
    setUp(() {
      info = appUpdateInfo(
        updateAvailability: UpdateAvailability.updateAvailable,
        immediateUpdateAllowed: true,
        flexibleUpdateAllowed: true,
        availableVersionCode: 2,
      );
    });

    test('Play is not asked at all, and the check is worth repeating', () async {
      final finished = await buildService(canProceed: () async => false).check();

      expect(finished, isFalse);
      expect(calls, isEmpty);
    });

    test('nothing is shown, installed or resumed when the answer changes while Play is asked', () async {
      final found = info;
      final cases = <String, AppUpdateInfo>{
        'an update found is not shown': found,
        'an immediate update is not shown either': appUpdateInfo(
          updateAvailability: UpdateAvailability.updateAvailable,
          immediateUpdateAllowed: true,
          updatePriority: 5,
        ),
        'a downloaded update is not installed': appUpdateInfo(installStatus: InstallStatus.downloaded),
        'an interrupted immediate update is not resumed': appUpdateInfo(
          updateAvailability: UpdateAvailability.developerTriggeredUpdateInProgress,
        ),
      };
      for (final MapEntry(key: reason, value: update) in cases.entries) {
        calls = [];
        info = update;
        final answers = [true, false];

        await buildService(canProceed: () async => answers.removeAt(0)).check();

        expect(calls, ['check'], reason: reason);
      }
    });

    test('a download that ends after the answer changed is left for the next check to install', () async {
      var allowed = true;
      final download = Completer<AppUpdateResult>();
      final service = AppUpdateService(
        canProceed: () async => allowed,
        checkForUpdate: () async {
          calls.add('check');
          return info;
        },
        startFlexibleUpdate: () {
          calls.add('startFlexible');
          return download.future;
        },
        completeFlexibleUpdate: () async {
          calls.add('completeFlexible');
        },
      );

      final check = service.check();
      await pumpEventQueue();
      allowed = false;
      download.complete(AppUpdateResult.success);

      expect(await check, isFalse);
      expect(calls, ['check', 'startFlexible']);

      allowed = true;
      info = appUpdateInfo(installStatus: InstallStatus.downloaded);

      expect(await service.check(), isTrue);

      expect(calls, ['check', 'startFlexible', 'check', 'completeFlexible']);
    });
  });
}
