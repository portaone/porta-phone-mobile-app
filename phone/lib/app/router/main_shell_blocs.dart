import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:logging/logging.dart';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/router/post_call_refresh.dart';
import 'package:webtrit_phone/app/session/session.dart';
import 'package:webtrit_phone/app/session/signaling_inbound.dart';
import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

// Shares the shell's logger name so the log output stays as it was before the
// bloc layer moved into this file.
final _logger = Logger('MainShell');

/// Builds and wires up all feature-level BLoCs of the main shell.
///
/// This layer is responsible for application-wide state orchestration:
/// - Initializes domain-specific blocs (push tokens, recents, contacts sync, calls, messaging, unread counters, etc.)
///   with their required repositories and dependencies.
/// - Dispatches initial events (`Started`/`Init`) right after bloc creation to bootstrap feature flows.
/// - Provides higher-level status cubits (e.g. `SessionStatusCubit`, `RegisterStatusCubit`) that depend on lower-level
///   blocs.
/// - Ensures feature blocs are eagerly created (`lazy: false`) where necessary to guarantee immediate availability
///   (e.g. push tokens, contacts sync, session status).
///
/// Extracted from [MainShell] as a widget of its own so the layer reads as one
/// unit and can be composed (or replaced) on its own in tests. The shell keeps
/// ownership of the session-long collaborators ([callkeep], [signalingModule])
/// and passes them in.
class MainShellBlocs extends StatelessWidget {
  const MainShellBlocs({
    super.key,
    required this.callkeep,
    required this.signalingModule,
    required this.signalingInbound,
    required this.signalingReconnect,
    required this.child,
  });

  final Callkeep callkeep;

  /// Created and connected by the shell state before the first build so the
  /// WebSocket handshake runs in parallel while this layer is being built.
  final SignalingModule signalingModule;

  /// The session's signaling events, split per feature.
  final SignalingInbound signalingInbound;

  /// The session's reconnect policy, told by the call feature what it sees.
  final SignalingReconnect signalingReconnect;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Resolves the session snapshot the shell shadows above (see [MainShell]):
    // one configuration for the whole session, so the graph never reshapes.
    final featureAccess = context.read<FeatureAccess>();

