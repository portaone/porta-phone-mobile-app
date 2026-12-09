// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_config.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AppConfig _$AppConfigFromJson(Map<String, dynamic> json) => AppConfig(
  loginConfig: json['loginConfig'] == null
      ? const AppConfigLogin()
      : AppConfigLogin.fromJson(json['loginConfig'] as Map<String, dynamic>),
  mainConfig: json['mainConfig'] == null
      ? const AppConfigMain()
      : AppConfigMain.fromJson(json['mainConfig'] as Map<String, dynamic>),
  settingsConfig: json['settingsConfig'] == null
      ? const AppConfigSettings()
      : AppConfigSettings.fromJson(
          json['settingsConfig'] as Map<String, dynamic>,
        ),
  callConfig: json['callConfig'] == null
      ? const AppConfigCall()
      : AppConfigCall.fromJson(json['callConfig'] as Map<String, dynamic>),
  contacts: json['contacts'] == null
      ? const AppConfigContacts()
      : AppConfigContacts.fromJson(json['contacts'] as Map<String, dynamic>),
  messaging: json['messaging'] == null
      ? const AppConfigMessaging()
      : AppConfigMessaging.fromJson(json['messaging'] as Map<String, dynamic>),
  supported:
      (json['supported'] as List<dynamic>?)
          ?.map((e) => SupportedFeature.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$AppConfigToJson(AppConfig instance) => <String, dynamic>{
  'loginConfig': instance.loginConfig.toJson(),
  'mainConfig': instance.mainConfig.toJson(),
  'settingsConfig': instance.settingsConfig.toJson(),
  'callConfig': instance.callConfig.toJson(),
  'contacts': instance.contacts.toJson(),
  'messaging': instance.messaging.toJson(),
  'supported': instance.supported.map((e) => e.toJson()).toList(),
};

const _$AppConfigJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'loginConfig': {r'$ref': r'#/$defs/AppConfigLogin'},
    'mainConfig': {r'$ref': r'#/$defs/AppConfigMain'},
    'settingsConfig': {r'$ref': r'#/$defs/AppConfigSettings'},
    'callConfig': {r'$ref': r'#/$defs/AppConfigCall'},
    'contacts': {r'$ref': r'#/$defs/AppConfigContacts'},
    'messaging': {r'$ref': r'#/$defs/AppConfigMessaging'},
    'supported': {
      'type': 'array',
      'items': {r'$ref': r'#/$defs/SupportedFeature'},
      'default': [],
    },
  },
  r'$defs': {
    'AppConfigLoginCommon': {
      'type': 'object',
      'properties': {
        'fullScreenLaunchEmbeddedResourceId': {'type': 'string'},
      },
    },
    'AppConfigModeSelectAction': {
      'type': 'object',
      'properties': {
        'enabled': {'type': 'boolean'},
        'type': {'type': 'string'},
        'titleL10n': {'type': 'string'},
        'embeddedId': {'type': 'string'},
      },
      'required': ['enabled', 'type', 'titleL10n'],
    },
    'AppConfigLoginModeSelect': {
      'type': 'object',
      'properties': {
        'greetingL10n': {'type': 'string'},
        'actions': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/AppConfigModeSelectAction'},
          'default': [],
        },
      },
    },
    'AppConfigLoginQrFormat': {
      'type': 'object',
      'properties': {
        'type': {
          'type': 'string',
          'description': 'Decoder name (`uri`, `json`).',
        },
        'schemes': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              '`uri` only: accepted scheme names, matched case-insensitively.',
        },
      },
      'required': ['type'],
    },
    'AppConfigLoginQr': {
      'type': 'object',
      'properties': {
        'enabled': {
          'type': 'boolean',
          'description': 'Whether the QR-code sign-in tab is available at all.',
          'default': false,
        },
        'formats': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/AppConfigLoginQrFormat'},
          'description':
              'Accepted payload formats with their per-format options, probed in this\norder.',
          'default': [],
        },
        'expectedHost': {
          'type': 'string',
          'description':
              'Expected host (cloud id) of the code, shared by all formats. When set,\ncodes issued for a different host are rejected; null accepts any host.',
        },
      },
    },
    'AppConfigLogin': {
      'type': 'object',
      'properties': {
        'common': {r'$ref': r'#/$defs/AppConfigLoginCommon'},
        'modeSelect': {r'$ref': r'#/$defs/AppConfigLoginModeSelect'},
        'signinOrder': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'Order of the sign-in tabs on the login switch screen, by login type name\n(passwordSignin, otpSignin, signup, qrSignin). Only the types advertised by\nthe backend are shown; this controls their order and which one is selected\nby default. Unknown or omitted names are placed last.',
          'default': [],
        },
        'qr': {r'$ref': r'#/$defs/AppConfigLoginQr'},
      },
    },
    'BottomMenuTabScheme': {'type': 'object', 'properties': {}},
    'AppConfigBottomMenu': {
      'type': 'object',
      'properties': {
        'cacheSelectedTab': {'type': 'boolean', 'default': true},
        'tabs': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/BottomMenuTabScheme'},
          'default': [],
        },
      },
    },
    'AppConfigMain': {
      'type': 'object',
      'properties': {
        'bottomMenu': {r'$ref': r'#/$defs/AppConfigBottomMenu'},
      },
    },
    'AppConfigSettingsItem': {
      'type': 'object',
      'properties': {
        'enabled': {'type': 'boolean', 'default': true},
        'titleL10n': {'type': 'string'},
        'type': {'type': 'string'},
        'icon': {'type': 'string'},
        'iconColor': {'type': 'string'},
        'embeddedResourceId': {'type': 'string'},
      },
      'required': ['titleL10n', 'type', 'icon'],
    },
    'AppConfigSettingsSection': {
      'type': 'object',
      'properties': {
        'titleL10n': {'type': 'string'},
        'enabled': {'type': 'boolean', 'default': true},
        'items': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/AppConfigSettingsItem'},
          'default': [],
        },
      },
      'required': ['titleL10n'],
    },
    'AppConfigSettings': {
      'type': 'object',
      'properties': {
        'sections': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/AppConfigSettingsSection'},
          'default': [],
        },
      },
    },
    'AppConfigTransfer': {
      'type': 'object',
      'properties': {
        'enableBlindTransfer': {'type': 'boolean', 'default': true},
        'enableAttendedTransfer': {'type': 'boolean', 'default': true},
      },
    },
    'EncodingDefaultPresetOverride': {
      'type': 'object',
      'properties': {
        'audioBitrate': {'type': 'integer'},
        'videoBitrate': {'type': 'integer'},
        'ptime': {'type': 'integer'},
        'maxptime': {'type': 'integer'},
        'opusSamplingRate': {'type': 'integer'},
        'opusBitrate': {'type': 'integer'},
        'opusStereo': {'type': 'boolean'},
        'opusDtx': {'type': 'boolean'},
        'removeStaticAudioRtpMaps': {'type': 'boolean'},
        'remapTE8payloadTo101': {'type': 'boolean'},
        'removeREMBFeedback': {'type': 'boolean'},
        'removeTWCCFeedback': {'type': 'boolean'},
        'removeExtmaps': {
          'type': 'array',
          'items': {'type': 'string'},
        },
      },
    },
    'AppConfigEncoding': {
      'type': 'object',
      'properties': {
        'bypassConfig': {'type': 'boolean', 'default': false},
        'defaultPresetOverride': {
          r'$ref': r'#/$defs/EncodingDefaultPresetOverride',
        },
        'conferenceAudioCodecs': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              "The audio codecs the server's conference mixer speaks, by encoding name\n(`opus`, `PCMA`, `PCMU`; case does not matter). A call in a conference\noffers only these, and a call on another codec is moved onto them before\nit is merged.\n\nUnset, or naming no codec this build knows, means opus, PCMA and PCMU -\nwhat the mixer speaks today. Set it only for a mixer that speaks\nsomething else: a codec named here that the mixer cannot speak leaves the\ncall out of the room.",
        },
      },
    },
    'AppConfigNegotiationSettingsOverride': {
      'type': 'object',
      'properties': {
        'includeInactiveVideoInOfferAnswer': {
          'type': 'boolean',
          'default': false,
        },
      },
    },
    'AppConfigPeerConnection': {
      'type': 'object',
      'properties': {
        'negotiation': {
          r'$ref': r'#/$defs/AppConfigNegotiationSettingsOverride',
        },
      },
    },
    'AppConfigIce': {
      'type': 'object',
      'properties': {
        'certificateVerification': {
          'type': 'string',
          'description':
              "How a `turns:` certificate is verified: `verify` or `disabled`.\n\n`verify` - the default and the only value that changes nothing - leaves\nthe media library's own check in place, which accepts a certificate the\nsystem trusts. `disabled` stops verifying that connection ENTIRELY,\nhostname included; it exists for a deployment whose TURN certificate the\nsystem does not trust - self-signed, or from a private CA - and whose\ncalls cannot wait for that to be fixed properly.\n\nA value this build does not recognise reads as `verify`.",
          'default': 'verify',
        },
        'certificateVerificationConfigurable': {
          'type': 'boolean',
          'description':
              'Whether media settings offers the control, so a person can change\n[certificateVerification] on their own device.\n\nOff by default: a switch that turns off certificate verification does not\nbelong in every build, only in one whose operator asked for it.',
          'default': false,
        },
      },
    },
    'AppConfigCallAudio': {
      'type': 'object',
      'properties': {
        'speakerOnMinimize': {
          'type': 'boolean',
          'description':
              'Whether an audio call moves to the loudspeaker when its screen is left\nand back to the earpiece when the screen is opened again.\n\nOnly a call on the earpiece is moved: a headset or a speaker the person\nchose stays as it is, and a video call is not touched.',
          'default': true,
        },
        'speakerOnMinimizeConfigurable': {
          'type': 'boolean',
          'description':
              'Whether media settings offers the control, so a person can change\n[speakerOnMinimize] on their own device.',
          'default': false,
        },
        'voiceNoiseReduction': {
          'type': 'boolean',
          'description':
              'Whether RNNoise runs on the voice a person sends, for a person who has not\nchosen on their own device.\n\nMedia settings always offers the switch, and a choice made there wins. A\nphone the noise reduction cannot run on ignores this.',
          'default': false,
        },
      },
    },
    'AppConfigCrmButton': {
      'type': 'object',
      'properties': {
        'enabled': {
          'type': 'boolean',
          'description': 'Whether the button is offered at all.',
          'default': true,
        },
        'embeddedResourceId': {
          'type': 'string',
          'description':
              'Names the [EmbeddedResource] the button opens. Unset, or naming no\nresource, means no button.',
        },
        'icon': {
          'type': 'string',
          'description':
              "The icon, a Material Icons code point in hex (`0xe18b`). Unset means the\napp's own CRM icon.",
        },
        'titleL10n': {
          'type': 'string',
          'description':
              "The name of the button and the title of the page it opens: a localization\nkey, or the text itself. Unset means the app's own wording.",
        },
        'minNumberDigits': {
          'type': 'integer',
          'description':
              'How many digits the remote number must have for the button to show. Only\ndigits count, so `+`, spaces and dashes do not; the default of 5 leaves\nout calls between extensions.',
          'default': 5,
        },
      },
    },
    'AppConfigCall': {
      'type': 'object',
      'properties': {
        'videoEnabled': {'type': 'boolean', 'default': true},
        'transfer': {r'$ref': r'#/$defs/AppConfigTransfer'},
        'encoding': {r'$ref': r'#/$defs/AppConfigEncoding'},
        'peerConnection': {r'$ref': r'#/$defs/AppConfigPeerConnection'},
        'ice': {r'$ref': r'#/$defs/AppConfigIce'},
        'audio': {r'$ref': r'#/$defs/AppConfigCallAudio'},
        'crmButton': {
          r'$ref': r'#/$defs/AppConfigCrmButton',
          'description':
              "A button on the call screen that opens the caller's record in a CRM.\n\nUnset means no button: a brand that does not configure it sees the call\nscreen as it was.",
        },
      },
    },
    'AppConfigContactDetailsActions': {
      'type': 'object',
      'properties': {
        'appBar': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'phoneTile': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'emailTile': {
          'type': 'array',
          'items': {'type': 'string'},
        },
      },
    },
    'AppConfigContactDetails': {
      'type': 'object',
      'properties': {
        'actions': {r'$ref': r'#/$defs/AppConfigContactDetailsActions'},
      },
    },
    'AppConfigContacts': {
      'type': 'object',
      'properties': {
        'details': {r'$ref': r'#/$defs/AppConfigContactDetails'},
      },
    },
    'ChatContactInfo': {
      'type': 'object',
      'properties': {
        'showVideoButtonAction': {'type': 'boolean', 'default': true},
      },
    },
    'AppConfigChats': {
      'type': 'object',
      'properties': {
        'groupChatButtonEnabled': {'type': 'boolean', 'default': true},
        'contactInfo': {r'$ref': r'#/$defs/ChatContactInfo'},
      },
    },
    'AppConfigMessaging': {
      'type': 'object',
      'properties': {
        'chats': {r'$ref': r'#/$defs/AppConfigChats'},
      },
    },
    'SupportedFeature': {'type': 'object', 'properties': {}},
  },
};

