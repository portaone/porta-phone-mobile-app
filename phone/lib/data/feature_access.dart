import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';

final Logger _logger = Logger('FeatureAccess');

/// This class encapsulates the logic for configuring and managing various app features,
/// including login, bottom menu, settings, calls, messaging, and terms.
/// It initializes these features based on the provided `AppConfig` and `AppPreferences`.
///
/// Configuration Overview:
///
/// 1. **LoginFeature**: Configures custom login options, including embedded login screens
///    and available login actions. The login configuration is based on the data in `AppConfig`.
///
/// 2. **BottomMenuFeature**: Configures the bottom navigation menu, enabling/disabling specific tabs,
///    setting the initial tab, and caching the active tab preference. The tab configuration is sourced
///    from `AppConfig.mainConfig.bottomMenu`.
///
/// 3. **SettingsFeature**: Configures the app's settings screen by defining sections and items
///    based on the platform and the app configuration. It also handles embedded resources for settings items.
///    - **Embedded Resources**: Each setting item can either have an embedded resource linked via an `embeddedResourceId`
///      or by matching the resource's type. Resources are first searched by ID, and if not found, the class searches
///      by type (e.g., `terms` for privacy policy).
///    - **Resource Assignment Priority**:
///      - **First**, the `embeddedResourceId` within the setting item is checked.
///      - **Second**, if no `embeddedResourceId` is found, the resource is searched based on its type (e.g., `terms`).
///    - **Terms Handling**: If a setting item is related to terms (e.g., privacy policy) and no `embeddedResourceId`
///      is provided, `TermsFeature` is used to assign the appropriate terms resource.
///
/// 4. **CallFeature**: Configures call-related settings, including video call support,
///    and configurations for call transfer and encoding. The call configuration is derived from `AppConfig.callConfig`.
///
/// 5. **MessagingFeature**: Configures messaging features, including SMS and internal chat support, based on the
///    system's capabilities and the app configuration. It determines whether the messaging tab is displayed in the app
///    and enables corresponding messaging features.
///
/// 6. **TermsFeature**: Configures access to privacy policy and terms resources. It retrieves the privacy policy URL
///    from embedded resources and assigns it to the appropriate settings item when needed.
class FeatureAccess extends Equatable {
  const FeatureAccess._(
    this.embeddedConfig,
    this.loginConfig,
    this.bottomMenuConfig,
    this.settingsConfig,
    this.callConfig,
    this.messagingConfig,
    this.contactsConfig,
    this.termsConfig,
    this.systemNotificationsConfig,
    this.sipPresenceConfig,
    this.supportedConfig,
    this.coreSupport,
    this.overrides,
    this.loggingConfig,
    this.hasSystemInfo,
  );

  final EmbeddedConfig embeddedConfig;
  final LoginConfig loginConfig;
  final BottomMenuConfig bottomMenuConfig;
  final SettingsConfig settingsConfig;
  final CallConfig callConfig;
  final MessagingConfig messagingConfig;
  final ContactsConfig contactsConfig;
  final TermsConfig termsConfig;
  final SystemNotificationsConfig systemNotificationsConfig;
  final SipPresenceConfig sipPresenceConfig;
  final LoggingConfig loggingConfig;

  /// Represents the set of features explicitly supported and configured within the application's static [AppConfig].
  /// This includes features like theme mode and video call capabilities as defined in the application's build-time configuration.
  final SupportedConfig supportedConfig;

  /// Provides information about the underlying platform and system capabilities.
  /// This determines if certain features, such as voicemail, SMS, chats, system notifications,
  /// and SIP presence, are fundamentally supported by the device's operating system or environment.
  final CoreSupport coreSupport;

  /// Contains feature flags and configurations retrieved from a remote source,
  /// such as Firebase Remote Config. These overrides can dynamically enable or disable
  /// features at runtime, potentially modifying or extending the behavior defined
  /// by [supportedConfig] and [coreSupport].
  final FeatureOverrides overrides;

  /// Whether this configuration was built from system info the backend gave.
  ///
  /// A start with none stored builds one as if the backend supported nothing,
  /// and the capability checks above cannot tell it apart from a backend that
  /// really supports nothing. A session must not be mounted on such a
  /// configuration: it keeps the one it was mounted with.
  final bool hasSystemInfo;

  /// Whether voicemail runs for this session: the core advertises it, and the
  /// configuration offers it somewhere.
  ///
  /// Voicemail is placed by configuration, and a deployment may offer it from
  /// the settings list, from the bottom menu, or from both. Behind every
  /// placement is one data layer - one repository, one poll, one media cache -
  /// so what to run is asked here rather than of any single placement: a
  /// deployment that drops the settings row must not take the data layer, and
  /// with it every other placement, down with it.
  ///
  /// The core capability is restated here rather than left to the placements:
  /// gating once, at the top, is what keeps the answer right however a
  /// placement is configured.
  bool get voicemailAvailable =>
      coreSupport.supportsVoicemail &&
      (settingsConfig.voicemailsEnabled || bottomMenuConfig.getTabEnabled<VoicemailBottomMenuTab>() != null);