    return MultiBlocProvider(
      providers: [
        BlocProvider<PushTokensBloc>(
          lazy: false,
          create: (context) {
            return PushTokensBloc(
              pushTokensRepository: context.read<PushTokensRepository>(),
              secureStorage: context.read<SecureStorage>(),
              appPreferences: context.read<AppPreferences>(),
              firebaseMessaging: kIsWeb ? null : context.read<FirebaseMessaging>(),
              callkeep: callkeep,
              pushEnvironment: context.read<PushEnvironment>(),
            )..add(const PushTokensEventStarted());
          },
        ),
        BlocProvider<RecentsBloc>(
          create: (context) {
            return RecentsBloc(
              recentsRepository: context.read<RecentsRepository>(),
              activeRecentsVisibilityFilterRepository: context.read<ActiveRecentsVisibilityFilterRepository>(),
            )..add(const RecentsStarted());
          },
        ),
        BlocProvider<LocalContactsSyncCubit>(
          lazy: false,
          create: (context) {
            final localContactsRepository = context.read<LocalContactsRepository>();
            final contactsAgreementStatusRepository = context.read<ContactsAgreementStatusRepository>();
            final appPermissions = context.read<AppPermissions>();

            Future<bool> isFutureEnabled() async {
              final contactTab = featureAccess.bottomMenuConfig.getTabEnabled<ContactsBottomMenuTab>();
              final contactSourceTypes = contactTab?.contactSourceTypes ?? [];
              return contactSourceTypes.contains(ContactSourceType.local);
            }

            Future<bool> isAgreementAccepted() async {
              final contactsAgreementStatus = contactsAgreementStatusRepository.getContactsAgreementStatus();
              return contactsAgreementStatus.isAccepted;
            }

            final cubit = LocalContactsSyncCubit(
              localContactsRepository: localContactsRepository,
              contactsRepository: context.read<ContactsRepository>(),
              isFeatureEnabled: isFutureEnabled,
              isAgreementAccepted: isAgreementAccepted,
              contactsAccess: () => appPermissions.contactsAccess(),
            );

            unawaited(cubit.refresh());
            return cubit;
          },
        ),
        BlocProvider<CallBloc>(
          create: (context) {
            final appBloc = context.read<AppBloc>();
            final notificationsBloc = context.read<NotificationsBloc>();
            final audioProcessingSettingsRepository = context.read<AudioProcessingSettingsRepository>();
            final encodingPresetRepository = context.read<EncodingPresetRepository>();
            final iceSettingsRepository = context.read<IceSettingsRepository>();
            final callAudioSettingsRepository = context.read<CallAudioSettingsRepository>();
            final peerConnectionSettingsRepository = context.read<PeerConnectionSettingsRepository>();
            final videoCapturingSettingsRepository = context.read<VideoCapturingSettingsRepository>();
            final encodingSettingsRepository = context.read<EncodingSettingsRepository>();
            final diagnosticService = context.read<DiagnosticService>();
            final analytics = context.read<AppAnalyticsRepository>();

            final encodingConfig = featureAccess.callConfig.encoding;
            final peerConnectionConfig = featureAccess.callConfig.peerConnection;
            final monitorInterval = featureAccess.loggingConfig.monitorCheckInterval;

            // Initialize media builder with app-configured audio/video constraints
            // Used to capture synchronized MediaStream (audio+video) for WebRTC track addition.
            final appPermissions = context.read<AppPermissions>();
            final voiceNoiseReduction = VoiceNoiseReduction.isSupported
                ? VoiceNoiseReduction(
                    isEnabled: () =>
                        audioProcessingSettingsRepository.getAudioProcessingSettings().voiceNoiseReduction ??
                        featureAccess.callConfig.audio.voiceNoiseReduction,
                  )
                : null;
            final userMediaBuilder = DefaultUserMediaBuilder(
              audioConstraintsBuilder: AudioConstraintsWithAppSettingsBuilder(audioProcessingSettingsRepository),
              audioTrackLifecycle: voiceNoiseReduction,
              videoConstraintsBuilder: VideoConstraintsWithAppSettingsBuilder(videoCapturingSettingsRepository),
              isCameraPermissionGranted: () => appPermissions.isPermissionGranted(Permission.camera),
            );
            // Initialize peer connection policy applier with app-specific negotiation rules
            final pearConnectionPolicyApplier = ModifyWithSettingsPeerConnectionPolicyApplier(
              peerConnectionSettingsRepository,
              peerConnectionConfig,
              userMediaBuilder,
            );
            // Used to resolve the contact (and its display name) of the caller
            final contactResolver = context.read<ContactResolver>();

            // The feature may be disabled for this session, in which case no
            // CDR refresh is requested after a call.
            final cdrsSync = context.readOrNull<CdrsSync>();
            final userInfoSync = context.read<UserInfoSync>();

            final callPeerConnectionManager = CallPeerConnectionManager(
              // The deployment's own STUN/TURN servers, resolved per connection so
              // a renewed TURN credential is picked up without rebuilding the bloc.
              factory: DefaultPeerConnectionFactory(
                iceServersResolver: context.read<IceServersRepository>().resolveIceServers,
                // Read per connection, not captured: the escape hatch is only
                // useful if flipping it reaches the next call.
                certificateVerificationResolver: () => iceSettingsRepository.resolveCertificateVerification(
                  featureAccess.callConfig.ice.certificateVerification,
                ),
              ),
              retrieveTimeout: kPeerConnectionRetrieveTimeout,
              monitorCheckInterval: monitorInterval,
              monitorDelegatesFactory: (callId, logger) => [LoggingRtpTrafficMonitorDelegate(logger: logger)],
            );

            final sdpMunger = ModifyWithEncodingSettings(
              encodingSettingsRepository,
              encodingConfig,
              encodingPresetRepository,
            );
            final localPushRepository = context.read<LocalPushRepository>();
            final userRepository = context.read<UserRepository>();
            final callerIdSettingsRepository = context.read<CallerIdSettingsRepository>();
            return CallBloc(
              callLogsRepository: context.read<CallLogsRepository>(),
              onMissedCall: (callId, callerName) => localPushRepository
                  .displayPush(AppLocalPush.missedCall(callId, context.l10n.notifications_missedCall_title, callerName))
                  .catchError((e) => _logger.warning('onMissedCall: $e')),
              linesStateRepository: context.read<LinesStateRepository>(),
              presenceInfoRepository: context.read<PresenceInfoRepository>(),
              dialogInfoRepository: context.read<DialogInfoRepository>(),
              presenceSettingsRepository: context.read<PresenceSettingsRepository>(),
              queuedTerminationRequestsRepository: context.read<QueuedTerminationRequestsRepository>(),
              // Outgoing SIP `from` policy: normalise the user's main number to
              // null (main line), or fall back to caller-ID matcher resolution.
              resolveOutgoingFromNumber: (callerFromNumber, destination) {
                final mainNumber = userRepository.getLocalInfo()?.numbers.main;
                if (callerFromNumber != null && callerFromNumber == mainNumber) return null;
                return callerFromNumber ??
                    callerIdSettingsRepository.getCallerIdSettings().resolveFromNumber(destination);
              },
              onSessionMissedReported: SessionInvalidationHandler(
                SessionVerifier(userRepository),
                performLogout: (resolution) => appBloc.add(
                  AppLogoutRequested(
                    reason: resolution is SessionPasswordChangeRequired
                        ? AppLogoutReason.passwordChangeRequired
                        : AppLogoutReason.sessionMissed,
                  ),
                ),
              ).onSessionMissedReported,
              submitNotification: (n) => notificationsBloc.add(NotificationsSubmitted(n)),
              isCameraPermissionGranted: () => appPermissions.isPermissionGranted(Permission.camera),
              callkeep: callkeep,
              sdpMunger: sdpMunger,
              conferenceAudioCodecs: encodingConfig.conferenceAudioCodecs,
              conferenceAudioProfiles: () => sdpMunger.settings?.conferenceAudioProfiles,
              sdpSanitizer: RemoteSdpSanitizer(settings: () => sdpMunger.settings),
              webRtcOptionsBuilder: WebrtcOptionsWithAppSettingsBuilder(audioProcessingSettingsRepository),
              userMediaBuilder: userMediaBuilder,
              voiceNoiseReductionFailed: voiceNoiseReduction?.failed,
              contactResolver: contactResolver,
              callErrorReporter: DefaultCallErrorReporter((n) => notificationsBloc.add(NotificationsSubmitted(n))),
              iceFilter: FilterWithAppSettings(iceSettingsRepository),
              peerConnectionPolicyApplier: pearConnectionPolicyApplier,
              sendPresenceSettings: featureAccess.sipPresenceConfig.hybridPresenceSupport,
              capabilities: featureAccess.callConfig.capabilities,
              speakerOnMinimize: () =>
                  callAudioSettingsRepository.resolveSpeakerOnMinimize(featureAccess.callConfig.audio),
              onCallEnded: PostCallRefresh(userInfoSync: userInfoSync, cdrsSync: cdrsSync).call,
              onDiagnosticReportRequested: (id, error) => diagnosticService.request(
                DiagnosticType.androidCallkeepOnly,
                extras: {'callId': id, 'error': error.name},
              ),
              onIceFailureFound: (finding, parameters) => analytics.logEvent(finding.eventName, parameters: parameters),
              callSignaling: ModuleCallSignaling(signalingModule, events: signalingInbound.call),
              signalingReconnect: signalingReconnect,
              signalingEvents: signalingInbound.call,
              callPeerConnectionManager: callPeerConnectionManager,
              connectivityService: context.read<ConnectivityService>(),
              appLifecycle: context.read<AppLifecycle>(),
              // One for the process (bootstrap): the plugin reports the end of a capture to one
              // delegate, which a bloc made again for the same sign-in shares with the old one.
              screenCapturer: context.read<ScreenCapturer>(),
              foregroundCallPushSignal: RemotePushBroker.pendingCallForegroundPushs,
            )..add(const CallStarted());
          },
        ),
        BlocProvider<MessagingBloc>(
          lazy: false,
          create: (context) {
            final session = context.read<AppBloc>().state.session;

            return MessagingBloc(
              createMessagingSocket(session.coreUrl!, session.token!, session.tenantId),
              featureAccess.messagingConfig,
              context.read<ChatsRepository>(),
              context.read<ChatsOutboxRepository>(),
              context.read<SmsRepository>(),
              context.read<SmsOutboxRepository>(),
              context.read<GroupMmsRepository>(),
              context.read<GroupMmsOutboxRepository>(),
              context.read<ConversationOutboxRepository>(),
              context.read<SessionRepository>(),
              context.read<AttachmentsRepository>(),
              context.read<AttachmentsOutboxRepository>(),
              context.read<AttachmentsSettingsRepository>(),
              context.read<ConnectivityService>(),
              context.read<AttachmentsOnScreenRepository>(),
              context.read<AppLifecycle>(),
            );
          },
        ),
        // Eager for the same reason as the counters around it: the unread
        // totals subtract the muted conversations from the first frame, and
        // the expiry timer has to be running whether or not anyone has opened
        // a screen that shows a mute. Before the counter, which reads it.
        BlocProvider<ConversationUserSettingsCubit>(
          lazy: false,
          create: (context) {
            return ConversationUserSettingsCubit(
              chatsRepository: context.read<ChatsRepository>(),
              smsRepository: context.read<SmsRepository>(),
              groupMmsRepository: context.read<GroupMmsRepository>(),
              appLifecycle: context.read<AppLifecycle>(),
            )..init();
          },
        ),
        BlocProvider<UnreadCountCubit>(
          create: (context) {
            return UnreadCountCubit(
              chatsRepository: context.read<ChatsRepository>(),
              smsRepository: context.read<SmsRepository>(),
              groupMmsRepository: context.read<GroupMmsRepository>(),
              sessionRepository: context.read<SessionRepository>(),
              userSettings: context.read<ConversationUserSettingsCubit>(),
              messagingConfig: featureAccess.messagingConfig,
            )..init();
          },
        ),
        BlocProvider(create: (_) => ChatsForwardingCubit()),
        // Eager: its count is what a badge reads, and a badge that starts
        // counting only once someone opens the screen it sits on is of no use
        // there. The messaging counter beside it is read by the navigation bar
        // on the first frame, so it is eager in effect already.
        BlocProvider<VoicemailSessionCubit>(
          lazy: false,
          create: (context) => VoicemailSessionCubit(
            repository: context.read<VoicemailRepository>(),
            contactsRepository: context.read<ContactsRepository>(),
          )..init(),
        ),
      ],
      child: Builder(
        builder: (context) {
          return MultiBlocProvider(
            providers: [
              BlocProvider(
                lazy: false,
                create: (_) => UserInfoCubit(context.read<UserRepository>(), syncRunner: context.read<UserInfoSync>()),
              ),
              BlocProvider(
                lazy: false,
                create: (_) {
                  final callBloc = context.read<CallBloc>();
                  final pushTokensBloc = context.read<PushTokensBloc>();
                  return PushDeliveryCubit(
                    supported: PlatformInfo.isAndroid,
                    pushServiceAvailability: pushTokensBloc.refreshAvailability,
                    pushToken: () => pushTokensBloc.state.pushToken,
                    incomingCallType: context.read<IncomingCallTypeRepository>().getIncomingCallType,
                    records: context.read<PushDeliveryRecordsRepository>(),
                    testPushes: RemotePushBroker.testForegroundPushs,
                    serverReachable: callBloc.state.status == CallStatus.ready,
                    serverReachability: callBloc.stream.map((state) => state.status == CallStatus.ready),
                    networkChanges: pushDeliveryNetworkNames(context.read<ConnectivityService>()),
                    pushTokenChanges: pushTokensBloc.stream.map((state) => state.pushToken),
                    channelProbe: PushDeliveryChannelProbe(host: EnvironmentConfig.PUSH_DELIVERY_PROBE_HOST),
                    requestTestPush: context.read<PushTokensRepository>().requestTestPush,
                  );
                },
              ),
              BlocProvider(
                lazy: false,
                create: (context) => SessionStatusCubit(
                  pushTokensBloc: context.read<PushTokensBloc>(),
                  callBloc: context.read<CallBloc>(),
                  appPermissions: context.read<AppPermissions>(),
                  pushDeliveryCubit: context.read<PushDeliveryCubit>(),
                ),
              ),
              BlocProvider(
                lazy: false,
                create: (_) =>
                    RegisterStatusCubit(context.read<AppRepository>(), context.read<RegisterStatusRepository>()),
              ),
              BlocProvider(
                lazy: false,
                create: (_) => SystemNotificationsCounterCubit(context.read<SystemNotificationsLocalRepository>()),
              ),
              BlocProvider(
                lazy: false,
                create: (_) => CallPullCubit(
                  userRepository: context.read<UserRepository>(),
                  dialogInfoRepository: context.read<DialogInfoRepository>(),
                  linesStateRepository: context.read<LinesStateRepository>(),
                  callPullVideoStrategy: featureAccess.callConfig.capabilities.callPullVideoStrategy,
                )..init(),
              ),
              // Where a feature leaves a request for somebody to be chosen.
              // Nothing here knows which features do that; they find it the
              // same way every other shell-long state is found.
              BlocProvider<DestinationPickingCubit>(create: (_) => DestinationPickingCubit()),
              BlocProvider<CallRoutingCubit>(
                lazy: false,
                create: (_) => CallRoutingCubit(
                  context.read<UserRepository>(),
                  context.read<LinesStateRepository>(),
                  context.read<CallerIdSettingsRepository>(),
                  context.read<ConnectivityService>(),
                ),
              ),
            ],
            child: SessionIssuesRefresher(child: child),
          );
        },
      ),
    );
  }
}