AppConfigLogin _$AppConfigLoginFromJson(Map<String, dynamic> json) =>
    AppConfigLogin(
      common: json['common'] == null
          ? const AppConfigLoginCommon()
          : AppConfigLoginCommon.fromJson(
              json['common'] as Map<String, dynamic>,
            ),
      modeSelect: json['modeSelect'] == null
          ? const AppConfigLoginModeSelect()
          : AppConfigLoginModeSelect.fromJson(
              json['modeSelect'] as Map<String, dynamic>,
            ),
      signinOrder:
          (json['signinOrder'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      qr: json['qr'] == null
          ? const AppConfigLoginQr()
          : AppConfigLoginQr.fromJson(json['qr'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$AppConfigLoginToJson(AppConfigLogin instance) =>
    <String, dynamic>{
      'common': instance.common.toJson(),
      'modeSelect': instance.modeSelect.toJson(),
      'signinOrder': instance.signinOrder,
      'qr': instance.qr.toJson(),
    };

AppConfigLoginQr _$AppConfigLoginQrFromJson(Map<String, dynamic> json) =>
    AppConfigLoginQr(
      enabled: json['enabled'] as bool? ?? false,
      formats:
          (json['formats'] as List<dynamic>?)
              ?.map(
                (e) =>
                    AppConfigLoginQrFormat.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      expectedHost: json['expectedHost'] as String?,
    );

Map<String, dynamic> _$AppConfigLoginQrToJson(AppConfigLoginQr instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'formats': instance.formats.map((e) => e.toJson()).toList(),
      'expectedHost': instance.expectedHost,
    };

AppConfigLoginQrFormat _$AppConfigLoginQrFormatFromJson(
  Map<String, dynamic> json,
) => AppConfigLoginQrFormat(
  type: json['type'] as String,
  schemes: (json['schemes'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
);

Map<String, dynamic> _$AppConfigLoginQrFormatToJson(
  AppConfigLoginQrFormat instance,
) => <String, dynamic>{'type': instance.type, 'schemes': instance.schemes};

AppConfigLoginCommon _$AppConfigLoginCommonFromJson(
  Map<String, dynamic> json,
) => AppConfigLoginCommon(
  fullScreenLaunchEmbeddedResourceId:
      json['fullScreenLaunchEmbeddedResourceId'] as String?,
);

Map<String, dynamic> _$AppConfigLoginCommonToJson(
  AppConfigLoginCommon instance,
) => <String, dynamic>{
  'fullScreenLaunchEmbeddedResourceId':
      instance.fullScreenLaunchEmbeddedResourceId,
};

AppConfigLoginModeSelect _$AppConfigLoginModeSelectFromJson(
  Map<String, dynamic> json,
) => AppConfigLoginModeSelect(
  greetingL10n: json['greetingL10n'] as String?,
  actions:
      (json['actions'] as List<dynamic>?)
          ?.map(
            (e) =>
                AppConfigModeSelectAction.fromJson(e as Map<String, dynamic>),
          )
          .toList() ??
      const [],
);

Map<String, dynamic> _$AppConfigLoginModeSelectToJson(
  AppConfigLoginModeSelect instance,
) => <String, dynamic>{
  'greetingL10n': instance.greetingL10n,
  'actions': instance.actions.map((e) => e.toJson()).toList(),
};

AppConfigModeSelectAction _$AppConfigModeSelectActionFromJson(
  Map<String, dynamic> json,
) => AppConfigModeSelectAction(
  enabled: json['enabled'] as bool,
  type: json['type'] as String,
  titleL10n: json['titleL10n'] as String,
  embeddedId: json['embeddedId'] as String?,
);

Map<String, dynamic> _$AppConfigModeSelectActionToJson(
  AppConfigModeSelectAction instance,
) => <String, dynamic>{
  'enabled': instance.enabled,
  'type': instance.type,
  'titleL10n': instance.titleL10n,
  'embeddedId': instance.embeddedId,
};

AppConfigMain _$AppConfigMainFromJson(Map<String, dynamic> json) =>
    AppConfigMain(
      bottomMenu: json['bottomMenu'] == null
          ? const AppConfigBottomMenu(
              cacheSelectedTab: true,
              tabs: [
                FavoritesTabScheme(
                  enabled: true,
                  initial: false,
                  titleL10n: 'main_BottomNavigationBarItemLabel_favorites',
                  icon: '0xe5fd',
                ),
                RecentsTabScheme(
                  enabled: false,
                  initial: false,
                  titleL10n: 'main_BottomNavigationBarItemLabel_recents',
                  icon: '0xe03a',
                  supportsCallHistory: true,
                ),
                ContactsTabScheme(
                  enabled: true,
                  initial: false,
                  titleL10n: 'main_BottomNavigationBarItemLabel_contacts',
                  icon: '0xee35',
                  contactSourceTypes: ['local', 'external'],
                ),
                KeypadTabScheme(
                  enabled: true,
                  initial: true,
                  titleL10n: 'main_BottomNavigationBarItemLabel_keypad',
                  icon: '0xe1ce',
                ),
                MessagingTabScheme(
                  enabled: false,
                  initial: false,
                  titleL10n: 'main_BottomNavigationBarItemLabel_chats',
                  icon: '0xe155',
                ),
              ],
            )
          : AppConfigBottomMenu.fromJson(
              json['bottomMenu'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$AppConfigMainToJson(AppConfigMain instance) =>
    <String, dynamic>{'bottomMenu': instance.bottomMenu.toJson()};

AppConfigBottomMenu _$AppConfigBottomMenuFromJson(Map<String, dynamic> json) =>
    AppConfigBottomMenu(
      cacheSelectedTab: json['cacheSelectedTab'] as bool? ?? true,
      tabs:
          (json['tabs'] as List<dynamic>?)
              ?.map(
                (e) => BottomMenuTabScheme.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );

Map<String, dynamic> _$AppConfigBottomMenuToJson(
  AppConfigBottomMenu instance,
) => <String, dynamic>{
  'cacheSelectedTab': instance.cacheSelectedTab,
  'tabs': instance.tabs.map((e) => e.toJson()).toList(),
};

AppConfigCall _$AppConfigCallFromJson(
  Map<String, dynamic> json,
) => AppConfigCall(
  videoEnabled: json['videoEnabled'] as bool? ?? true,
  transfer: json['transfer'] == null
      ? const AppConfigTransfer(
          enableBlindTransfer: true,
          enableAttendedTransfer: true,
        )
      : AppConfigTransfer.fromJson(json['transfer'] as Map<String, dynamic>),
  encoding: json['encoding'] == null
      ? const AppConfigEncoding()
      : AppConfigEncoding.fromJson(json['encoding'] as Map<String, dynamic>),
  peerConnection: json['peerConnection'] == null
      ? const AppConfigPeerConnection()
      : AppConfigPeerConnection.fromJson(
          json['peerConnection'] as Map<String, dynamic>,
        ),
  ice: json['ice'] == null
      ? const AppConfigIce()
      : AppConfigIce.fromJson(json['ice'] as Map<String, dynamic>),
  audio: json['audio'] == null
      ? const AppConfigCallAudio()
      : AppConfigCallAudio.fromJson(json['audio'] as Map<String, dynamic>),
  crmButton: json['crmButton'] == null
      ? null
      : AppConfigCrmButton.fromJson(json['crmButton'] as Map<String, dynamic>),
);

Map<String, dynamic> _$AppConfigCallToJson(AppConfigCall instance) =>
    <String, dynamic>{
      'videoEnabled': instance.videoEnabled,
      'transfer': instance.transfer.toJson(),
      'encoding': instance.encoding.toJson(),
      'peerConnection': instance.peerConnection.toJson(),
      'ice': instance.ice.toJson(),
      'audio': instance.audio.toJson(),
      'crmButton': instance.crmButton?.toJson(),
    };

AppConfigCrmButton _$AppConfigCrmButtonFromJson(Map<String, dynamic> json) =>
    AppConfigCrmButton(
      enabled: json['enabled'] as bool? ?? true,
      embeddedResourceId: json['embeddedResourceId'] as String?,
      icon: json['icon'] as String?,
      titleL10n: json['titleL10n'] as String?,
      minNumberDigits: (json['minNumberDigits'] as num?)?.toInt() ?? 5,
    );

Map<String, dynamic> _$AppConfigCrmButtonToJson(AppConfigCrmButton instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'embeddedResourceId': instance.embeddedResourceId,
      'icon': instance.icon,
      'titleL10n': instance.titleL10n,
      'minNumberDigits': instance.minNumberDigits,
    };

AppConfigTransfer _$AppConfigTransferFromJson(Map<String, dynamic> json) =>
    AppConfigTransfer(
      enableBlindTransfer: json['enableBlindTransfer'] as bool? ?? true,
      enableAttendedTransfer: json['enableAttendedTransfer'] as bool? ?? true,
    );

Map<String, dynamic> _$AppConfigTransferToJson(AppConfigTransfer instance) =>
    <String, dynamic>{
      'enableBlindTransfer': instance.enableBlindTransfer,
      'enableAttendedTransfer': instance.enableAttendedTransfer,
    };

AppConfigEncoding _$AppConfigEncodingFromJson(Map<String, dynamic> json) =>
    AppConfigEncoding(
      bypassConfig: json['bypassConfig'] as bool? ?? false,
      defaultPresetOverride: json['defaultPresetOverride'] == null
          ? const EncodingDefaultPresetOverride()
          : EncodingDefaultPresetOverride.fromJson(
              json['defaultPresetOverride'] as Map<String, dynamic>,
            ),
      conferenceAudioCodecs: (json['conferenceAudioCodecs'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$AppConfigEncodingToJson(AppConfigEncoding instance) =>
    <String, dynamic>{
      'bypassConfig': instance.bypassConfig,
      'defaultPresetOverride': instance.defaultPresetOverride.toJson(),
      'conferenceAudioCodecs': instance.conferenceAudioCodecs,
    };

AppConfigIce _$AppConfigIceFromJson(Map<String, dynamic> json) => AppConfigIce(
  certificateVerification:
      json['certificateVerification'] as String? ?? 'verify',
  certificateVerificationConfigurable:
      json['certificateVerificationConfigurable'] as bool? ?? false,
);

Map<String, dynamic> _$AppConfigIceToJson(AppConfigIce instance) =>
    <String, dynamic>{
      'certificateVerification': instance.certificateVerification,
      'certificateVerificationConfigurable':
          instance.certificateVerificationConfigurable,
    };

AppConfigCallAudio _$AppConfigCallAudioFromJson(Map<String, dynamic> json) =>
    AppConfigCallAudio(
      speakerOnMinimize: json['speakerOnMinimize'] as bool? ?? true,
      speakerOnMinimizeConfigurable:
          json['speakerOnMinimizeConfigurable'] as bool? ?? false,
      voiceNoiseReduction: json['voiceNoiseReduction'] as bool? ?? false,
    );

Map<String, dynamic> _$AppConfigCallAudioToJson(AppConfigCallAudio instance) =>
    <String, dynamic>{
      'speakerOnMinimize': instance.speakerOnMinimize,
      'speakerOnMinimizeConfigurable': instance.speakerOnMinimizeConfigurable,
      'voiceNoiseReduction': instance.voiceNoiseReduction,
    };

AppConfigPeerConnection _$AppConfigPeerConnectionFromJson(
  Map<String, dynamic> json,
) => AppConfigPeerConnection(
  negotiation: json['negotiation'] == null
      ? const AppConfigNegotiationSettingsOverride()
      : AppConfigNegotiationSettingsOverride.fromJson(
          json['negotiation'] as Map<String, dynamic>,
        ),
);

Map<String, dynamic> _$AppConfigPeerConnectionToJson(
  AppConfigPeerConnection instance,
) => <String, dynamic>{'negotiation': instance.negotiation.toJson()};

AppConfigNegotiationSettingsOverride
_$AppConfigNegotiationSettingsOverrideFromJson(Map<String, dynamic> json) =>
    AppConfigNegotiationSettingsOverride(
      includeInactiveVideoInOfferAnswer:
          json['includeInactiveVideoInOfferAnswer'] as bool? ?? false,
    );

Map<String, dynamic> _$AppConfigNegotiationSettingsOverrideToJson(
  AppConfigNegotiationSettingsOverride instance,
) => <String, dynamic>{
  'includeInactiveVideoInOfferAnswer':
      instance.includeInactiveVideoInOfferAnswer,
};

EncodingDefaultPresetOverride _$EncodingDefaultPresetOverrideFromJson(
  Map<String, dynamic> json,
) => EncodingDefaultPresetOverride(
  audioBitrate: (json['audioBitrate'] as num?)?.toInt(),
  videoBitrate: (json['videoBitrate'] as num?)?.toInt(),
  ptime: (json['ptime'] as num?)?.toInt(),
  maxptime: (json['maxptime'] as num?)?.toInt(),
  opusSamplingRate: (json['opusSamplingRate'] as num?)?.toInt(),
  opusBitrate: (json['opusBitrate'] as num?)?.toInt(),
  opusStereo: json['opusStereo'] as bool?,
  opusDtx: json['opusDtx'] as bool?,
  removeStaticAudioRtpMaps: json['removeStaticAudioRtpMaps'] as bool?,
  remapTE8payloadTo101: json['remapTE8payloadTo101'] as bool?,
  removeREMBFeedback: json['removeREMBFeedback'] as bool?,
  removeTWCCFeedback: json['removeTWCCFeedback'] as bool?,
  removeExtmaps: (json['removeExtmaps'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
);

Map<String, dynamic> _$EncodingDefaultPresetOverrideToJson(
  EncodingDefaultPresetOverride instance,
) => <String, dynamic>{
  'audioBitrate': instance.audioBitrate,
  'videoBitrate': instance.videoBitrate,
  'ptime': instance.ptime,
  'maxptime': instance.maxptime,
  'opusSamplingRate': instance.opusSamplingRate,
  'opusBitrate': instance.opusBitrate,
  'opusStereo': instance.opusStereo,
  'opusDtx': instance.opusDtx,
  'removeStaticAudioRtpMaps': instance.removeStaticAudioRtpMaps,
  'remapTE8payloadTo101': instance.remapTE8payloadTo101,
  'removeREMBFeedback': instance.removeREMBFeedback,
  'removeTWCCFeedback': instance.removeTWCCFeedback,
  'removeExtmaps': instance.removeExtmaps,
};

FavoritesTabScheme _$FavoritesTabSchemeFromJson(Map<String, dynamic> json) =>
    FavoritesTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      type: json['type'] as String? ?? 'favorites',
    );

Map<String, dynamic> _$FavoritesTabSchemeToJson(FavoritesTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'type': instance.type,
    };

const _$FavoritesTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `favorites`.',
      'default': 'favorites',
    },
  },
  'required': ['titleL10n', 'icon'],
};

RecentsTabScheme _$RecentsTabSchemeFromJson(Map<String, dynamic> json) =>
    RecentsTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      supportsCallHistory:
          _readRecentsSupportsCallHistory(json, 'supportsCallHistory')
              as bool? ??
          true,
      layout:
          $enumDecodeNullable(
            _$RecentsLayoutSchemeEnumMap,
            json['layout'],
            unknownValue: RecentsLayoutScheme.tabbed,
          ) ??
          RecentsLayoutScheme.tabbed,
      type: json['type'] as String? ?? 'recents',
    );

Map<String, dynamic> _$RecentsTabSchemeToJson(RecentsTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'supportsCallHistory': instance.supportsCallHistory,
      'layout': _$RecentsLayoutSchemeEnumMap[instance.layout]!,
      'type': instance.type,
    };

const _$RecentsTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'supportsCallHistory': {
      'type': 'boolean',
      'description':
          'Local opt-in for remote call history (CDRs). Resolved against the server\n`callHistory` adapter capability in feature_access - both must be true.\n\nReads the `supportsCallHistory` key and falls back to the legacy `useCdrs`\nkey so existing configs keep their value.',
      'default': true,
    },
    'layout': {
      'enum': ['tabbed', 'unified'],
      'description':
          'How the section is arranged. A deployment that says nothing keeps the\narrangement it already has.\n\nRead leniently, as the contacts layout is: a configurator may offer an\narrangement before an installed app knows how to draw it, and such a\nbuild falls back to the one it knows rather than fail to read its\nsettings.',
      'default': 'tabbed',
    },
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `recents`.',
      'default': 'recents',
    },
  },
  'required': ['titleL10n', 'icon'],
};

const _$RecentsLayoutSchemeEnumMap = {
  RecentsLayoutScheme.tabbed: 'tabbed',
  RecentsLayoutScheme.unified: 'unified',
};

ContactsTabScheme _$ContactsTabSchemeFromJson(Map<String, dynamic> json) =>
    ContactsTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      contactSourceTypes:
          (json['contactSourceTypes'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      layout:
          $enumDecodeNullable(
            _$ContactsLayoutSchemeEnumMap,
            json['layout'],
            unknownValue: ContactsLayoutScheme.tabbed,
          ) ??
          ContactsLayoutScheme.tabbed,
      favorites: json['favorites'] as bool? ?? true,
      type: json['type'] as String? ?? 'contacts',
    );

Map<String, dynamic> _$ContactsTabSchemeToJson(ContactsTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'contactSourceTypes': instance.contactSourceTypes,
      'layout': _$ContactsLayoutSchemeEnumMap[instance.layout]!,
      'favorites': instance.favorites,
      'type': instance.type,
    };

const _$ContactsTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'contactSourceTypes': {
      'type': 'array',
      'items': {'type': 'string'},
      'default': [],
    },
    'layout': {
      'enum': ['tabbed', 'unified'],
      'description':
          'How the section is arranged. A deployment that says nothing keeps the\narrangement it already has.\n\nRead leniently: a configurator may offer an arrangement before an\ninstalled app knows how to draw it, and such a build has to fall back\nto the one it does know rather than fail to read its own settings.',
      'default': 'tabbed',
    },
    'favorites': {
      'type': 'boolean',
      'description':
          "Whether the favourites are one of the lists the chooser offers.\n\nThe list behind that entry is the favourites section's own - the same\nrows, in the order a person arranged them - not this section's list\nnarrowed down. Read only where the arrangement has a chooser, which is\nthe unified one; on by default, because a deployment picking that\narrangement is picking the one favourites live in.",
      'default': true,
    },
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `contacts`.',
      'default': 'contacts',
    },
  },
  'required': ['titleL10n', 'icon'],
};

const _$ContactsLayoutSchemeEnumMap = {
  ContactsLayoutScheme.tabbed: 'tabbed',
  ContactsLayoutScheme.unified: 'unified',
};

KeypadTabScheme _$KeypadTabSchemeFromJson(Map<String, dynamic> json) =>
    KeypadTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      type: json['type'] as String? ?? 'keypad',
    );

Map<String, dynamic> _$KeypadTabSchemeToJson(KeypadTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'type': instance.type,
    };

const _$KeypadTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `keypad`.',
      'default': 'keypad',
    },
  },
  'required': ['titleL10n', 'icon'],
};

MessagingTabScheme _$MessagingTabSchemeFromJson(Map<String, dynamic> json) =>
    MessagingTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      type: json['type'] as String? ?? 'messaging',
    );

Map<String, dynamic> _$MessagingTabSchemeToJson(MessagingTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'type': instance.type,
    };

const _$MessagingTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `messaging`.',
      'default': 'messaging',
    },
  },
  'required': ['titleL10n', 'icon'],
};

