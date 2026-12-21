import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

const _tollFree = '+18005550100';
const _local = '+12025550101';

void main() {
  test('without a word from the core every number may send both', () {
    const rules = SmsSenderRules.any;

    expect(rules.canSendSms(_tollFree), isTrue);
    expect(rules.canSendGroupMms(_tollFree), isTrue);
    expect(rules.restrictsGroupMms, isFalse);
    expect(
      const MessagingConfig(
        coreSmsSupport: true,
        coreChatsSupport: false,
        tabEnabled: true,
        groupChatSupport: false,
        contactInfoVideoCallSupport: false,
      ).senderRules,
      SmsSenderRules.any,
    );
  });

  test('a toll-free number kept from SMS may still start a group, and the other way round', () {
    const noSms = SmsSenderRules(smsTollFree: false);
    const noGroups = SmsSenderRules(groupMmsTollFree: false);

    expect(noSms.canSendSms(_tollFree), isFalse);
    expect(noSms.canSendGroupMms(_tollFree), isTrue);
    expect(noSms.restrictsGroupMms, isFalse);

    expect(noGroups.canSendSms(_tollFree), isTrue);
    expect(noGroups.canSendGroupMms(_tollFree), isFalse);
    expect(noGroups.restrictsGroupMms, isTrue);
  });

  test('a number that is not toll-free is never kept from sending', () {
    const none = SmsSenderRules(smsTollFree: false, groupMmsTollFree: false);

    expect(none.canSendSms(_local), isTrue);
    expect(none.canSendGroupMms(_local), isTrue);
  });
}
