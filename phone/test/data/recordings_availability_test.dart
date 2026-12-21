import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/core_support.dart';

import '../helpers/helpers.dart';

void main() {
  // A recording is played from the call record that carries its id, and only
  // the history the server keeps carries one: the capability alone offers
  // nothing to a Recents that lists the calls of this phone.
  group('recordings are available with the server history and the capability', () {
    FeatureAccess access({required bool serverHistory, required List<String> flags}) {
      return FeatureAccess.create(
        AppConfig(
          mainConfig: AppConfigMain(
            bottomMenu: AppConfigBottomMenu(
              tabs: [
                BottomMenuTabScheme.recents(
                  enabled: true,
                  titleL10n: 'recents',
                  icon: '0xe03a',
                  supportsCallHistory: serverHistory,
                ),
                const BottomMenuTabScheme.keypad(enabled: true, titleL10n: 'keypad', icon: '0xe1ce'),
              ],
            ),
          ),
        ),
        [createMockTermsResource()],
        CoreSupportImpl(flags),
        null,
        const FeatureOverrides(),
      );
    }

    test('recordings need both the server history and the capability', () {
      final cases = <(String, bool, List<String>, bool)>[
        ('both', true, const [kCallHistoryFeatureFlag, kRecordingsFeatureFlag], true),
        ('the capability without the history flag', true, const [kRecordingsFeatureFlag], false),
        (
          'the capability with the history not chosen',
          false,
          const [kCallHistoryFeatureFlag, kRecordingsFeatureFlag],
          false,
        ),
        ('the server history without the capability', true, const [kCallHistoryFeatureFlag], false),
      ];
      for (final (reason, serverHistory, flags, expected) in cases) {
        expect(
          access(serverHistory: serverHistory, flags: flags).recordingsAvailable,
          expected,
          reason: reason,
        );
      }
    });
  });
}