  /// Whether keeping a message is offered.
  ///
  /// The three below each answer for one control rather than for the feature,
  /// and each is false wherever voicemail itself does not run: the backend
  /// withdraws them with voicemail, and a placement that is configured away
  /// takes its controls with it. A control whose flag is false is absent, not
  /// shown switched off - the backend does not have the state behind it.
  bool get voicemailSaveAvailable => voicemailAvailable && coreSupport.supportsVoicemailSave;

  /// Whether deleting means the trash, with a way back from it.
  ///
  /// This one is not only about a control. A plain delete means the trash on
  /// every backend that has one, whether or not the client offers the trash, so
  /// a client reading this as false must delete permanently instead - or leave
  /// its user's messages occupying the mailbox with nothing able to reach them.
  bool get voicemailTrashAvailable => voicemailAvailable && coreSupport.supportsVoicemailTrash;

  /// Whether the call center queues run for this session.
  ///
  /// This answers the deployment's half of the question only. Whether the
  /// person signed in is an agent of any queue is the other half, and it cannot
  /// be answered here: the list is what carries it, an empty one meaning "not
  /// an agent", and reading it takes an authorised request that this object is
  /// built long before. So a placement gated on this alone must still hide
  /// itself once the list comes back empty.
  bool get callCenterAvailable => coreSupport.supportsCallCenter;

  /// Whether passing a message on to a colleague is offered.
  bool get voicemailForwardAvailable => voicemailAvailable && coreSupport.supportsVoicemailForward;

  /// Whether a call in the history plays its recording.
  ///
  /// Recordings come with the call history the server keeps: a Recents that
  /// lists the calls of this phone alone has no recording ids to play, so the
  /// capability is asked together with that.
  bool get recordingsAvailable =>
      coreSupport.supportsRecordings &&
      (bottomMenuConfig.getTabEnabled<RecentsBottomMenuTab>()?.supportsCallHistory ?? false);

  /// Whether muting one conversation's notifications is offered.
  ///
  /// Asked of messaging as a whole, the way the voicemail controls above are
  /// asked of voicemail: the control sits in a chat's info and in an SMS
  /// thread's menu, and whichever of the two a deployment runs, the capability
  /// answers the same. False means the control is absent, not shown switched
  /// off - a core that does not advertise the mute does not answer its events
  /// either, so there is no state behind the control and nothing to switch.
  bool get conversationMuteAvailable => messagingConfig.anyMessagingEnabled && coreSupport.supportsConversationMute;

  static FeatureAccess create(
    AppConfig appConfig,
    List<EmbeddedResource> embeddedResources,
    CoreSupport coreSupport,
    WebtritSystemInfo? systemInfo,
    FeatureOverrides featureOverrides, {
    bool callCenterAgent = false,
  }) {
    try {
      // Initialize basic features
      final embeddedConfig = EmbeddedMapper.map(embeddedResources);

      // Initialize dependent features
      // Note: TermsConfig must be initialized before SettingsConfig because Settings might fallback to Terms config.
      final termsConfig = TermsMapper.map(embeddedResources);

      final loginConfig = LoginMapper.map(appConfig, embeddedConfig.embeddedResources);
      final bottomMenuConfig = BottomMenuMapper.map(
        appConfig,
        embeddedConfig,
        coreSupport,
        featureOverrides,
        callCenterAgent: callCenterAgent,
      );
      final settingsConfig = SettingsMapper.map(appConfig, embeddedResources, coreSupport, termsConfig, systemInfo);
      final callConfig = CallMapper.map(appConfig, featureOverrides, systemInfo, embeddedResources: embeddedResources);
      final messagingConfig = MessagingMapper.map(appConfig, coreSupport, systemInfo);
      final contactsConfig = ContactsMapper.map(appConfig);
      final systemNotificationsConfig = SystemNotificationsMapper.map(coreSupport, appConfig, featureOverrides);
      final sipPresenceConfig = SipPresenceMapper.map(systemInfo, appConfig, featureOverrides);
      final loggingConfig = LoggingMapper.map(appConfig, featureOverrides);

      final supportedConfig = SupportedMapper.map(appConfig.supported);

      return FeatureAccess._(
        embeddedConfig,
        loginConfig,
        bottomMenuConfig,
        settingsConfig,
        callConfig,
        messagingConfig,
        contactsConfig,
        termsConfig,
        systemNotificationsConfig,
        sipPresenceConfig,
        supportedConfig,
        coreSupport,
        featureOverrides,
        loggingConfig,
        systemInfo != null,
      );
    } catch (e, stackTrace) {
      _logger.severe('Failed to initialize FeatureAccess', e, stackTrace);
      rethrow;
    }
  }

  @override
  List<Object?> get props => [
    embeddedConfig,
    loginConfig,
    bottomMenuConfig,
    settingsConfig,
    callConfig,
    messagingConfig,
    contactsConfig,
    termsConfig,
    systemNotificationsConfig,
    sipPresenceConfig,
    loggingConfig,
    supportedConfig,
    coreSupport,
    overrides,
    hasSystemInfo,
  ];
}

