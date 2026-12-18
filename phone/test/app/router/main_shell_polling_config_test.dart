import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:theme_schema/theme_schema.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/router/main_shell_services.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/features/contacts/contacts.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../../mocks/fake_app_lifecycle.dart';
import '../../helpers/feature_access_factories.dart';
import '../../mocks/fake_connectivity_service.dart';
import '../../mocks/feature_access_mocks.dart';

class _UserRepository extends Mock implements UserRepository {}

class _SystemInfoRepository extends Mock implements SystemInfoRepository {}

class _AppPreferences extends Mock implements AppPreferences {}

class _CallerIdSettingsRepository extends Fake implements CallerIdSettingsRepository {}

class _FavoritesRepository extends Fake implements FavoritesRepository {}

class _SipSubscriptionsRepository extends Fake implements SipSubscriptionsRepository {}

class _IceServersRepository extends Fake implements IceServersRepository {}

class _SecureStorage extends Mock implements SecureStorage {}

class _Callkeep extends Mock implements Callkeep {}

class _PushEnvironment extends Mock implements PushEnvironment {}

class _PushTokensRepository extends Mock implements PushTokensRepository {}

class _ExternalContactsRepository extends Mock implements ExternalContactsRepository {}

class _SystemNotificationsLocalRepository extends Mock implements SystemNotificationsLocalRepository {}

class _SystemNotificationsRemoteRepository extends Mock implements SystemNotificationsRemoteRepository {}

class _ContactsRepository extends Mock implements ContactsRepository {}

class _VoicemailRepository extends Mock implements VoicemailRepository {}

final _userInfo = UserInfo(
  numbers: Numbers(main: '1000', additional: []),
  balance: Balance(amount: 0, currency: 'USD'),
);

/// A session whose core supports the external directory and whose presence
/// mode is [hybridPresence]: the two inputs the contacts registration reads.
FeatureAccess _featureAccessWithContacts({required bool hybridPresence}) {
  // Hybrid presence needs a core that is aware of it (>= 0.28.0-alpha.1).
  final systemInfo = systemInfoWithSupported([kExtensionsFeatureFlag], coreVersion: Version(0, 28, 0));

  final snapshot = MockRemoteConfigSnapshot();
  when(() => snapshot.getBool(any())).thenReturn(null);
  when(() => snapshot.getBool(FeatureOverridesFactory.hybridPresenceEnabledKey)).thenReturn(hybridPresence);

  return FeatureAccess.create(
    createMockAppConfig(),
    [createMockTermsResource()],
    CoreSupportFactory.create(systemInfo),
    systemInfo,
    FeatureOverridesFactory.create(snapshot),
  );
}

