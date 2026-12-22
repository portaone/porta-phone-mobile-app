import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

/// How far back each CDR cycle reads again where recordings are shown: well
/// past the time the switch takes to add a recording, with room for a long
/// call, whose recording takes longer to convert.
const _recordingsRevisit = Duration(minutes: 10);

/// About twice the time a switch takes to add a short call's recording to
/// its record (18-24 s measured).
const _recordingLateRefreshDelay = Duration(seconds: 45);

/// Bridge layers for background/periodic tasks between repositories and Blocs
/// (connectivity recovery, scheduled polling, auto-refresh on network restore),
/// and this session's share of the install's push tokens.
///
/// Extracted from [MainShell] as a widget of its own so the layer reads as one
/// unit and can be composed (or replaced) on its own in tests.
class MainShellServices extends StatelessWidget {
  const MainShellServices({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Resolves the session snapshot the shell shadows above (see [MainShell]):
    // one configuration for the whole session, so the graph never reshapes.
    final featureAccess = context.read<FeatureAccess>();
    return MultiProvider(
      providers: [
        // This session borrows the install's push tokens for as long as it lasts:
        // each token is sent to its Core, and nothing more once the shell goes.
        Provider<PushTokenSession>(
          create: (context) =>
              context.read<PushTokensService>().bind(context.read<PushTokensRepository>().insertOrUpdatePushToken),
          dispose: (context, session) => unawaited(session.end()),
          lazy: false,
        ),
        Provider(
          create: (context) => ConnectivityLifecycleService(
            connectivity: context.read<ConnectivityService>(),
            registrations: _connectivityRecoveryRegistrations(context),
          ),
          dispose: (context, service) => service.dispose(),
          lazy: false,
        ),
        Provider<PollingService>(
          create: (context) => PollingService(
            connectivityService: context.read<ConnectivityService>(),
            appLifecycle: context.read<AppLifecycle>(),
            registrations: _pollingRegistrations(context),
            options: PollingOptions(
              maxBackoff: Duration(seconds: EnvironmentConfig.POLLING_MAX_BACKOFF_SECONDS),
              leadingRefreshMinAgeCap: Duration(seconds: EnvironmentConfig.POLLING_LEADING_REFRESH_MIN_AGE_CAP_SECONDS),
              reachabilityTtl: Duration(seconds: EnvironmentConfig.POLLING_REACHABILITY_TTL_SECONDS),
              jitterRatio: EnvironmentConfig.POLLING_JITTER_PERCENT / 100,
            ),
          ),
          dispose: (context, service) => service.dispose(),
          lazy: false,
        ),
        // Declared after the service it reads: a provider in this list can
        // only reach the ones above it.
        Provider<CallQueuesPollingOwner>(
          create: (context) => CallQueuesPollingOwner(
            pollingService: context.read<PollingService>(),
            repository: context.read<CallQueuesRepository>(),
            interval: Duration(seconds: EnvironmentConfig.CALL_QUEUES_REPOSITORY_POLLING_INTERVAL_SECONDS),
          ),
          dispose: (context, owner) => owner.dispose(),
        ),
        Provider<UserInfoSync>(create: _createUserInfoSync, dispose: (context, sync) => sync.dispose(), lazy: false),
        if (featureAccess.coreSupport.supportsExtensions)
          Provider<ExternalContactsSync>(
            create: _createExternalContactsSync,
            dispose: (context, sync) => sync.dispose(),
            lazy: false,
          ),
        if (featureAccess.bottomMenuConfig.getTabEnabled<RecentsBottomMenuTab>()?.supportsCallHistory == true)
          Provider<CdrsSync>(create: _createCdrsSync, dispose: (context, sync) => sync.dispose(), lazy: false),
        Provider<CdrsHistoryWalk>(create: _createCdrsHistoryWalk),
        // One player for the session: one clip at a time across every screen
        // that plays audio, released with the session.
        ChangeNotifierProvider<AudioPlaybackService>(
          create: (context) =>
              AudioPlaybackService(appLifecycle: context.read<AppLifecycle>(), store: context.read<AudioClipStore>()),
        ),
        if (featureAccess.voicemailAvailable)
          Provider<VoicemailSync>(
            create: _createVoicemailSync,
            dispose: (context, sync) => sync.dispose(),
            lazy: false,
          ),
        if (featureAccess.systemNotificationsConfig.systemNotificationsSupport) ...[
          Provider<SystemNotificationsSync>(
            create: _createSystemNotificationsSync,
            dispose: (context, sync) => sync.dispose(),
            lazy: false,
          ),
          Provider<SystemNotificationsOutbox>(
            create: _createSystemNotificationsOutbox,
            dispose: (context, outbox) => outbox.dispose(),
            lazy: false,
          ),
        ],
      ],
      child: child,
    );
  }

  /// Builds a list of repositories that should be periodically polled by [PollingService].
  ///
  /// Each [PollingRegistration] defines:
  /// - the repository (listener) that needs to be refreshed,
  /// - the polling interval at which it should be triggered.
  ///
  /// Current registrations:
  /// - [UserInfoSyncWorker]: registered through its standard owner so the task is
  ///   reachable without exposing lifecycle control.
  /// - [SystemInfoRepository]: polled every 5 minutes to refresh system information.
  /// - [ExternalContactsSyncWorker]: registered through its standard owner so
  ///   state and manual refresh share one task without exposing lifecycle control.
  /// - [IceServersRepository]: polled every 5 minutes when the core bundles STUN/TURN servers.
  ///   The tick is a noop until the cached configuration approaches its expiration, so its only
  ///   job is to renew short-lived TURN credentials inside a long-running session.
  ///
  /// This method centralizes the polling configuration, so changes in polling logic or intervals
  /// can be made here without touching the [Provider] or [PollingService] setup.
  List<PollingRegistration> _pollingRegistrations(BuildContext context) {
    final cliSettingsRepository = context.read<CallerIdSettingsRepository>();
    final favoritesRepository = context.read<FavoritesRepository>();
    final sipSubscriptionsRepository = context.read<SipSubscriptionsRepository>();
    final iceServersRepository = context.read<IceServersRepository>();

    return [
      PollingRegistration(
        listener: context.read<SystemInfoRepository>(),
        interval: Duration(seconds: EnvironmentConfig.SYSTEM_INFO_REPOSITORY_POLLING_INTERVAL_SECONDS),
      ),
      if (cliSettingsRepository is CallerIdSettingsRepositoryRemoteImpl)
        PollingRegistration(
          listener: cliSettingsRepository,
          interval: Duration(seconds: EnvironmentConfig.CALLER_ID_SETTINGS_REPOSITORY_POLLING_INTERVAL_SECONDS),
        ),
      if (favoritesRepository is FavoritesRepositorySyncableImpl)
        PollingRegistration(
          listener: favoritesRepository,
          interval: Duration(seconds: EnvironmentConfig.FAVORITES_REPOSITORY_POLLING_INTERVAL_SECONDS),
        ),
      if (sipSubscriptionsRepository is SipSubscriptionsRepositorySyncableImpl)
        PollingRegistration(
          listener: sipSubscriptionsRepository,
          interval: Duration(seconds: EnvironmentConfig.SIP_SUBSCRIPTIONS_REPOSITORY_POLLING_INTERVAL_SECONDS),
        ),
      if (iceServersRepository is IceServersRepositoryImpl)
        PollingRegistration(
          listener: iceServersRepository,
          interval: Duration(seconds: EnvironmentConfig.ICE_SERVERS_REPOSITORY_POLLING_INTERVAL_SECONDS),
        ),
    ];
  }

  UserInfoSync _createUserInfoSync(BuildContext context) {
    final worker = UserInfoSyncWorker(userRepository: context.read<UserRepository>());
    return UserInfoSync(
      worker: worker,
      pollingService: context.read<PollingService>(),
      interval: Duration(seconds: EnvironmentConfig.USER_REPOSITORY_POLLING_INTERVAL_SECONDS),
      postCallRefreshDelay: Duration(seconds: EnvironmentConfig.POST_CALL_REFRESH_DELAY_SECONDS),
    );
  }

  ExternalContactsSync _createExternalContactsSync(BuildContext context) {
    final worker = ExternalContactsSyncWorker(
      userRepository: context.read<UserRepository>(),
      externalContactsRepository: context.read<ExternalContactsRepository>(),
      contactsRepository: context.read<ContactsRepository>(),
    );
    // Hybrid presence brings published status over signaling, so the list polls slowly; its
    // registration flag still marks contacts nobody publishes for, up to one interval old.
    // Otherwise the fetch is the presence source.
    final hybridPresence = context.read<FeatureAccess>().sipPresenceConfig.hybridPresenceSupport;
    return ExternalContactsSync(
      worker: worker,
      pollingService: context.read<PollingService>(),
      interval: Duration(seconds: EnvironmentConfig.externalContactsPollingSeconds(hybridPresence: hybridPresence)),
    );
  }

  /// Where recordings are shown, the switch adds one to a call's record some
  /// seconds after the call ends: the calls of the last minutes are read again
  /// on every cycle, and a second refresh follows the call.
  CdrsSync _createCdrsSync(BuildContext context) {
    final recordings = context.read<FeatureAccess>().recordingsAvailable;
    final worker = CdrsSyncWorker(
      context.read<CdrsLocalRepository>(),
      context.read<CdrsRemoteRepository>(),
      revisit: recordings ? _recordingsRevisit : Duration.zero,
    );
    return CdrsSync(
      worker: worker,
      pollingService: context.read<PollingService>(),
      interval: Duration(seconds: EnvironmentConfig.CDRS_REPOSITORY_POLLING_INTERVAL_SECONDS),
      postCallRefreshDelay: Duration(seconds: EnvironmentConfig.POST_CALL_REFRESH_DELAY_SECONDS),
      lateRefreshDelay: recordings ? _recordingLateRefreshDelay : null,
    );
  }

  /// Only where voicemail runs for this session ([FeatureAccess.voicemailAvailable]) - whichever
  /// placement offers it.
  VoicemailSync _createVoicemailSync(BuildContext context) {
    return VoicemailSync(
      worker: VoicemailSyncWorker(context.read<VoicemailRepository>()),
      pollingService: context.read<PollingService>(),
      interval: Duration(seconds: EnvironmentConfig.VOICEMAIL_REPOSITORY_POLLING_INTERVAL_SECONDS),
    );
  }

  /// One walk for the whole store: the lists share it, so they share the
  /// slices, the watermark and the rule that only one of them walks at a time.
  CdrsHistoryWalk _createCdrsHistoryWalk(BuildContext context) =>
      CdrsHistoryWalk(context.read<CdrsLocalRepository>(), context.read<CdrsRemoteRepository>());

  SystemNotificationsSync _createSystemNotificationsSync(BuildContext context) {
    final systemInfoRepository = context.read<SystemInfoRepository>();
    final worker = SystemNotificationsSyncWorker(
      context.read<SystemNotificationsLocalRepository>(),
      context.read<SystemNotificationsRemoteRepository>(),
      journal: SystemNotificationsSyncJournalPrefsImpl(context.read<AppPreferences>()),
      deletedRetention: () => _deletedNotificationRetention(systemInfoRepository),
    );
    return SystemNotificationsSync(
      worker: worker,
      pollingService: context.read<PollingService>(),
      interval: Duration(seconds: EnvironmentConfig.SYSTEM_NOTIFICATIONS_POLLING_INTERVAL_SECONDS),
    );
  }

  // For how long the core reports a deleted notification, or null for a core
  // that reports none. Zero days is its way of saying "without limit".
  Duration? _deletedNotificationRetention(SystemInfoRepository systemInfoRepository) {
    final days = systemInfoRepository.getLocalSystemInfo().core.notificationDeletedRetentionDays;
    return days == null ? null : Duration(days: days);
  }

  SystemNotificationsOutbox _createSystemNotificationsOutbox(BuildContext context) {
    final worker = SystemNotificationsOutboxWorker(
      context.read<SystemNotificationsLocalRepository>(),
      context.read<SystemNotificationsRemoteRepository>(),
    );
    return SystemNotificationsOutbox(
      worker: worker,
      pollingService: context.read<PollingService>(),
      interval: Duration(seconds: EnvironmentConfig.SYSTEM_NOTIFICATIONS_OUTBOX_POLLING_INTERVAL_SECONDS),
    );
  }

  /// Builds a list of listeners that should be registered in [ConnectivityLifecycleService].
  ///
  /// Each [ConnectivityRecoveryRegistration] defines:
  /// - a [Refreshable] listener to be refreshed automatically when connectivity is restored,
  /// - a [Suspendable] listener to be suspended automatically when connectivity is lost.
  ///
  /// Current registrations:
  /// - [VoicemailRepository]: refreshed when going online, but only if voicemail runs for this
  ///   session ([FeatureAccess.voicemailAvailable]) - whichever placement offers it.
  ///
  /// This method centralizes the connectivity recovery configuration, so changes in
  /// registration logic can be made here without touching the [Provider] or service setup.
  List<ConnectivityRecoveryRegistration> _connectivityRecoveryRegistrations(BuildContext context) {
    final isVoicemailsEnabled = context.read<FeatureAccess>().voicemailAvailable;

    return [if (isVoicemailsEnabled) ConnectivityRecoveryRegistration.refreshable(context.read<VoicemailRepository>())];
  }
}