VoicemailTabScheme _$VoicemailTabSchemeFromJson(Map<String, dynamic> json) =>
    VoicemailTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      type: json['type'] as String? ?? 'voicemail',
    );

Map<String, dynamic> _$VoicemailTabSchemeToJson(VoicemailTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'type': instance.type,
    };

const _$VoicemailTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `voicemail`.',
      'default': 'voicemail',
    },
  },
  'required': ['titleL10n', 'icon'],
};

CallCenterTabScheme _$CallCenterTabSchemeFromJson(Map<String, dynamic> json) =>
    CallCenterTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      type: json['type'] as String? ?? 'callCenter',
    );

Map<String, dynamic> _$CallCenterTabSchemeToJson(
  CallCenterTabScheme instance,
) => <String, dynamic>{
  'enabled': instance.enabled,
  'initial': instance.initial,
  'titleL10n': instance.titleL10n,
  'icon': instance.icon,
  'type': instance.type,
};

const _$CallCenterTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `callCenter`.',
      'default': 'callCenter',
    },
  },
  'required': ['titleL10n', 'icon'],
};

EmbeddedTabScheme _$EmbeddedTabSchemeFromJson(Map<String, dynamic> json) =>
    EmbeddedTabScheme(
      enabled: json['enabled'] as bool? ?? true,
      initial: json['initial'] as bool? ?? false,
      titleL10n: json['titleL10n'] as String,
      icon: json['icon'] as String,
      embeddedResourceId: json['embeddedResourceId'] as String,
      showAppBar: json['showAppBar'] as bool? ?? true,
      type: json['type'] as String? ?? 'embedded',
    );