/// A session whose core does or does not offer system notifications: the one
/// input the notifications registration reads.
FeatureAccess _featureAccessWithSystemNotifications({required bool supported}) {
  final systemInfo = systemInfoWithSupported(
    supported ? [kSystemNotificationsFeatureFlag] : const [],
    coreVersion: Version(0, 28, 0),
  );

  final snapshot = MockRemoteConfigSnapshot();
  when(() => snapshot.getBool(any())).thenReturn(null);

  return FeatureAccess.create(
    createMockAppConfig(),
    [createMockTermsResource()],
    CoreSupportFactory.create(systemInfo),
    systemInfo,
    FeatureOverridesFactory.create(snapshot),
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(_userInfo);
    registerFallbackValue(SnOutboxActionType.seen);
    registerFallbackValue(<SnOutboxState>[]);
    registerFallbackValue(const SystemNotificationOutboxEntry(notificationId: 0, actionType: SnOutboxActionType.seen));
  });
  tearDown(EnvironmentConfig.clearOverrides);

  for (final (hybridPresence, expectedSeconds) in <(bool, int)>[(true, 1800), (false, 300)]) {
    testWidgets('shell registers contacts at ${expectedSeconds}s when hybrid presence is $hybridPresence', (
      tester,
    ) async {
      final featureAccess = _featureAccessWithContacts(hybridPresence: hybridPresence);
      expect(featureAccess.sipPresenceConfig.hybridPresenceSupport, hybridPresence);
      expect(featureAccess.coreSupport.supportsExtensions, isTrue);

      final externalContacts = _ExternalContactsRepository();
      final contacts = _ContactsRepository();
      when(() => externalContacts.fetchContacts()).thenAnswer((_) async => const <ExternalContact>[]);
      when(() => contacts.syncExternalContacts(any())).thenAnswer((_) async {});

      final connectivity = await _pumpShell(
        tester,
        featureAccess: featureAccess,
        userInfo: _userInfo,
        extraProviders: [
          Provider<ExternalContactsRepository>.value(value: externalContacts),
          Provider<ContactsRepository>.value(value: contacts),
        ],
        readContactsSync: true,
      );

      // The leading refresh on connect is the first fetch; the next one must
      // arrive only after the registered base interval (plus its jitter).
      connectivity.setConnected(true);
      await tester.pump();
      verify(() => externalContacts.fetchContacts()).called(1);

      await tester.pump(Duration(seconds: expectedSeconds - 2));
      verifyNever(() => externalContacts.fetchContacts());

      final maximumJitter = Duration(milliseconds: (expectedSeconds * 1000 * 0.1).round());
      await tester.pump(const Duration(seconds: 2) + maximumJitter);
      verify(() => externalContacts.fetchContacts()).called(1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  for (final supported in <bool>[true, false]) {
    testWidgets('shell ${supported ? 'polls' : 'does not poll'} system notifications when the core '
        '${supported ? 'offers' : 'omits'} them', (tester) async {
      final featureAccess = _featureAccessWithSystemNotifications(supported: supported);
      expect(featureAccess.systemNotificationsConfig.systemNotificationsSupport, supported);

      final local = _SystemNotificationsLocalRepository();
      final remote = _SystemNotificationsRemoteRepository();
      // An empty store: the first cycle fetches history rather than updates.
      when(() => local.getLastUpdate()).thenAnswer((_) async => null);
      when(
        () => local.upsertNotifications(
          any(),
          silent: any(named: 'silent'),
          initialData: any(named: 'initialData'),
        ),
      ).thenAnswer((_) async {});
      when(() => remote.getHistory(limit: any(named: 'limit'))).thenAnswer((_) async => const <SystemNotification>[]);
      // The same feature gate also registers the outbox, whose cycle runs on
      // the same leading refresh; an empty queue keeps it out of the way.
      when(() => local.eventBus).thenAnswer((_) => const Stream<SystemNotificationEvent>.empty());
      when(
        () => local.getOutboxNotifications(
          actionType: any(named: 'actionType'),
          states: any(named: 'states'),
        ),
      ).thenAnswer((_) async => const <SystemNotificationOutboxEntry>[]);

      final connectivity = await _pumpShell(
        tester,
        featureAccess: featureAccess,
        userInfo: _userInfo,
        extraProviders: [
          Provider<SystemNotificationsLocalRepository>.value(value: local),
          Provider<SystemNotificationsRemoteRepository>.value(value: remote),
        ],
      );

      connectivity.setConnected(true);
      await tester.pump();

      if (!supported) {
        // No registration at all, so the feature costs nothing when the core
        // does not offer it - not even the leading refresh on connect.
        verifyNever(() => remote.getHistory(limit: any(named: 'limit')));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
        return;
      }

      verify(() => remote.getHistory(limit: any(named: 'limit'))).called(1);

      final seconds = EnvironmentConfig.SYSTEM_NOTIFICATIONS_POLLING_INTERVAL_SECONDS;
      await tester.pump(Duration(seconds: seconds - 2));
      verifyNever(() => remote.getHistory(limit: any(named: 'limit')));
      final maximumJitter = Duration(milliseconds: (seconds * 1000 * 0.1).round());
      await tester.pump(const Duration(seconds: 2) + maximumJitter);
      verify(() => remote.getHistory(limit: any(named: 'limit'))).called(1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shell drains the notifications outbox on its own interval', (tester) async {
    final featureAccess = _featureAccessWithSystemNotifications(supported: true);
    final local = _SystemNotificationsLocalRepository();
    final remote = _SystemNotificationsRemoteRepository();
    const pending = SystemNotificationOutboxEntry(notificationId: 7, actionType: SnOutboxActionType.seen);
    when(() => local.getLastUpdate()).thenAnswer((_) async => null);
    when(
      () => local.upsertNotifications(
        any(),
        silent: any(named: 'silent'),
        initialData: any(named: 'initialData'),
      ),
    ).thenAnswer((_) async {});
    when(() => remote.getHistory(limit: any(named: 'limit'))).thenAnswer((_) async => const <SystemNotification>[]);
    when(() => local.eventBus).thenAnswer((_) => const Stream<SystemNotificationEvent>.empty());
    when(
      () => local.getOutboxNotifications(
        actionType: any(named: 'actionType'),
        states: any(named: 'states'),
      ),
    ).thenAnswer((_) async => const [pending]);
    when(() => local.upsertOutboxNotification(any())).thenAnswer((_) async {});
    when(() => remote.markSystemNotificationAsSeen(any())).thenAnswer((_) async {});

    final connectivity = await _pumpShell(
      tester,
      featureAccess: featureAccess,
      userInfo: _userInfo,
      extraProviders: [
        Provider<SystemNotificationsLocalRepository>.value(value: local),
        Provider<SystemNotificationsRemoteRepository>.value(value: remote),
      ],
    );

    connectivity.setConnected(true);
    await tester.pump();
    verify(() => remote.markSystemNotificationAsSeen(7)).called(1);

    // The outbox has an interval of its own: the notifications sync ticking
    // must not drag the queue along with it.
    final syncSeconds = EnvironmentConfig.SYSTEM_NOTIFICATIONS_POLLING_INTERVAL_SECONDS;
    final outboxSeconds = EnvironmentConfig.SYSTEM_NOTIFICATIONS_OUTBOX_POLLING_INTERVAL_SECONDS;
    expect(outboxSeconds, greaterThan(syncSeconds));
    await tester.pump(Duration(seconds: syncSeconds * 2));
    verify(() => remote.getHistory(limit: any(named: 'limit'))).called(greaterThan(0));
    verifyNever(() => remote.markSystemNotificationAsSeen(any()));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('shell polls voicemail through its owner, once', (tester) async {
    final systemInfo = systemInfoWithSupported([kVoicemailFeatureFlag]);
    final appConfig = createMockAppConfig();
    final settings = MockAppConfigSettings();
    when(() => appConfig.settingsConfig).thenReturn(settings);
    when(() => settings.settingsSections).thenReturn(const [
      AppConfigSettingsSection(
        enabled: true,
        titleL10n: 'section',
        items: [AppConfigSettingsItem(enabled: true, type: 'voicemail', titleL10n: 'voicemail', icon: '0xe0b7')],
      ),
    ]);
    final snapshot = MockRemoteConfigSnapshot();
    when(() => snapshot.getBool(any())).thenReturn(null);
    final featureAccess = FeatureAccess.create(
      appConfig,
      [createMockTermsResource()],
      CoreSupportFactory.create(systemInfo),
      systemInfo,
      FeatureOverridesFactory.create(snapshot),
    );
    expect(featureAccess.voicemailAvailable, isTrue);
    final voicemail = _VoicemailRepository();
    when(() => voicemail.isActive).thenReturn(true);
    when(() => voicemail.refresh()).thenAnswer((_) async {});

    final connectivity = await _pumpShell(
      tester,
      featureAccess: featureAccess,
      extraProviders: [Provider<VoicemailRepository>.value(value: voicemail)],
    );

    // One read on the leading refresh: the owner's registration is the only
    // polling one, so the repository is not also polled directly. This does
    // not cover the connectivity-recovery refresh, which reads the repository
    // on its own after a debounce.
    connectivity.setConnected(true);
    await tester.pump();
    verify(() => voicemail.refresh()).called(1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('shell polls user info through its owner at the user interval', (tester) async {
    final userRepository = _UserRepository();
    final connectivity = await _pumpShell(tester, userRepositoryMock: userRepository);

    // Exactly one registration: the constructor list must not carry /user
    // beside the owner. The repository is no longer Refreshable, so it cannot
    // be registered directly at all; a second registration of the owner would
    // show up as a second fetch on the leading refresh.
    connectivity.setConnected(true);
    await tester.pump();
    verify(() => userRepository.getRemoteInfo()).called(1);

    final seconds = EnvironmentConfig.USER_REPOSITORY_POLLING_INTERVAL_SECONDS;
    await tester.pump(Duration(seconds: seconds - 2));
    verifyNever(() => userRepository.getRemoteInfo());
    final maximumJitter = Duration(milliseconds: (seconds * 1000 * 0.1).round());
    await tester.pump(const Duration(seconds: 2) + maximumJitter);
    verify(() => userRepository.getRemoteInfo()).called(1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

/// Pumps the shell services. [extraProviders] supply repositories a registration
/// under test needs; [readContactsSync] forces the contacts registration to be
/// created even if its provider is lazy; [userInfo] lets the contacts worker
/// filter by the current user instead of waiting on the user stream.
Future<FakeConnectivityService> _pumpShell(
  WidgetTester tester, {
  FeatureAccess? featureAccess,
  UserInfo? userInfo,
  List<SingleChildWidget> extraProviders = const [],
  bool readContactsSync = false,
  _UserRepository? userRepositoryMock,
}) async {
  final connectivity = FakeConnectivityService();
  addTearDown(connectivity.dispose);
  final userRepository = userRepositoryMock ?? _UserRepository();
  final systemInfoRepository = _SystemInfoRepository();
  // The user task is owned by UserInfoSync and runs the worker cycle against
  // this mock; the repository itself is only the store behind that cycle.
  when(() => userRepository.getLocalInfo()).thenReturn(userInfo);
  when(() => userRepository.getRemoteInfo()).thenAnswer((_) async => _userInfo);
  when(() => userRepository.storeInfo(any())).thenAnswer((_) async {});
  when(() => systemInfoRepository.isActive).thenReturn(false);
  // The notifications sync asks it, every cycle, for how long the core reports deletes.
  final systemInfo = createMockSystemInfo();
  when(() => systemInfoRepository.getLocalSystemInfo()).thenReturn(systemInfo);
  // The services bind the session to the install's push tokens; without Firebase
  // no token is asked for, so nothing is sent to the repository.
  final pushTokens = PushTokensServiceImpl(
    appPreferences: _AppPreferences(),
    secureStorage: _SecureStorage(),
    callkeep: _Callkeep(),
    pushEnvironment: _PushEnvironment(),
  );
  addTearDown(pushTokens.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<FeatureAccess>.value(value: featureAccess ?? featureAccessFor(createMockSystemInfo())),
        Provider<ConnectivityService>.value(value: connectivity),
        Provider<AppLifecycle>.value(value: FakeAppLifecycle()),
        Provider<UserRepository>.value(value: userRepository),
        Provider<SystemInfoRepository>.value(value: systemInfoRepository),
        // Where the notifications sync keeps the record of its last sync.
        Provider<AppPreferences>.value(value: _AppPreferences()),
        Provider<CallerIdSettingsRepository>.value(value: _CallerIdSettingsRepository()),
        Provider<FavoritesRepository>.value(value: _FavoritesRepository()),
        Provider<SipSubscriptionsRepository>.value(value: _SipSubscriptionsRepository()),
        Provider<IceServersRepository>.value(value: _IceServersRepository()),
        Provider<PushTokensService>.value(value: pushTokens),
        Provider<PushTokensRepository>.value(value: _PushTokensRepository()),
        ...extraProviders,
      ],
      child: MainShellServices(
        child: Builder(
          builder: (context) {
            if (readContactsSync) context.read<ExternalContactsSync>();
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );

  return connectivity;
}
