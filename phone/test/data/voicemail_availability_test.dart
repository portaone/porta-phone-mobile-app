import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/core_support.dart';

import '../helpers/helpers.dart';

void main() {
  // Voicemail is placed by configuration and its data layer is shared by every
  // placement, so what runs is asked of the feature, not of one of its
  // placements. These pin that separation: the settings row keeps naming the
  // row alone, and availability answers for the whole feature.
  group('voicemail availability is asked of the feature, not of the settings row', () {
    const voicemailItem = AppConfigSettingsItem(
      enabled: true,
      type: 'voicemail',
      titleL10n: 'settings_ListViewTileTitle_voicemail',
      icon: '0xe0b7',
    );

    const themeModeItem = AppConfigSettingsItem(
      enabled: true,
      type: 'themeMode',
      titleL10n: 'settings_ListViewTileTitle_themeMode',
      icon: '0xe518',
    );

    FeatureAccess access({required bool settingsRow, required List<String> flags, bool bottomMenuTab = false}) {
      return FeatureAccess.create(
        AppConfig(
          mainConfig: AppConfigMain(
            bottomMenu: AppConfigBottomMenu(
              tabs: [
                if (bottomMenuTab) const BottomMenuTabScheme.voicemail(titleL10n: 'voicemail', icon: '0xe0b7'),
                const BottomMenuTabScheme.keypad(titleL10n: 'keypad', icon: '0xe1ce'),
              ],
            ),
          ),
          settingsConfig: AppConfigSettings(
            sections: [
              AppConfigSettingsSection(
                enabled: true,
                titleL10n: 'section',
                items: [if (settingsRow) voicemailItem, themeModeItem],
              ),
            ],
          ),
        ),
        [createMockTermsResource()],
        CoreSupportImpl(flags),
        null,
        const FeatureOverrides(),
      );
    }

    test('availability is the core flag and either placement; the settings row names the row alone', () {
      // The two placements are configured independently, and the data layer is
      // one for both - so either of them alone has to keep it running.
      for (final (settingsRow, bottomMenuTab, flags, rowEnabled, available, why) in [
        (true, false, [kVoicemailFeatureFlag], true, true, 'a configured row on a core that advertises voicemail'),
        (true, false, <String>[], false, false, 'a core that does not advertise voicemail'),
        (false, false, [kVoicemailFeatureFlag], false, false, 'no configured placement'),
        (false, true, [kVoicemailFeatureFlag], false, true, 'the bottom-menu tab alone'),
        (true, true, <String>[], null, false, 'a core without voicemail, however it is placed'),
      ]) {
        final featureAccess = access(settingsRow: settingsRow, bottomMenuTab: bottomMenuTab, flags: flags);

        if (rowEnabled != null) expect(featureAccess.settingsConfig.voicemailsEnabled, rowEnabled, reason: why);
        expect(featureAccess.voicemailAvailable, available, reason: why);
      }
    });

    test('the route guard follows availability, not the settings row', () {
      expect(
        access(settingsRow: true, flags: [kVoicemailFeatureFlag]).checker.isEnabled(FeatureFlag.voicemail),
        isTrue,
      );
      expect(
        access(settingsRow: false, flags: [kVoicemailFeatureFlag]).checker.isEnabled(FeatureFlag.voicemail),
        isFalse,
      );
    });
  });
  // The three WT-1878 controls each answer for themselves, and each dies with
  // voicemail. The trash one carries the heaviest consequence: read as false it
  // does not merely hide a control, it changes what deleting means.
  group('the three voicemail controls', () {
    const voicemailItem = AppConfigSettingsItem(
      enabled: true,
      type: 'voicemail',
      titleL10n: 'settings_ListViewTileTitle_voicemail',
      icon: '0xe0b7',
    );

    FeatureAccess access(List<String> flags) {
      return FeatureAccess.create(
        AppConfig(
          settingsConfig: AppConfigSettings(
            sections: [
              AppConfigSettingsSection(enabled: true, titleL10n: 'section', items: const [voicemailItem]),
            ],
          ),
        ),
        [createMockTermsResource()],
        CoreSupportImpl(flags),
        null,
        const FeatureOverrides(),
      );
    }

    test('each control follows its own flag and dies with voicemail', () {
      for (final (flags, voicemail, save, trash, forward, why) in [
        (
          [kVoicemailFeatureFlag, kVoicemailSaveFeatureFlag, kVoicemailForwardFeatureFlag],
          true,
          true,
          false,
          true,
          'each control follows its own flag',
        ),
        (
          [kVoicemailFeatureFlag, kVoicemailSaveFeatureFlag, kVoicemailTrashFeatureFlag, kVoicemailForwardFeatureFlag],
          true,
          true,
          true,
          true,
          'all three when the core offers all three',
        ),
        // The backend withdraws the three with voicemail, but the client does not
        // rely on that: a control cannot be offered where the feature does not run.
        (
          [kVoicemailSaveFeatureFlag, kVoicemailTrashFeatureFlag, kVoicemailForwardFeatureFlag],
          false,
          false,
          false,
          false,
          'none survives voicemail itself being withdrawn',
        ),
        ([kVoicemailFeatureFlag], true, false, false, false, 'voicemail alone offers none of the three'),
      ]) {
        final featureAccess = access(flags);

        expect(featureAccess.voicemailAvailable, voicemail, reason: why);
        expect(featureAccess.voicemailSaveAvailable, save, reason: why);
        expect(featureAccess.voicemailTrashAvailable, trash, reason: why);
        expect(featureAccess.voicemailForwardAvailable, forward, reason: why);
      }
    });
  });
}
