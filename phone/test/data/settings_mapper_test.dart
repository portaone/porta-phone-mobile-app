import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/core_support.dart';

void main() {
  group('SettingsMapper attachments row gated by what the core carries files in', () {
    const appConfig = AppConfig(
      settingsConfig: AppConfigSettings(
        sections: [
          AppConfigSettingsSection(
            enabled: true,
            titleL10n: 'section',
            items: [
              AppConfigSettingsItem(
                enabled: true,
                type: 'attachments',
                titleL10n: 'settings_ListViewTileTitle_attachments',
                icon: '0xe0b1',
              ),
            ],
          ),
        ],
      ),
    );
    const files = AttachmentsInfo(kinds: ['image']);

    bool shown(List<String> flags, MessagingInfo messaging) {
      final config = SettingsMapper.map(
        appConfig,
        const [],
        CoreSupportImpl(flags),
        TermsConfig(
          EmbeddedData(
            id: 'terms',
            uri: Uri.https('webtrit.com', '/terms'),
            reconnectStrategy: ReconnectStrategy.softReload,
          ),
        ),
        WebtritSystemInfo(
          core: CoreInfo(version: Version(1, 0, 0), messaging: messaging),
          postgres: PostgresInfo(),
        ),
      );
      return config.sections
          .expand((section) => section.items)
          .any((item) => item.flavor == SettingsFlavor.attachments);
    }

    test('is not shown where no kind of conversation carries files', () {
      expect(shown(const [kChatMessagingFeatureFlag, kSmsMessagingFeatureFlag], MessagingInfo.none), isFalse);
    });

    test('is shown where chats carry files', () {
      expect(
        shown(const [kChatMessagingFeatureFlag], const MessagingInfo(chat: ChatMessagingInfo(attachments: files))),
        isTrue,
      );
    });

    test('is shown where only group MMS carries files', () {
      expect(
        shown(const [kSmsMessagingFeatureFlag], const MessagingInfo(groupMms: GroupMmsInfo(attachments: files))),
        isTrue,
      );
    });

    test('is not shown for files of a kind of conversation the core does not offer', () {
      expect(
        shown(const [kSmsMessagingFeatureFlag], const MessagingInfo(chat: ChatMessagingInfo(attachments: files))),
        isFalse,
      );
      expect(shown(const [], const MessagingInfo(sms: SmsInfo(attachments: files))), isFalse);
    });
  });
}