/// Mapper responsible for constructing [LoginConfig] from application configuration.
abstract final class LoginMapper {
  /// Maps [AppConfig] and pre-processed [EmbeddedData] to a [LoginConfig].
  // TODO(Serdun): Refactor login configuration to separate concerns more cleanly.
  // Currently, modeSelectActions control both the launch screen and the buttons on the login_mode_select_screen,
  // which leads to unclear and tightly coupled logic.
  static LoginConfig map(AppConfig appConfig, List<EmbeddedData> embeddedData) {
    final rawButtons = appConfig.loginConfig.modeSelect.modeSelectActions.where((button) => button.enabled);
    final buttons = <LoginModeAction>[];

    for (final action in rawButtons) {
      final loginFlavor = LoginFlavor.values.byName(action.type);
      final loginEmbeddedData = embeddedData.firstWhereOrNull((dto) => dto.id == action.embeddedId);

      if (loginEmbeddedData != null && loginFlavor == LoginFlavor.embedded) {
        buttons.add(
          LoginEmbeddedModeButton(
            titleL10n: action.titleL10n,
            flavor: loginFlavor,
            customLoginFeature: loginEmbeddedData,
          ),
        );
      } else if (loginFlavor == LoginFlavor.login) {
        buttons.add(LoginDefaultModeAction(titleL10n: action.titleL10n, flavor: loginFlavor));
      }
    }

    final qr = appConfig.loginConfig.qr;

    return LoginConfig(
      titleL10n: appConfig.loginConfig.modeSelect.greetingL10n,
      actions: List.unmodifiable(buttons),
      signinOrder: appConfig.loginConfig.signinOrderOrDefault,
      qrSignin: QrSigninConfig(
        enabled: qr.enabled,
        formats: [for (final format in qr.qrFormats) QrSigninFormatConfig(type: format.type, schemes: format.schemes)],
        expectedHost: qr.expectedHost,
      ),
      launchLoginPage: embeddedData.firstWhereOrNull(
        (it) => it.id == appConfig.loginConfig.common.fullScreenLaunchEmbeddedResourceId,
      ),
    );
  }
}

/// Mapper responsible for transforming [AppConfig] into [BottomMenuConfig].
abstract final class BottomMenuMapper {
  /// Maps [AppConfig] and [EmbeddedConfig] to a [BottomMenuConfig].
  ///
  /// [coreSupport] resolves capability-gated tab options - e.g. the recents tab uses server CDRs only
  /// when the adapter advertises call history, and the contacts tab keeps the `external` source only
  /// when it advertises the `extensions` capability.
  ///
  /// [overrides] carries remote (Firebase Remote Config) overrides; when defined they take precedence
  /// over the local config flag but never over a missing core capability.
  static BottomMenuConfig map(
    AppConfig appConfig,
    EmbeddedConfig embeddedConfig,
    CoreSupport coreSupport,
    FeatureOverrides overrides, {
    bool callCenterAgent = false,
  }) {
    final bottomMenu = appConfig.mainConfig.bottomMenu;

    if (bottomMenu.tabs.isEmpty) {
      throw Exception('Bottom menu configuration is missing or empty');
    }

    final seenIdentities = <String>{};
    final bottomMenuTabs = bottomMenu.tabs
        .where((tab) => tab.enabled)
        .map((tab) => _createBottomMenuTab(tab, embeddedConfig, coreSupport, overrides))
        .where((tab) => !(tab is ContactsBottomMenuTab && tab.contactSourceTypes.isEmpty))
        // A section the server cannot fill would draw an entry that leads to a
        // screen saying the feature is unavailable - worse than no entry.
        .where((tab) => !(tab is VoicemailBottomMenuTab && !coreSupport.supportsVoicemail))
        // Same reason as voicemail above, and with the second half of the
        // gate: a section that says "you are not an agent of any queue" is a
        // section nobody wants. Whether this person is an agent takes an
        // authorised request, which is made long after the tab set is built,
        // so what is read here is what the backend last answered for this
        // account - see AppPreferences.getCallCenterAgent. Someone who becomes
        // an agent mid-session gets the section at the next start; the settings
        // row, which asks live, is there for them in the meantime.
        .where((tab) => !(tab is CallCenterBottomMenuTab && !(coreSupport.supportsCallCenter && callCenterAgent)))
        // Two entries of one identity would render with one widget key and
        // bring the bar down with a duplicate-key crash. A config that
        // repeats a section keeps only its first entry, every property of
        // the dropped one included - a duplicate carrying the initial flag
        // does not hand it to the survivor. This filter has to stay AFTER
        // the two above: an entry they drop must not claim an identity.
        .where((tab) {
          // The identity is the very one the bar keys its entries by, so two
          // entries pass this filter only if their widget keys really differ.
          final identity = tab.navBarId;
          final first = seenIdentities.add(identity);
          if (!first) {
            _logger.warning('Bottom menu repeats section "$identity"; keeping only its first entry');
          }
          return first;
        })
        .toList();

    if (bottomMenuTabs.isEmpty) {
      throw Exception('No enabled tabs found in bottom menu configuration');
    }

    return BottomMenuConfig(tabs: List.unmodifiable(bottomMenuTabs), remembersSelectedTab: bottomMenu.cacheSelectedTab);
  }

