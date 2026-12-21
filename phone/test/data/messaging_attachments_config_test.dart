import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/core_support.dart';

import '../helpers/helpers.dart';

void main() {
  // What each kind of conversation may carry comes to the screens through
  // MessagingConfig, as system-info gives it: each kind its own, or none.
  group('the attachments of each kind of conversation', () {
    const chat = AttachmentsInfo(kinds: ['image', 'video', 'voice'], maxCount: 10, maxFileSize: 209715200);
    const sms = AttachmentsInfo(kinds: ['image', 'video'], maxCount: 10, maxMessageSize: 512000);
    const groupMms = AttachmentsInfo(kinds: ['image'], maxCount: 5, maxMessageSize: 300000);

    MessagingConfig configOf(MessagingInfo messaging) {
      return FeatureAccess.create(
        AppConfig(
          mainConfig: AppConfigMain(
            bottomMenu: AppConfigBottomMenu(
              tabs: [const BottomMenuTabScheme.messaging(titleL10n: 'messaging', icon: '0xe0b7')],
            ),
          ),
        ),
        [createMockTermsResource()],
        CoreSupportImpl(const [kChatMessagingFeatureFlag, kSmsMessagingFeatureFlag]),
        WebtritSystemInfo(
          core: CoreInfo(version: Version(1, 5, 2), messaging: messaging),
          postgres: PostgresInfo(version: '15.0'),
        ),
        const FeatureOverrides(),
      ).messagingConfig;
    }

    test('are each read from its own block', () {
      final config = configOf(
        const MessagingInfo(
          chat: ChatMessagingInfo(attachments: chat),
          sms: SmsInfo(attachments: sms),
          groupMms: GroupMmsInfo(available: true, maxRecipients: 9, attachments: groupMms),
        ),
      );

      expect(config.chatAttachments, chat);
      expect(config.smsAttachments, sms);
      expect(config.groupMmsAttachments, groupMms);
    });

    test('are none where the core gives none, as without a file store or a provider of MMS', () {
      final config = configOf(MessagingInfo.none);

      expect((config.chatAttachments, config.smsAttachments, config.groupMmsAttachments), (null, null, null));
    });

    test('of SMS and groups are none where only chats carry files', () {
      final config = configOf(
        const MessagingInfo(
          chat: ChatMessagingInfo(attachments: chat),
          groupMms: GroupMmsInfo(available: true, maxRecipients: 9),
        ),
      );

      expect(config.chatAttachments, chat);
      expect((config.smsAttachments, config.groupMmsAttachments), (null, null));
    });
  });
}