Map<String, dynamic> _$EmbeddedTabSchemeToJson(EmbeddedTabScheme instance) =>
    <String, dynamic>{
      'enabled': instance.enabled,
      'initial': instance.initial,
      'titleL10n': instance.titleL10n,
      'icon': instance.icon,
      'embeddedResourceId': instance.embeddedResourceId,
      'showAppBar': instance.showAppBar,
      'type': instance.type,
    };

const _$EmbeddedTabSchemeJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'enabled': {'type': 'boolean', 'default': true},
    'initial': {'type': 'boolean', 'default': false},
    'titleL10n': {'type': 'string'},
    'icon': {'type': 'string'},
    'embeddedResourceId': {
      'type': 'string',
      'description': 'Names the [EmbeddedResource] this tab shows.',
    },
    'showAppBar': {
      'type': 'boolean',
      'description':
          'Whether the tab shows the app bar above the page: its title and the account button.\n\nA page that brings a header of its own sets it to `false`, so the screen does not carry\ntwo of them; the page then starts right below the status bar.',
      'default': true,
    },
    'type': {
      'type': 'string',
      'description': 'The discriminator. Always `embedded`.',
      'default': 'embedded',
    },
  },
  'required': ['titleL10n', 'icon', 'embeddedResourceId'],
};