  static BottomMenuTab _createBottomMenuTab(
    BottomMenuTabScheme tab,
    EmbeddedConfig embeddedConfig,
    CoreSupport coreSupport,
    FeatureOverrides overrides,
  ) {
    return switch (tab) {
      FavoritesTabScheme() => FavoritesBottomMenuTab(
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
      ),
      // Local flag (config) can be overridden by Firebase Remote Config, then gated by the core
      // capability: call history is shown only when the resolved local flag AND the server
      // callHistory capability are both true.
      RecentsTabScheme() => RecentsBottomMenuTab(
        supportsCallHistory:
            (overrides.isCallHistoryEnabled ?? tab.supportsCallHistory) && coreSupport.supportsCallHistory,
        layout: switch (tab.layout) {
          RecentsLayoutScheme.tabbed => RecentsLayout.tabbed,
          RecentsLayoutScheme.unified => RecentsLayout.unified,
        },
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
      ),
      CallCenterTabScheme() => CallCenterBottomMenuTab(
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
      ),
      ContactsTabScheme() => ContactsBottomMenuTab(
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
        layout: switch (tab.layout) {
          ContactsLayoutScheme.tabbed => const ContactsTabbedLayout(),
          ContactsLayoutScheme.unified => ContactsUnifiedLayout(favorites: tab.favorites),
        },
        contactSourceTypes: tab.contactSourceTypes
            .map((type) => ContactSourceType.values.byName(type))
            .where((type) => type != ContactSourceType.external || coreSupport.supportsExtensions)
            .toList(),
      ),
      KeypadTabScheme() => KeypadBottomMenuTab(
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
      ),
      MessagingTabScheme() => MessagingBottomMenuTab(
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
      ),
      VoicemailTabScheme() => VoicemailBottomMenuTab(
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
      ),
      EmbeddedTabScheme() => EmbeddedBottomMenuTab(
        id: tab.embeddedResourceId,
        enabled: tab.enabled,
        initial: tab.initial,
        titleL10n: tab.titleL10n,
        icon: tab.icon.toIconData(),
        data: embeddedConfig.embeddedResources.firstWhereOrNull((resource) => resource.id == tab.embeddedResourceId),
        showAppBar: tab.showAppBar,
      ),
    };
  }
}

/// Mapper responsible for building [SettingsConfig] by filtering items
/// based on platform support and core capabilities.
abstract final class SettingsMapper {
  /// Maps configuration, embedded resources, and core support to [SettingsConfig].
  static SettingsConfig map(
    AppConfig appConfig,
    List<EmbeddedResource> embeddedResources,
    CoreSupport coreSupport,
    TermsConfig termsConfig,
    WebtritSystemInfo? systemInfo,
  ) {
    final settingSections = <SettingsSection>[];
    bool hasVoicemail = false;

    for (final section in appConfig.settingsConfig.settingsSections.where((s) => s.enabled)) {
      final items = <SettingItem>[];

      for (final item in section.items.where((i) => i.enabled)) {
        final flavor = SettingsFlavor.values.byName(item.type);

        if (!_isFeatureSupportedByPlatform(flavor)) continue;
        if (!_isFeatureSupportedByCore(flavor, coreSupport)) continue;
        if (flavor == SettingsFlavor.attachments && !_carriesAttachments(coreSupport, systemInfo)) continue;

        if (flavor == SettingsFlavor.voicemail) {
          hasVoicemail = true;
        }

        final settingItem = SettingItem(
          titleL10n: item.titleL10n,
          icon: item.icon.toIconData(),
          iconColor: item.iconColor?.toColor(),
          data: _getEmbeddedDataResource(embeddedResources, item, flavor, termsConfig),
          flavor: flavor,
        );

        items.add(settingItem);
      }

      if (items.isNotEmpty) {
        settingSections.add(SettingsSection(titleL10n: section.titleL10n, items: items));
      }
    }

    return SettingsConfig(
      voicemailsEnabled: hasVoicemail,
      // Listing and revoking sessions is a core endpoint with no adapter
      // involvement, so there is no capability flag for it: the core version
      // decides. The row is not configurable, so nothing else gates it.
      sessionsEnabled: systemInfo?.core.supportsSessionTracking ?? false,
      sections: List.unmodifiable(settingSections),
    );
  }

  // TODO (Serdun): Move platform-specific configuration to a separate config file.
  static bool _isFeatureSupportedByPlatform(SettingsFlavor flavor) {
    return !(flavor == SettingsFlavor.network && !kIsWeb && !Platform.isAndroid);
  }

  static bool _isFeatureSupportedByCore(SettingsFlavor flavor, CoreSupport coreSupport) {
    return switch (flavor) {
      SettingsFlavor.voicemail => coreSupport.supportsVoicemail,
      SettingsFlavor.callCenter => coreSupport.supportsCallCenter,
      _ => true,
    };
  }

  /// Whether a kind of conversation the core has carries files, which the
  /// settings of attachments are about.
  static bool _carriesAttachments(CoreSupport coreSupport, WebtritSystemInfo? systemInfo) {
    final messaging = systemInfo?.core.messaging ?? MessagingInfo.none;
    return (coreSupport.supportsChats && messaging.chat.attachments != null) ||
        (coreSupport.supportsSms && (messaging.sms.attachments != null || messaging.groupMms.attachments != null));
  }

