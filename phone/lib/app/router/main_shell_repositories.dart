import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:api/api.dart';

import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

/// The session-scoped repository layer of the main shell.
///
/// Everything here is built for the lifetime of an authenticated session on
/// top of the API client, the local database and the app-level singletons
/// provided above the shell. Extracted from [MainShell] as a widget of its own
/// so the layer reads as one unit and can be composed (or replaced) on its
/// own in tests.
class MainShellRepositories extends StatelessWidget {
  const MainShellRepositories({super.key, required this.apiClient, required this.child});

  /// The session's API client; owned by the shell state, which also listens to
  /// its session rejections.
  final WebtritApiClient apiClient;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Resolves the session snapshot the shell shadows above (see [MainShell]):
    // one configuration for the whole session, so the graph never reshapes.
    final featureAccess = context.read<FeatureAccess>();

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<WebtritApiClient>.value(value: apiClient),
        RepositoryProvider<FavoritesRepository>(
          create: (context) {
            final appDatabase = context.read<AppDatabase>();
            final apiClient = context.read<WebtritApiClient>();
            final apiToken = context.read<AppBloc>().state.session.token!;
            final core = context.read<SystemInfoRepository>().getLocalSystemInfo().core;

            final localDataSource = FavoritesLocalDataSourceDriftImpl(appDatabase);
            final remoteDataSource = FavoritesRemoteDataSourceApiImpl(apiClient: apiClient, apiToken: apiToken);

            return FavoritesRepositorySyncableImpl(
              localDataSource: localDataSource,
              remoteDataSource: remoteDataSource,
              connectivityService: context.read<ConnectivityService>(),
              remoteSyncEnabled: core.supportsRemoteFavorites,
            );
          },
        ),
        RepositoryProvider<SipSubscriptionsRepository>(
          create: (context) {
            final appDatabase = context.read<AppDatabase>();
            final apiClient = context.read<WebtritApiClient>();
            final apiToken = context.read<AppBloc>().state.session.token!;

            final localDataSource = SipSubscriptionsLocalDataSourceDriftImpl(appDatabase);
            final remoteDataSource = SipSubscriptionsRemoteDataSourceApiImpl(apiClient: apiClient, apiToken: apiToken);

            return SipSubscriptionsRepositorySyncableImpl(
              localDataSource: localDataSource,
              remoteDataSource: remoteDataSource,
              connectivityService: context.read<ConnectivityService>(),
              remoteSyncEnabled: featureAccess.sipPresenceConfig.subsSyncEnabled,
            );
          },
        ),
        RepositoryProvider<RecentsRepository>(
          create: (context) => RecentsRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<CallLogsRepository>(
          create: (context) => CallLogsRepository(appDatabase: context.read<AppDatabase>()),
        ),

        // TODO: Refactor dependency injection.
        RepositoryProvider<ContactsRepository>(
          create: (context) {
            final appDatabase = context.read<AppDatabase>();
            final webtritApiClient = context.read<WebtritApiClient>();

            final token = context.read<AppBloc>().state.session.token!;

            final supportsExtensions = featureAccess.coreSupport.supportsExtensions;
            final contactsRemoteDataSource = supportsExtensions
                ? ContactsRemoteDataSourceImpl(webtritApiClient, token)
                : null;
            final contactsLocalDataSource = ContactsLocalDataSourceImpl(appDatabase);

            return ContactsRepository(
              appDatabase: appDatabase,
              contactsRemoteDataSource: contactsRemoteDataSource,
              contactsLocalDataSource: contactsLocalDataSource,
            );
          },
        ),

        RepositoryProvider<LocalContactsRepository>(create: (context) => LocalContactsRepository()),
        RepositoryProvider<PushTokensRepository>(
          create: (context) => PushTokensRepository(
            webtritApiClient: context.read<WebtritApiClient>(),
            token: context.read<AppBloc>().state.session.token!,
          ),
        ),
        RepositoryProvider<ExternalContactsRepository>(
          create: (context) => ExternalContactsRepositoryV1Impl(
            webtritApiClient: context.read<WebtritApiClient>(),
            token: context.read<AppBloc>().state.session.token!,
          ),
        ),
        RepositoryProvider<SessionsRepository>(
          create: (context) =>
              SessionsRepositoryApiImpl(context.read<WebtritApiClient>(), context.read<AppBloc>().state.session.token!),
        ),
        RepositoryProvider<UserRepository>(
          create: (context) => UserRepository(
            remoteDatasource: UserRemoteDatasourceApiImpl(
              context.read<WebtritApiClient>(),
              context.read<AppBloc>().state.session.token!,
            ),
            localDatasource: context.read<UserLocalDatasource>(),
          ),
        ),
        // Resolves a phone number to a contact (and its display name) for the call
        // and keypad screens; previews override it with their own resolver.
        RepositoryProvider<ContactResolver>(
          create: (context) => DefaultContactResolver(
            contactsRepository: context.read<ContactsRepository>(),
            userRepository: context.read<UserRepository>(),
          ),
        ),
        RepositoryProvider<CallerIdSettingsRepository>(
          create: (context) {
            final core = context.read<SystemInfoRepository>().getLocalSystemInfo().core;
            final remoteSettingsSupport = core.supportsRemoteCallerIdSettings;
            if (remoteSettingsSupport) {
              return CallerIdSettingsRepositoryRemoteImpl(
                context.read<WebtritApiClient>(),
                context.read<AppBloc>().state.session.token!,
              );
            } else {
              return CallerIdSettingsRepositoryPrefsImpl(context.read<AppPreferences>());
            }
          },
          dispose: (repo) => repo.clear(),
        ),
        RepositoryProvider<PrivateGatewayRepository>(
          create: (context) => CustomPrivateGatewayRepository(
            context.read<WebtritApiClient>(),
            context.read<SecureStorage>(),
            context.read<AppBloc>().state.session.token!,
          ),
          dispose: disposeIfDisposable,
        ),
        RepositoryProvider<CallQueuesRepository>(
          create: (context) {
            if (!featureAccess.callCenterAvailable) return const EmptyCallQueuesRepository();

            // One read at the start of the session, so that whether this user
            // is an agent at all is known before they open the settings list.
            // The recurring reads are the screen's own polling task - they
            // reach the PBX, so they last exactly as long as the screen does.
            final session = context.read<AppBloc>().state.session;
            final appPreferences = context.read<AppPreferences>();

            return CallQueuesRepositoryApiImpl(
              apiClient: context.read<WebtritApiClient>(),
              token: session.token!,
              // Remembered for the NEXT session start, which is when the
              // bottom-menu section is decided - nothing can ask the backend
              // that early.
              onAgentKnown: (isAgent) => appPreferences.setCallCenterAgent(session.userId, isAgent),
            )..prime();
          },
          // Built with the session rather than at its first reader, which is
          // what makes the read at the top of it actually happen: the section
          // of the bottom menu is drawn from the answer it stores, and a
          // repository nobody touched would leave a new agent without that
          // section until they happened to open their settings.
          lazy: false,
          dispose: disposeIfDisposable,
        ),
        RepositoryProvider<VoicemailRepository>(
          create: (context) {
            final isVoicemailsEnabled = featureAccess.voicemailAvailable;

            if (isVoicemailsEnabled) {
              return VoicemailRepositoryImpl(
                webtritApiClient: context.read<WebtritApiClient>(),
                token: context.read<AppBloc>().state.session.token!,
                appDatabase: context.read<AppDatabase>(),
                trashSupported: featureAccess.voicemailTrashAvailable,
              );
            } else {
              return const EmptyVoicemailRepository();
            }
          },
        ),
        RepositoryProvider<IceServersRepository>(
          create: (context) {
            // Only a core that bundles STUN/TURN servers has a configuration to
            // serve; every other deployment keeps the public STUN fallback,
            // which the empty implementation returns without a request.
            if (!featureAccess.coreSupport.supportsBundledIceServers) return const EmptyIceServersRepository();

            return IceServersRepositoryImpl(
              webtritApiClient: context.read<WebtritApiClient>(),
              token: context.read<AppBloc>().state.session.token!,
            );
          },
          dispose: disposeIfDisposable,
        ),
        RepositoryProvider<AppRepository>(
          create: (context) => AppRepository(
            webtritApiClient: context.read<WebtritApiClient>(),
            token: context.read<AppBloc>().state.session.token!,
          ),
        ),
        RepositoryProvider<ChatsRepository>(
          create: (context) => ChatsRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<ChatsOutboxRepository>(
          create: (context) => ChatsOutboxRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<AttachmentPreparer>(create: (context) => const AttachmentPreparer()),
        // The attachments of messages: those of stored messages, and those
        // waiting to be sent. A thumbnail the core has none of is made by the
        // same code that makes one before sending.
        RepositoryProvider<AttachmentsRepository>(
          create: (context) => AttachmentsRepository(
            apiClient: context.read<WebtritApiClient>(),
            token: context.read<AppBloc>().state.session.token!,
            root: context.read<AppPath>().attachmentsCachePath,
            pictureThumbnail: context.read<AttachmentPreparer>().thumbnailOfPicture,
            videoThumbnail: context.read<AttachmentPreparer>().thumbnailOfVideoLink,
            videoFileThumbnail: context.read<AttachmentPreparer>().thumbnailOfVideo,
            appDatabase: context.read<AppDatabase>(),
          ),
          dispose: (repository) => repository.dispose(),
        ),
        // What of the messages is on screen now, told by their tiles and rows
        // and read by what fetches files ahead.
        RepositoryProvider<AttachmentsOnScreenRepository>(
          create: (context) => AttachmentsOnScreenRepositoryInMemoryImpl(),
        ),
        RepositoryProvider<AttachmentsOutboxRepository>(
          create: (context) => AttachmentsOutboxRepository(
            appDatabase: context.read<AppDatabase>(),
            apiClient: context.read<WebtritApiClient>(),
            token: context.read<AppBloc>().state.session.token!,
            filesPath: context.read<AppPath>().outboxAttachmentsPath,
            attachmentsRepository: context.read<AttachmentsRepository>(),
          ),
        ),
        RepositoryProvider<AttachmentPicker>(create: (context) => AttachmentPicker()),
        RepositoryProvider<VoiceRecorder>(create: (context) => VoiceRecorder()),
        RepositoryProvider<AttachmentActions>(
          create: (context) => AttachmentActions(copiesPath: context.read<AttachmentsRepository>().copiesPath),
        ),
        RepositoryProvider<SmsRepository>(create: (context) => SmsRepository(appDatabase: context.read<AppDatabase>())),
        RepositoryProvider<SmsOutboxRepository>(
          create: (context) => SmsOutboxRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<GroupMmsRepository>(
          create: (context) => GroupMmsRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<GroupMmsOutboxRepository>(
          create: (context) => GroupMmsOutboxRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<ConversationOutboxRepository>(
          create: (context) => ConversationOutboxRepository(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<MainScreenRouteStateRepository>(
          create: (context) => MainScreenRouteStateRepositoryDefaultImpl(),
        ),
        RepositoryProvider<MainShellRouteStateRepository>(
          create: (context) => MainShellRouteStateRepositoryAutoRouteImpl(),
        ),
        RepositoryProvider<RemotePushRepository>(create: (context) => RemotePushRepositoryBrokerImpl()),
        RepositoryProvider<LocalPushRepository>(create: (context) => LocalPushRepositoryFLNImpl()),
        RepositoryProvider<ActiveMessagePushsRepository>(
          create: (context) => ActiveMessagePushsRepositoryDriftImpl(appDatabase: context.read<AppDatabase>()),
        ),
        RepositoryProvider<CallToActionsRepository>(
          create: (context) => CallToActionsRepositoryImpl(
            webtritApiClient: context.read<WebtritApiClient>(),
            token: context.read<AppBloc>().state.session.token!,
          ),
        ),
        RepositoryProvider<SystemNotificationsLocalRepository>(
          create: (context) => SystemNotificationsLocalRepositoryDriftImpl(context.read<AppDatabase>()),
        ),
        RepositoryProvider<SystemNotificationsRemoteRepository>(
          create: (context) {
            final systemInfoRepository = context.read<SystemInfoRepository>();

            return SystemNotificationsRemoteRepositoryApiImpl(
              context.read<WebtritApiClient>(),
              context.read<AppBloc>().state.session.token!,
              includeDeleted: () =>
                  systemInfoRepository.getLocalSystemInfo().core.notificationDeletedRetentionDays != null,
            );
          },
        ),
        RepositoryProvider<LinesStateRepository>(create: (context) => LinesStateRepositoryInMemoryImpl()),
        RepositoryProvider<PresenceInfoRepository>(
          create: (context) => PresenceInfoRepositoryDriftImpl(context.read<AppDatabase>()),
        ),
        RepositoryProvider<DialogInfoRepository>(
          create: (context) => DialogInfoRepositoryDriftImpl(context.read<AppDatabase>()),
        ),
        RepositoryProvider<CdrsLocalRepository>(
          create: (context) => CdrsLocalRepositoryDriftImpl(context.read<AppDatabase>()),
        ),
        RepositoryProvider<CdrsRemoteRepository>(
          create: (context) => CdrsRemoteRepositoryApiImpl(
            context.read<WebtritApiClient>(),
            context.read<AppBloc>().state.session.token!,
          ),
        ),
        RepositoryProvider<CallRecordingsRepository>(
          create: (context) => CallRecordingsRepositoryImpl(
            context.read<WebtritApiClient>(),
            context.read<AppBloc>().state.session.token!,
          ),
        ),
        // Where the session's player takes its clips from and keeps them, the
        // one place that knows it: the player plays from it, the cache
        // settings size and clear it.
        RepositoryProvider<AudioClipStore>(
          create: (context) {
            final appPath = context.read<AppPath>();
            return AudioClipStore.forPlatform(
              shelves: {
                AudioClipShelf.voicemail: appPath.mediaCacheBasePath,
                AudioClipShelf.callRecordings: appPath.callRecordingsCacheBasePath,
              },
              playerCache: '${appPath.temporaryPath}/just_audio_cache',
            );
          },
          dispose: (store) => store.dispose(),
        ),
        RepositoryProvider<AppCacheManager>(
          create: (context) {
            final store = context.read<AudioClipStore>();

            return AppCacheManager(
              sections: [
                for (final (shelf, available) in [
                  (AudioClipShelf.voicemail, featureAccess.voicemailAvailable),
                  (AudioClipShelf.callRecordings, featureAccess.recordingsAvailable),
                ])
                  if (available && store.keeps(shelf)) KeptClipsCacheSection(store, shelf),
                DatabaseCacheSection(context.read<AppDatabase>(), context.read<CdrsLocalRepository>()),
              ],
            );
          },
        ),
      ],
      child: child,
    );
  }
}