AppConfigSettings _$AppConfigSettingsFromJson(Map<String, dynamic> json) =>
    AppConfigSettings(
      sections:
          (json['sections'] as List<dynamic>?)
              ?.map(
                (e) => AppConfigSettingsSection.fromJson(
                  e as Map<String, dynamic>,
                ),
              )
              .toList() ??
          const [],
    );

Map<String, dynamic> _$AppConfigSettingsToJson(AppConfigSettings instance) =>
    <String, dynamic>{
      'sections': instance.sections.map((e) => e.toJson()).toList(),
    };

AppConfigSettingsSection _$AppConfigSettingsSectionFromJson(
  Map<String, dynamic> json,
) => AppConfigSettingsSection(
  titleL10n: json['titleL10n'] as String,
  enabled: json['enabled'] as bool? ?? true,
  items:
      (json['items'] as List<dynamic>?)
          ?.map(
            (e) => AppConfigSettingsItem.fromJson(e as Map<String, dynamic>),
          )
          .toList() ??
      const [],
);

Map<String, dynamic> _$AppConfigSettingsSectionToJson(
  AppConfigSettingsSection instance,
) => <String, dynamic>{
  'titleL10n': instance.titleL10n,
  'enabled': instance.enabled,
  'items': instance.items.map((e) => e.toJson()).toList(),
};