  static EmbeddedData? _getEmbeddedDataResource(
    List<EmbeddedResource> embeddedResources,
    AppConfigSettingsItem item,
    SettingsFlavor flavor,
    TermsConfig termsConfig,
  ) {
    final resource = embeddedResources.firstWhereOrNull((r) => r.id == item.embeddedResourceId);

    if (resource?.uriOrNull == null && flavor == SettingsFlavor.terms) {
      return termsConfig.configData;
    }

    if (resource?.uriOrNull == null) return null;

    final reconnectStrategy = resource?.reconnectStrategy != null
        ? ReconnectStrategy.values.byName(resource!.reconnectStrategy!)
        : ReconnectStrategy.softReload;

    return EmbeddedData(
      id: resource!.id,
      uri: resource.uriOrNull!,
      reconnectStrategy: reconnectStrategy,
      titleL10n: item.titleL10n,
      enableConsoleLogCapture: resource.enableConsoleLogCapture,
    );
  }
}

/// Mapper responsible for constructing [CallCapabilitiesConfig] from application configuration
/// and environment settings.
abstract final class CallMapper {
  /// Maps [AppConfig] to [CallCapabilitiesConfig].
  ///
  /// [embeddedResources] are where the CRM button finds its page; without
  /// them there is no button.
  static CallConfig map(
    AppConfig appConfig,
    FeatureOverrides featureOverrides,
    WebtritSystemInfo? systemInfo, {
    List<EmbeddedResource> embeddedResources = const [],
  }) {
    final rawCallConfig = appConfig.callConfig;
    final transferConfig = rawCallConfig.transfer;
    final encodingConfig = rawCallConfig.encoding;
    final peerConnectionConfig = rawCallConfig.peerConnection;
    final iceConfig = rawCallConfig.ice;
    final audioConfig = rawCallConfig.audio;
    final defaultPresetOverride = encodingConfig.defaultPresetOverride;

    // Determine if the media settings UI should be accessible
    final encodingViewEnabled = appConfig.settingsConfig.settingsSections.any(
      (section) => section.items.any((item) => item.type == SettingsFlavor.mediaSettings.name && item.enabled),
    );

    // Apply remote overrides
    final isVideoEnabled = featureOverrides.isVideoCallEnabled ?? rawCallConfig.videoEnabled;

    // Call Pull video strategy: Remote Config override wins, else the configurator
    // default (SupportedFeature.callPull), else soft-mute.
    final configuratorCallPullStrategy = CallPullVideoStrategy.tryParse(
      appConfig.supported.whereType<SupportedCallPull>().firstOrNull?.videoStrategy,
    );
    final callPullVideoStrategy =
        featureOverrides.callPullVideoStrategy ?? configuratorCallPullStrategy ?? CallPullVideoStrategy.softMute;

    // Version-gated: the in-call peer_message side channel is only safe to use
    // when the remote core understands the request (see CoreInfo.supportsPeerMessage).
    final isPeerMessageEnabled = systemInfo?.core.supportsPeerMessage ?? false;

    // Capability-gated rather than version-gated: where conferencing is off the
    // backend refuses a merge with a typed reason, so the only thing to decide
    // is whether to offer the control at all.
    final isConferenceEnabled = systemInfo?.adapter?.supportsConference ?? false;

    // Version-gated, like peer_message: a core without the request closes the
    // socket on it instead of refusing (see CoreInfo.supportsConferenceRejoin).
    final isConferenceRejoinEnabled = systemInfo?.core.supportsConferenceRejoin ?? false;

    // Capability-gated: the core says whether its conferences have a video room.
    final isConferenceVideoEnabled = systemInfo?.core.conferenceVideo ?? false;

    // Capability-gated: a core without `decline_update` closes the socket on it
    // instead of refusing, so the request goes only where the core names it.
    final isUpdateDeclineEnabled = systemInfo?.core.declineUpdate ?? false;

    return CallConfig(
      capabilities: CallCapabilitiesConfig(
        isVideoCallEnabled: isVideoEnabled,
        isBlindTransferEnabled: transferConfig.enableBlindTransfer,
        isAttendedTransferEnabled: transferConfig.enableAttendedTransfer,
        callPullVideoStrategy: callPullVideoStrategy,
        isPeerMessageEnabled: isPeerMessageEnabled,
        isConferenceEnabled: isConferenceEnabled,
        isConferenceRejoinEnabled: isConferenceRejoinEnabled,
        isConferenceVideoEnabled: isConferenceVideoEnabled,
        isUpdateDeclineEnabled: isUpdateDeclineEnabled,
      ),
      encoding: EncodingConfig(
        bypassConfig: encodingConfig.bypassConfig,
        configurationAllowed: encodingViewEnabled,
        defaultPresetOverride: DefaultPresetOverride(
          audioBitrate: defaultPresetOverride.audioBitrate,
          videoBitrate: defaultPresetOverride.videoBitrate,
          ptime: defaultPresetOverride.ptime,
          maxptime: defaultPresetOverride.maxptime,
          opusSamplingRate: defaultPresetOverride.opusSamplingRate,
          opusBitrate: defaultPresetOverride.opusBitrate,
          opusStereo: defaultPresetOverride.opusStereo,
          opusDtx: defaultPresetOverride.opusDtx,
          removeStaticAudioRtpMaps: defaultPresetOverride.removeStaticAudioRtpMaps,
          remapTE8payloadTo101: defaultPresetOverride.remapTE8payloadTo101,
          removeREMBFeedback: defaultPresetOverride.removeREMBFeedback,
          removeTWCCFeedback: defaultPresetOverride.removeTWCCFeedback,
          removeExtmaps: _parseExtmapList(defaultPresetOverride.removeExtmaps),
        ),
        conferenceAudioCodecs: _parseConferenceCodecs(encodingConfig.conferenceAudioCodecs),
      ),
      // An unrecognised value reads as `verify` rather than raising: a build
      // must not refuse to start because a configuration names a policy it does
      // not know, and `verify` is the answer that changes nothing.
      ice: IceConfig(
        certificateVerification:
            TurnCertificateVerification.tryParse(iceConfig.certificateVerification) ??
            TurnCertificateVerification.verify,
        certificateVerificationConfigurable: iceConfig.certificateVerificationConfigurable,
      ),
      audio: CallAudioConfig(
        speakerOnMinimize: audioConfig.speakerOnMinimize,
        speakerOnMinimizeConfigurable: audioConfig.speakerOnMinimizeConfigurable,
        voiceNoiseReduction: audioConfig.voiceNoiseReduction,
      ),
      peerConnection: PeerConnectionSettings(
        negotiationSettings: NegotiationSettings(
          includeInactiveVideoInOfferAnswer: peerConnectionConfig.negotiation.includeInactiveVideoInOfferAnswer,
        ),
      ),
      crmButton: CrmButtonMapper.map(rawCallConfig.crmButton, embeddedResources),
    );
  }

