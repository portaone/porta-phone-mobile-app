import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/theme_schema.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/core_support.dart';

void main() {
  final emptyEmbedded = EmbeddedMapper.map(const []);

  BottomMenuConfig mapTabs(
    List<BottomMenuTabScheme> tabs, {
    List<String> flags = const [],
    FeatureOverrides overrides = const FeatureOverrides(),
  }) {
    return BottomMenuMapper.map(
      AppConfig(
        mainConfig: AppConfigMain(bottomMenu: AppConfigBottomMenu(tabs: tabs)),
      ),
      emptyEmbedded,
      CoreSupportImpl(flags),
      overrides,
    );
  }

  group('BottomMenuMapper voicemail tab gated by the core capability', () {
    BottomMenuConfig mapWithVoicemail({required bool enabled, required List<String> flags}) {
      return mapTabs([
        BottomMenuTabScheme.voicemail(enabled: enabled, titleL10n: 'voicemail', icon: '0xe0b7'),
        const BottomMenuTabScheme.keypad(enabled: true, titleL10n: 'keypad', icon: '0xe1ce'),
      ], flags: flags);
    }

    // A section the server cannot fill would lead to a screen saying so, which
    // is worse than no entry - the same rule a sourceless contacts tab follows.
    test('the tab is offered only where it is enabled and the core advertises voicemail', () {
      for (final (enabled, flags, offered, why) in [
        (true, [kVoicemailFeatureFlag], true, 'a configured tab on a core that advertises voicemail'),
        (true, <String>[], false, 'a core that does not advertise voicemail drops the tab'),
        (false, [kVoicemailFeatureFlag], false, 'a disabled tab'),
      ]) {
        final config = mapWithVoicemail(enabled: enabled, flags: flags);

        expect(config.tabs.whereType<VoicemailBottomMenuTab>(), offered ? isNotEmpty : isEmpty, reason: why);
        if (offered) expect(config.getTabEnabled<VoicemailBottomMenuTab>(), isNotNull, reason: why);
      }
    });
  });

  group('BottomMenuMapper recents call history gated by local flag AND callHistory capability', () {
    bool? resolvedSupportsCallHistory({required bool localFlag, required List<String> flags, bool? firebaseOverride}) {
      final config = mapTabs(
        [
          BottomMenuTabScheme.recents(
            enabled: true,
            titleL10n: 'recents',
            icon: '0xe03a',
            supportsCallHistory: localFlag,
          ),
          const BottomMenuTabScheme.keypad(enabled: true, titleL10n: 'keypad', icon: '0xe1ce'),
        ],
        flags: flags,
        overrides: FeatureOverrides(isCallHistoryEnabled: firebaseOverride),
      );
      return config.getTabEnabled<RecentsBottomMenuTab>()?.supportsCallHistory;
    }

    test('call history needs the capability, and the local flag unless a firebase override decides', () {
      const advertised = [kCallHistoryFeatureFlag];
      for (final (localFlag, flags, firebaseOverride, expected, why) in <(bool, List<String>, bool?, bool, String)>[
        (true, advertised, null, true, 'local flag AND callHistory advertised'),
        (true, [], null, false, 'callHistory NOT advertised (local call log fallback)'),
        (false, advertised, null, false, 'local flag false even when callHistory advertised'),
        (false, [], null, false, 'local flag false and callHistory NOT advertised'),
        (false, advertised, true, true, 'override true lifts a false local flag when advertised'),
        (true, advertised, false, false, 'override false suppresses a true local flag even when advertised'),
        (false, [], true, false, 'override true cannot bypass a missing callHistory capability'),
      ]) {
        expect(
          resolvedSupportsCallHistory(localFlag: localFlag, flags: flags, firebaseOverride: firebaseOverride),
          expected,
          reason: why,
        );
      }
    });
  });

  group('BottomMenuMapper external contact source gating by the extensions capability', () {
    BottomMenuTabScheme contactsScheme(List<String> sources) {
      return BottomMenuTabScheme.contacts(
        enabled: true,
        titleL10n: 'contacts',
        icon: '0xee35',
        contactSourceTypes: sources,
      );
    }

    ContactsBottomMenuTab? contactsTab(List<String> sources, List<String> flags) {
      final config = mapTabs([
        contactsScheme(sources),
        const BottomMenuTabScheme.keypad(enabled: true, titleL10n: 'keypad', icon: '0xe1ce'),
      ], flags: flags);
      return config.getTabEnabled<ContactsBottomMenuTab>();
    }

    test('the external source stays only where extensions is advertised; a tab left without sources goes', () {
      for (final (sources, flags, expected, why) in <(List<String>, List<String>, List<ContactSourceType>?, String)>[
        (
          ['local', 'external'],
          [kExtensionsFeatureFlag],
          [ContactSourceType.local, ContactSourceType.external],
          'keeps external source when extensions is advertised',
        ),
        (['local', 'external'], [], [ContactSourceType.local], 'drops external source when not advertised'),
        (['external'], [], null, 'drops the whole tab when only external is configured and unsupported'),
        (['external'], [kExtensionsFeatureFlag], [ContactSourceType.external], 'keeps an external-only tab'),
      ]) {
        final tab = contactsTab(sources, flags);

        if (expected == null) {
          expect(tab, isNull, reason: why);
        } else {
          expect(tab?.contactSourceTypes, unorderedEquals(expected), reason: why);
        }
      }
    });
  });

  // Two entries of one identity render with one widget key and bring the bar
  // down with a duplicate-key crash, so a config that repeats a section must
  // keep only its first entry.
  group('BottomMenuMapper app bar of an embedded tab', () {
    EmbeddedBottomMenuTab mapEmbedded(BottomMenuTabScheme tab) => mapTabs([tab]).embeddedTabs.single;

    test('a tab that says nothing keeps the app bar; a page with a header of its own goes without it', () {
      // Every tab had the app bar before the setting.
      for (final (scheme, expected) in [
        (const BottomMenuTabScheme.embedded(titleL10n: 'inbox', icon: '0xe2ce', embeddedResourceId: 'inbox'), true),
        (
          const BottomMenuTabScheme.embedded(
            titleL10n: 'inbox',
            icon: '0xe2ce',
            embeddedResourceId: 'inbox',
            showAppBar: false,
          ),
          false,
        ),
      ]) {
        final tab = mapEmbedded(scheme);

        expect(tab.showAppBar, expected);
      }
    });
  });

  group('BottomMenuMapper duplicate sections', () {
    BottomMenuTabScheme embedded(String id, {String? title}) {
      return BottomMenuTabScheme.embedded(titleL10n: title ?? id, icon: '0xe2ce', embeddedResourceId: id);
    }

    test('a repeated embedded id keeps only its first entry', () {
      final config = mapTabs([
        const BottomMenuTabScheme.keypad(titleL10n: 'keypad', icon: '0xe1ce'),
        embedded('help', title: 'first'),
        embedded('help', title: 'second'),
      ]);

      final embeddedTabs = config.embeddedTabs;
      expect(embeddedTabs, hasLength(1));
      expect(embeddedTabs.single.titleL10n, 'first');
    });

    test('embedded sections with distinct ids all stay', () {
      final config = mapTabs([embedded('help'), embedded('shop')]);

      expect(config.embeddedTabs.map((tab) => tab.id), ['help', 'shop']);
    });

    test('a repeated fixed section keeps only its first entry', () {
      final config = mapTabs([
        const BottomMenuTabScheme.keypad(titleL10n: 'first', icon: '0xe1ce'),
        const BottomMenuTabScheme.keypad(titleL10n: 'second', icon: '0xe1ce'),
        embedded('help'),
      ]);

      expect(config.tabs, hasLength(2));
      expect(config.getTabEnabled<KeypadBottomMenuTab>()!.titleL10n, 'first');
    });

    test('an embedded id spelled like a fixed kind is not mistaken for it', () {
      final config = mapTabs([
        const BottomMenuTabScheme.keypad(titleL10n: 'keypad', icon: '0xe1ce'),
        embedded('keypad'),
      ]);

      expect(config.tabs, hasLength(2));
    });

    test('ids differing only in first-letter case dedupe: the widget key capitalizes them into one', () {
      final config = mapTabs([embedded('help'), embedded('Help')]);

      expect(config.embeddedTabs, hasLength(1));
    });

    test('a disabled duplicate does not claim the identity', () {
      // The dedup filter runs after the enabled filter; were the order
      // flipped, the disabled first entry would swallow the enabled one.
      final config = mapTabs([
        const BottomMenuTabScheme.keypad(enabled: false, titleL10n: 'off', icon: '0xe1ce'),
        const BottomMenuTabScheme.keypad(titleL10n: 'on', icon: '0xe1ce'),
      ]);

      expect(config.tabs.whereType<KeypadBottomMenuTab>().single.titleL10n, 'on');
    });

    test('an entry dropped for having no contact sources does not claim the identity', () {
      // Same order dependency against the empty-contacts filter: without the
      // extensions capability the external-only entry is dropped first, so
      // the local one must survive the dedup.
      final config = mapTabs([
        const BottomMenuTabScheme.keypad(titleL10n: 'keypad', icon: '0xe1ce'),
        const BottomMenuTabScheme.contacts(titleL10n: 'external', icon: '0xee35', contactSourceTypes: ['external']),
        const BottomMenuTabScheme.contacts(titleL10n: 'local', icon: '0xee35', contactSourceTypes: ['local']),
      ]);

      final contacts = config.tabs.whereType<ContactsBottomMenuTab>().single;
      expect(contacts.titleL10n, 'local');
      expect(contacts.contactSourceTypes, [ContactSourceType.local]);
    });

    test('the survivor keeps its own flags: a dropped duplicate does not hand over initial', () {
      final config = mapTabs([
        const BottomMenuTabScheme.messaging(titleL10n: 'chats', icon: '0xe155'),
        const BottomMenuTabScheme.keypad(titleL10n: 'keypad', icon: '0xe1ce'),
        const BottomMenuTabScheme.keypad(initial: true, titleL10n: 'landing', icon: '0xe1ce'),
      ]);

      expect(config.tabs.whereType<KeypadBottomMenuTab>().single.initial, isFalse);
    });
  });
}