AppConfigSettingsItem _$AppConfigSettingsItemFromJson(
  Map<String, dynamic> json,
) => AppConfigSettingsItem(
  enabled: json['enabled'] as bool? ?? true,
  titleL10n: json['titleL10n'] as String,
  type: json['type'] as String,
  icon: json['icon'] as String,
  iconColor: json['iconColor'] as String?,
  embeddedResourceId: json['embeddedResourceId'] as String?,
);

Map<String, dynamic> _$AppConfigSettingsItemToJson(
  AppConfigSettingsItem instance,
) => <String, dynamic>{
  'enabled': instance.enabled,
  'titleL10n': instance.titleL10n,
  'type': instance.type,
  'icon': instance.icon,
  'iconColor': instance.iconColor,
  'embeddedResourceId': instance.embeddedResourceId,
};

AppConfigContacts _$AppConfigContactsFromJson(Map<String, dynamic> json) =>
    AppConfigContacts(
      details: json['details'] == null
          ? const AppConfigContactDetails()
          : AppConfigContactDetails.fromJson(
              json['details'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$AppConfigContactsToJson(AppConfigContacts instance) =>
    <String, dynamic>{'details': instance.details.toJson()};

AppConfigContactDetails _$AppConfigContactDetailsFromJson(
  Map<String, dynamic> json,
) => AppConfigContactDetails(
  actions: json['actions'] == null
      ? const AppConfigContactDetailsActions()
      : AppConfigContactDetailsActions.fromJson(
          json['actions'] as Map<String, dynamic>,
        ),
);

Map<String, dynamic> _$AppConfigContactDetailsToJson(
  AppConfigContactDetails instance,
) => <String, dynamic>{'actions': instance.actions.toJson()};

AppConfigContactDetailsActions _$AppConfigContactDetailsActionsFromJson(
  Map<String, dynamic> json,
) => AppConfigContactDetailsActions(
  appBar: (json['appBar'] as List<dynamic>?)?.map((e) => e as String).toList(),
  phoneTile: (json['phoneTile'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  emailTile: (json['emailTile'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
);

Map<String, dynamic> _$AppConfigContactDetailsActionsToJson(
  AppConfigContactDetailsActions instance,
) => <String, dynamic>{
  'appBar': instance.appBar,
  'phoneTile': instance.phoneTile,
  'emailTile': instance.emailTile,
};

AppConfigMessaging _$AppConfigMessagingFromJson(Map<String, dynamic> json) =>
    AppConfigMessaging(
      chats: json['chats'] == null
          ? const AppConfigChats()
          : AppConfigChats.fromJson(json['chats'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$AppConfigMessagingToJson(AppConfigMessaging instance) =>
    <String, dynamic>{'chats': instance.chats.toJson()};

AppConfigChats _$AppConfigChatsFromJson(Map<String, dynamic> json) =>
    AppConfigChats(
      groupChatButtonEnabled: json['groupChatButtonEnabled'] as bool? ?? true,
      contactInfo: json['contactInfo'] == null
          ? const ChatContactInfo()
          : ChatContactInfo.fromJson(
              json['contactInfo'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$AppConfigChatsToJson(AppConfigChats instance) =>
    <String, dynamic>{
      'groupChatButtonEnabled': instance.groupChatButtonEnabled,
      'contactInfo': instance.contactInfo.toJson(),
    };

ChatContactInfo _$ChatContactInfoFromJson(Map<String, dynamic> json) =>
    ChatContactInfo(
      showVideoButtonAction: json['showVideoButtonAction'] as bool? ?? true,
    );

Map<String, dynamic> _$ChatContactInfoToJson(ChatContactInfo instance) =>
    <String, dynamic>{'showVideoButtonAction': instance.showVideoButtonAction};