  static List<SdpExtmapType>? _parseExtmapList(List<String>? names) {
    if (names == null) return null;
    return names.map((name) => SdpExtmapType.values.where((t) => t.name == name).firstOrNull).nonNulls.toList();
  }

  /// The conference mixer's codecs by encoding name, case aside. A name this
  /// build does not know, or one that carries no voice (DTMF, comfort noise,
  /// redundancy), is skipped, and a list left with none reads as unset: a build
  /// must not start with no codec a room could take a call on.
  static Set<RTPCodec> _parseConferenceCodecs(List<String>? names) {
    const notVoice = {RTPCodec.telephoneEvent, RTPCodec.cn, RTPCodec.red};
    final voice = {
      for (final p in RTPCodecProfile.values)
        if (p.kind == RTPCodecKind.audio && !notVoice.contains(p.codec)) p.codec,
    };
    final codecs = {
      for (final name in names ?? const <String>[]) ...voice.where((c) => c.sdpKey.toLowerCase() == name.toLowerCase()),
    };
    return codecs.isEmpty ? EncodingConfig.defaultConferenceAudioCodecs : codecs;
  }
}

/// Mapper responsible for constructing [CrmButtonConfig] from `callConfig.crmButton` and the
/// embedded resource it names.
abstract final class CrmButtonMapper {
  /// No button - null - where the entry is absent or switched off, or names no resource with an
  /// address: a configuration that is half written must not put a button on every call that
  /// opens nothing. A broken icon falls back to the app's own rather than stopping the app.
  static CrmButtonConfig? map(AppConfigCrmButton? config, List<EmbeddedResource> embeddedResources) {
    if (config == null || !config.enabled) return null;

    final resourceId = config.embeddedResourceId;
    final resource = embeddedResources.firstWhereOrNull((it) => it.id == resourceId);
    if (resource == null || resource.uri.trim().isEmpty) {
      _logger.warning('CRM button names embedded resource "$resourceId", which is not configured; no button');
      return null;
    }

    IconData? icon;
    final iconCode = config.icon;
    if (iconCode != null) {
      try {
        icon = iconCode.toIconData();
      } on FormatException catch (e) {
        _logger.warning('CRM button icon is not a code point; the default icon is used', e);
      }
    }

    return CrmButtonConfig(
      page: EmbeddedMapper.map([resource]).embeddedResources.single,
      uriTemplate: resource.uri,
      icon: icon,
      titleL10n: config.titleL10n,
      minNumberDigits: config.minNumberDigits,
    );
  }
}

abstract final class MessagingMapper {
  /// Maps configuration and core support to [MessagingConfig].
  static MessagingConfig map(AppConfig appConfig, CoreSupport coreSupport, WebtritSystemInfo? systemInfo) {
    final tabEnabled = appConfig.mainConfig.bottomMenu.tabs.any((tab) => tab is MessagingTabScheme && tab.enabled);
    final messaging = systemInfo?.core.messaging ?? MessagingInfo.none;
    final groupMms = messaging.groupMms;
    final sms = messaging.sms;

    return MessagingConfig(
      coreSmsSupport: coreSupport.supportsSms,
      coreChatsSupport: coreSupport.supportsChats,
      tabEnabled: tabEnabled,
      groupChatSupport: appConfig.messaging.chats.groupChatButtonEnabled,
      contactInfoVideoCallSupport: appConfig.messaging.chats.contactInfo.showVideoButtonAction,
      coreGroupMmsSupport: groupMms.canStartGroups,
      coreGroupMmsAvailable: groupMms.available,
      groupMmsMaxRecipients: groupMms.maxRecipients ?? 0,
      senderRules: SmsSenderRules(smsTollFree: sms.tollFreeSenders, groupMmsTollFree: groupMms.tollFreeSenders),
      chatAttachments: messaging.chat.attachments,
      smsAttachments: sms.attachments,
      groupMmsAttachments: groupMms.attachments,
    );
  }
}

