import 'package:mocktail/mocktail.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:theme_schema/models/models.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../mocks/feature_access_mocks.dart';

WebtritSystemInfo createMockSystemInfo() => systemInfoWithSupported(const []);

/// A system info whose adapter advertises exactly [supported].
///
/// A mock replaces the class whole, so every capability getter has to be
/// stubbed here too - an unstubbed one throws `Null is not a subtype of bool`
/// in whichever mapper happens to read it. Stub them from the list, so this
/// behaves like the real [AdapterInfo] and a capability added later needs one
/// line here instead of a fix in every test that builds a feature access.
WebtritSystemInfo systemInfoWithSupported(List<String> supported, {Version? coreVersion}) {
  final systemInfo = MockWebtritSystemInfo();
  final adapterInfo = MockAdapterInfo();
  final coreInfo = CoreInfo(version: coreVersion ?? Version(0, 1, 0));

  when(() => adapterInfo.supported).thenReturn(supported);
  when(() => adapterInfo.supportsSipPresence).thenReturn(supported.contains(kSipPresenceFeatureFlag));
  when(() => adapterInfo.supportsSipDialogs).thenReturn(supported.contains(kSipDialogsFeatureFlag));
  when(() => adapterInfo.supportsConference).thenReturn(supported.contains(kConferenceFeatureFlag));
  when(() => systemInfo.adapter).thenReturn(adapterInfo);
  when(() => systemInfo.core).thenReturn(coreInfo);

  return systemInfo;
}

EmbeddedResource createMockTermsResource() {
  final resource = MockEmbeddedResource();
  final toolbar = MockToolbarConfig();

  when(() => toolbar.titleL10n).thenReturn('Terms');

  when(() => resource.id).thenReturn('terms_id');
  when(() => resource.type).thenReturn(EmbeddedResourceType.terms);
  when(() => resource.uriOrNull).thenReturn(Uri.parse('https://example.com/terms'));
  when(() => resource.uri).thenReturn('https://example.com/terms');
  when(() => resource.reconnectStrategy).thenReturn(null);
  when(() => resource.toolbar).thenReturn(toolbar);
  when(() => resource.payload).thenReturn([]);
  when(() => resource.enableConsoleLogCapture).thenReturn(false);

  return resource;
}

AppConfig createMockAppConfig() {
  final appConfig = MockAppConfig();
  final login = MockAppConfigLogin();
  final loginModeSelect = MockAppConfigLoginModeSelect();
  final main = MockAppConfigMain();
  final bottomMenu = MockAppConfigBottomMenu();
  final settings = MockAppConfigSettings();
  final call = MockAppConfigCall();
  final transfer = MockAppConfigTransfer();
  final encoding = MockAppConfigEncoding();
  final preset = MockEncodingDefaultPresetOverride();
  final peerConnection = MockAppConfigPeerConnection();
  final ice = MockAppConfigIce();
  final audio = MockAppConfigCallAudio();
  final negotiation = MockAppConfigNegotiation();
  final contacts = MockAppConfigContacts();
  final contactDetails = MockAppConfigContactDetails();
  final contactActions = MockAppConfigContactDetailsActions();
  final messaging = MockAppConfigMessaging();
  final chats = MockAppConfigChats();
  final contactInfo = MockChatContactInfo();

  when(() => login.modeSelect).thenReturn(loginModeSelect);
  // The resolvers, not the raw fields: a mock replaces the class whole, so
  // stubbing what the resolver reads leaves the resolver itself returning null.
  when(() => loginModeSelect.modeSelectActions).thenReturn([]);
  when(() => login.signinOrderOrDefault).thenReturn(const ['passwordSignin', 'otpSignin', 'signup']);
  when(() => login.common).thenReturn(const AppConfigLoginCommon());
  when(() => login.qr).thenReturn(const AppConfigLoginQr());

  when(() => main.bottomMenu).thenReturn(bottomMenu);
  when(() => bottomMenu.tabs).thenReturn([BottomMenuTabScheme.keypad(titleL10n: 'Keypad', icon: '0xe1ce')]);
  when(() => bottomMenu.cacheSelectedTab).thenReturn(true);
  when(() => settings.settingsSections).thenReturn([]);

  when(() => call.videoEnabled).thenReturn(true);
  when(() => call.transfer).thenReturn(transfer);
  when(() => transfer.enableBlindTransfer).thenReturn(true);
  when(() => transfer.enableAttendedTransfer).thenReturn(true);
  when(() => call.encoding).thenReturn(encoding);
  when(() => encoding.defaultPresetOverride).thenReturn(preset);
  when(() => encoding.bypassConfig).thenReturn(false);
  when(() => call.peerConnection).thenReturn(peerConnection);
  when(() => peerConnection.negotiation).thenReturn(negotiation);
  when(() => negotiation.includeInactiveVideoInOfferAnswer).thenReturn(false);
  when(() => call.ice).thenReturn(ice);
  when(() => ice.certificateVerification).thenReturn('verify');
  when(() => ice.certificateVerificationConfigurable).thenReturn(false);
  when(() => call.audio).thenReturn(audio);
  when(() => audio.speakerOnMinimize).thenReturn(true);
  when(() => audio.speakerOnMinimizeConfigurable).thenReturn(false);
  when(() => audio.voiceNoiseReduction).thenReturn(false);
  when(() => call.rejectCodes).thenReturn(const AppConfigCallRejectCodes());

  when(() => contacts.details).thenReturn(contactDetails);
  when(() => contactDetails.actions).thenReturn(contactActions);
  when(() => contactActions.appBar).thenReturn(null);
  when(() => contactActions.phoneTile).thenReturn(null);
  when(() => contactActions.emailTile).thenReturn(null);

  when(() => messaging.chats).thenReturn(chats);
  when(() => chats.groupChatButtonEnabled).thenReturn(false);
  when(() => chats.contactInfo).thenReturn(contactInfo);
  when(() => contactInfo.showVideoButtonAction).thenReturn(false);

  when(() => appConfig.loginConfig).thenReturn(login);
  when(() => appConfig.mainConfig).thenReturn(main);
  when(() => appConfig.settingsConfig).thenReturn(settings);
  when(() => appConfig.callConfig).thenReturn(call);
  when(() => appConfig.contacts).thenReturn(contacts);
  when(() => appConfig.messaging).thenReturn(messaging);
  when(() => appConfig.supported).thenReturn([]);

  return appConfig;
}

/// Builds a real [FeatureAccess] from the shared mock app config and the
/// given system info, the same way the production stream factory does.
FeatureAccess featureAccessFor(WebtritSystemInfo systemInfo) {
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
