import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/core_support.dart';

import '../helpers/helpers.dart';

void main() {
  // The mute control is offered only when the core advertises it. There is
  // nothing to probe with: a core without the functionality does not answer
  // the mute events at all - its fallback handler replies nothing - so a
  // client that offers the control anyway runs into its own push timeout
  // instead of an error. The same flag is how an operator switches the
  // functionality off for a deployment.
  group('the conversation mute control follows the core capability', () {
    FeatureAccess access({required List<String> flags, bool messagingTab = true}) {
      return FeatureAccess.create(
        AppConfig(
          mainConfig: AppConfigMain(
            bottomMenu: AppConfigBottomMenu(
              tabs: [
                if (messagingTab) const BottomMenuTabScheme.messaging(titleL10n: 'messaging', icon: '0xe0b7'),
                const BottomMenuTabScheme.keypad(titleL10n: 'keypad', icon: '0xe1ce'),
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

    test('the control is offered only for a core that advertises the mute, with messaging placed', () {
      for (final (flags, messagingTab, available, why) in [
        ([kChatMessagingFeatureFlag, kConversationMuteFeatureFlag], true, true, 'the mute alongside chats'),
        (
          [kSmsMessagingFeatureFlag, kConversationMuteFeatureFlag],
          true,
          true,
          'sms alone: the control lives there too',
        ),
        ([kChatMessagingFeatureFlag, kSmsMessagingFeatureFlag], true, false, 'a core that does not advertise the mute'),
        ([kChatMessagingFeatureFlag, kConversationMuteFeatureFlag], false, false, 'no messaging placed anywhere'),
        (<String>[], true, false, 'a core that advertises nothing'),
      ]) {
        expect(
          access(flags: flags, messagingTab: messagingTab).conversationMuteAvailable,
          available,
          reason: why,
        );
      }
    });
  });
}