/// Mapper responsible for identifying and preparing terms and privacy policy resources.
abstract final class TermsMapper {
  /// Maps embedded resources to [TermsConfig].
  ///
  /// The [TermsConfig] is responsible for assigning the correct terms resource,
  /// either from a provided embedded resource ID or by searching for a resource of type `terms`.
  static TermsConfig map(List<EmbeddedResource> embeddedResources) {
    // Attempt to find the terms resource from the embedded resources list.
    final termsResource = embeddedResources.firstWhereOrNull((resource) => resource.type == EmbeddedResourceType.terms);

    // TODO(Serdun): It would be better to add a separate privacy policy feature in AppConfig,
    // with a direct link to the embedded resource. Implement logic to check if the feature access
    // doesn't have a link, and if not, search the embedded resources by type in the list.
    if (termsResource == null) {
      throw EmbeddedResourceMissingException(
        message: 'Terms resource is missing',
        embeddedResourceType: EmbeddedResourceType.terms,
      );
    }

    return TermsConfig(
      EmbeddedData(
        id: termsResource.id,
        uri: termsResource.uriOrNull!,
        reconnectStrategy: ReconnectStrategy.softReload,
        titleL10n: termsResource.toolbar.titleL10n,
      ),
    );
  }
}

abstract final class EmbeddedMapper {
  /// Maps a list of [EmbeddedResource] to [EmbeddedConfig].
  static EmbeddedConfig map(List<EmbeddedResource> embeddedResources) {
    final embeddedDataList = embeddedResources.map((resource) {
      // If strategy is not provided, default to hard reload.
      final reconnectStrategy = resource.reconnectStrategy != null
          ? ReconnectStrategy.values.byName(resource.reconnectStrategy!)
          : ReconnectStrategy.softReload;

      return EmbeddedData(
        id: resource.id,
        uri: Uri.parse(resource.uri),
        reconnectStrategy: reconnectStrategy,
        resultStrategy: resultStrategy(resource.resultStrategy),
        payload: resource.payload.map((it) => EmbeddedPayloadData.values.byName(it)).toList(),
      );
    }).toList();

    return EmbeddedConfig(List.unmodifiable(embeddedDataList));
  }

  /// Unset - a configuration made before the setting existed, or a value this build does not
  /// know - is [ResultStrategy.historyBack], what such pages have always been given.
  static ResultStrategy resultStrategy(ResultStrategyConfig? config) {
    return switch (config) {
      null || ResultStrategyConfig.historyBack => ResultStrategy.historyBack,
      ResultStrategyConfig.notify => ResultStrategy.notify,
      ResultStrategyConfig.restart => ResultStrategy.restart,
      ResultStrategyConfig.reload => ResultStrategy.reload,
      ResultStrategyConfig.none => ResultStrategy.none,
    };
  }
}

/// Mapper responsible for evaluating system notification support based on config and core capabilities.
abstract final class SystemNotificationsMapper {
  /// Maps [CoreSupport] and [AppConfig] to [SystemNotificationsConfig].
  static SystemNotificationsConfig map(
    CoreSupport coreSupport,
    AppConfig appConfig,
    FeatureOverrides featureOverrides,
  ) {
    final supportedFeature = appConfig.supported.whereType<SupportedSystemNotifications>().firstOrNull;

    // One place says it. A configuration with no entry allows notifications,
    // which is what the boolean this replaced carried as its default.
    final baseAppSupport = supportedFeature?.enabled ?? true;
    // Apply remote config overrides
    final appSupport = featureOverrides.isSystemNotificationsEnabled ?? baseAppSupport;
    // Check if the backend supports system notifications
    final backendSupport = coreSupport.supportsSystemNotifications;

    final isEnabled = appSupport && backendSupport;
    final withPush = isEnabled && coreSupport.supportsSystemPushNotifications;

    return SystemNotificationsConfig(systemNotificationsSupport: isEnabled, systemNotificationsPushSupport: withPush);
  }
}

/// Mapper responsible for evaluating SIP presence support based on config and core capabilities.
abstract final class SipPresenceMapper {
  /// Maps [CoreSupport] and [AppConfig] to [SipPresenceConfig].
  static SipPresenceConfig map(WebtritSystemInfo? systemInfo, AppConfig appConfig, FeatureOverrides featureOverrides) {
    final appSupportsBase = appConfig.supported.whereType<SupportedHybridPresence>().isNotEmpty;
    final appSupports = featureOverrides.hybridPresenceSupport ?? appSupportsBase;

    final backendSupports = systemInfo?.core.hybridPresenceAware ?? false;

    final isSupported = appSupports && backendSupports;
    final withBlfViaSip = isSupported && (systemInfo?.adapter?.supportsSipDialogs ?? false);
    final withpresenceViaSip = isSupported && (systemInfo?.adapter?.supportsSipPresence ?? false);

    return SipPresenceConfig(
      hybridPresenceSupport: isSupported,
      dialogsViaSipBlfSupport: withBlfViaSip,
      presenceViaSipSupport: withpresenceViaSip,
    );
  }
}

/// Mapper responsible for parsing and preparing [ContactsConfig] from application configuration.
abstract final class ContactsMapper {
  static const Set<ContactAction> _defaultAppBarActions = {ContactAction.chat};
  static const Set<ContactAction> _defaultEmailActions = {ContactAction.sendEmail};

  /// The word a theme writes to leave a place without actions.
  ///
  /// An empty list cannot say it: that is how a place nobody configured is
  /// stored.
  static const _noActions = 'none';

  static final Map<String, ContactAction> _actionByName = ContactAction.values.asNameMap();

  /// Maps [AppConfig] to [ContactsConfig].
  ///
  /// It parses the actions defined in the contacts configuration for different UI elements.
  /// If the config is null or contains invalid values, it falls back to defined defaults.
  static ContactsConfig map(AppConfig appConfig) {
    final detailsDto = appConfig.contacts.details;

    // Pre-calculate the default "All except chat" for phone tiles.
    final defaultPhoneActions = ContactAction.values.where((action) => action != ContactAction.chat).toSet();

    return ContactsConfig(
      detailsConfig: ContactDetailsConfig(
        appBarActions: _parseActions(detailsDto.actions.appBar, fallback: _defaultAppBarActions),
        phoneTileActions: _parseActions(detailsDto.actions.phoneTile, fallback: defaultPhoneActions),
        emailTileActions: _parseActions(detailsDto.actions.emailTile, fallback: _defaultEmailActions),
      ),
    );
  }

  /// Parses a list of raw action strings into a set of [ContactAction] enums.
  ///
  /// Words the app does not know are ignored. With no action left the place
  /// takes the [fallback], unless the list says [_noActions].
  static Set<ContactAction> _parseActions(List<String>? rawActions, {required Set<ContactAction> fallback}) {
    if (rawActions == null) return fallback;

    final parsed = rawActions.map((e) => _actionByName[e]).whereType<ContactAction>().toSet();

    if (parsed.isEmpty && !rawActions.contains(_noActions)) return fallback;

    return parsed;
  }
}

/// Mapper responsible for constructing [SupportedConfig] from the raw list of [SupportedFeature].
///
/// This mapper parses the polymorphic list of features and maps them into a structured
/// configuration object. It handles the resolution logic for each feature:
///
/// 1. **Theme Resolution**: Searches for [SupportedThemeMode]. If missing,
///    it defaults to [ThemeModeConfig.system] (Standard Behavior).
///
/// 2. **Video Call Resolution**: Searches for [SupportedVideoCall]. If missing,
///    it defaults to `false` (disabled), adhering to a "whitelist" approach where
///    features must be explicitly enabled.
abstract final class SupportedMapper {
  /// Maps a list of [SupportedFeature]s to a [SupportedConfig].
  static SupportedConfig map(List<SupportedFeature> supportedFeatures) {
    final themeFeature = supportedFeatures.firstWhere(
      (e) => e is SupportedThemeMode,
      orElse: () => const SupportedFeature.themeMode(),
    ) as SupportedThemeMode;

    final videoCallFeature = supportedFeatures.firstWhere(
      (e) => e is SupportedVideoCall,
      orElse: () => const SupportedFeature.videoCall(enabled: false),
    ) as SupportedVideoCall;

    final configThemeMode = switch (themeFeature.mode) {
      ThemeModeConfig.system => ThemeMode.system,
      ThemeModeConfig.light => ThemeMode.light,
      ThemeModeConfig.dark => ThemeMode.dark,
    };

    return SupportedConfig(themeMode: configThemeMode, isVideoCallEnabled: videoCallFeature.enabled);
  }
}

/// The languages the app offers.
///
abstract final class LoggingMapper {
  static const _defaultInterval = Duration(seconds: 15);
  static const _defaultLogLevel = Level.INFO;

  static LoggingConfig map(AppConfig appConfig, FeatureOverrides overrides) {
    final loggingFeature =
        appConfig.supported.firstWhereOrNull((e) => e is SupportedLoggingConfig) as SupportedLoggingConfig?;

    final logLevel =
        overrides.logLevel ??
        (loggingFeature != null
            ? Level.LEVELS.where((l) => l.name == loggingFeature.logLevel).firstOrNull ?? _defaultLogLevel
            : _defaultLogLevel);

    final monitorCheckInterval =
        overrides.monitorCheckInterval ??
        (loggingFeature != null ? Duration(seconds: loggingFeature.checkIntervalSec) : _defaultInterval);

    return LoggingConfig(logLevel: logLevel, monitorCheckInterval: monitorCheckInterval);
  }

  static LoggingConfig mapFromOverridesOnly(FeatureOverrides overrides) {
    return LoggingConfig(
      logLevel: overrides.logLevel ?? _defaultLogLevel,
      monitorCheckInterval: overrides.monitorCheckInterval ?? _defaultInterval,
    );
  }
}

class FeatureChecker {
  const FeatureChecker(this._access);

  final FeatureAccess _access;

  /// Returns `true` if the given [feature] is enabled, otherwise `false`.
  bool isEnabled(FeatureFlag feature) {
    final isEnabled = _resolve(feature);
    _logger.fine('Feature flag resolution: $feature = $isEnabled');
    return isEnabled;
  }

  bool _resolve(FeatureFlag feature) {
    return switch (feature) {
      FeatureFlag.voicemail => _access.voicemailAvailable,
    };
  }
}
