# Application Configuration

This document outlines the main application configuration, which controls high-level features,
navigation structure, and screen-specific behaviors.

## Table of Contents

- [Login Configuration](#login-configuration)
  - [Sign-In Tab Order](#sign-in-tab-order)
  - [Login QR Sign-In](#login-qr-sign-in)
  - [Login Common](#login-common)
  - [Login Mode Select](#login-mode-select)
- [Main Configuration](#main-configuration)
  - [Bottom Menu Configuration](#bottom-menu-configuration)
  - [Tab Variants](#tab-variants)
- [Call Configuration](#call-configuration)
  - [Transfer Configuration](#transfer-configuration)
  - [ICE Configuration](#ice-configuration)
  - [CRM Button](#crm-button)
  - [Call Pull Video Strategy](#call-pull-video-strategy)
- [Settings Configuration](#settings-configuration)
  - [Settings Sections](#settings-sections)
  - [Settings Items](#settings-items)
- [Embedded Pages](#embedded-pages)

---

## Login Configuration

The `loginConfig` section defines the app’s login screen behavior and embedded onboarding logic.

```json
{
  "loginConfig": {
    "signinOrder": ["passwordSignin", "otpSignin", "signup"],
    "qr": {
      "enabled": false,
      "formats": [
        { "type": "uri", "schemes": ["csc"] },
        { "type": "json" }
      ],
      "expectedHost": null
    },
    "common": {
      "fullScreenLaunchEmbeddedResourceId": "1"
    },
    "modeSelect": {
      "greetingL10n": "PortaPhone",
      "actions": [
        {
          "enabled": true,
          "type": "login",
          "titleL10n": "login_Button_signUpToDemoInstance"
        },
        {
          "enabled": true,
          "type": "embedded",
          "titleL10n": "login_Button_signIn",
          "embeddedId": "1"
        }
      ]
    }
  }
}
```

### Sign-In Tab Order

| Field         | Type           | Default                                    | Description                                                                                                                    |
|---------------|----------------|--------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------|
| `signinOrder` | `List<String>` | `["passwordSignin", "otpSignin", "signup"]` | Order of the sign-in tabs on the login switch screen, by login type name (incl. `qrSignin`). Only the types actually available are shown; the first one is selected by default. Unknown or omitted names are placed last. |

### Login QR Sign-In

The `qr` block enables signing in by scanning a provisioning QR code
(`scheme:user:password@host`). See [qr_signin.md](qr_signin.md) for the payload
format, scheme descriptions and screen behavior.

| Field          | Type           | Default   | Description                                                                                   |
|----------------|----------------|-----------|-----------------------------------------------------------------------------------------------|
| `enabled`      | `bool`         | `false`   | Whether the QR sign-in tab is available. The tab also requires the backend to support password sign-in. |
| `formats`      | `List<Format>` | uri (csc) + json | Accepted payload formats (`{ "type": "uri" | "json", "schemes": [...] }`), probed in this order; `schemes` applies to `uri` only. |
| `expectedHost` | `string?`      | `null`    | Expected host (cloud id) of the code, shared by all formats; mismatching codes are rejected. `null` accepts any host. |

### Login Common

| Field                                | Type      | Description                                                                 |
|--------------------------------------|-----------|-----------------------------------------------------------------------------|
| `fullScreenLaunchEmbeddedResourceId` | `string?` | Optional ID of an embedded resource to launch directly as the login screen. |

### Login Mode Select

Defines how login modes appear on the welcome screen.

| Field          | Type                              | Default            | Description                                           |
|----------------|-----------------------------------|--------------------|-------------------------------------------------------|
| `greetingL10n` | `string?`                         | —                  | Greeting text key.                                    |
| `actions`      | `List<AppConfigModeSelectAction>` | one default action | List of available login actions (native or embedded). |

Each `AppConfigModeSelectAction` includes:

| Field        | Type      | Description                                      |
|--------------|-----------|--------------------------------------------------|
| `enabled`    | `bool`    | Whether the action button is visible.            |
| `type`       | `string`  | Defines the action type (`login` or `embedded`). |
| `titleL10n`  | `string`  | Localized title of the button.                   |
| `embeddedId` | `string?` | Optional ID referencing an embedded resource.    |

---

## Main Configuration

The `mainConfig` section defines the bottom navigation structure and core feature availability for
the application.

```json
{
  "mainConfig": {
    "bottomMenu": {
      "cacheSelectedTab": true,
      "tabs": [
        {
          "enabled": true,
          "initial": false,
          "type": "favorites",
          "titleL10n": "main_BottomNavigationBarItemLabel_favorites",
          "icon": "0xe5fd"
        },
        {
          "enabled": true,
          "initial": false,
          "type": "recents",
          "titleL10n": "main_BottomNavigationBarItemLabel_recents",
          "icon": "0xe03a"
        },
        {
          "enabled": true,
          "initial": false,
          "type": "contacts",
          "titleL10n": "main_BottomNavigationBarItemLabel_contacts",
          "icon": "0xee35",
          "contactSourceTypes": [
            "local",
            "external"
          ]
        },
        {
          "enabled": true,
          "initial": true,
          "type": "keypad",
          "titleL10n": "main_BottomNavigationBarItemLabel_keypad",
          "icon": "0xe1ce"
        },
        {
          "enabled": true,
          "initial": false,
          "type": "messaging",
          "titleL10n": "main_BottomNavigationBarItemLabel_chats",
          "icon": "0xe155"
        },
        {
          "enabled": false,
          "initial": false,
          "type": "embedded",
          "titleL10n": "main_BottomNavigationBarItemLabel_embedded",
          "icon": "0xe2ce",
          "embeddedResourceId": "example_embedded_payload_data"
        }
      ]
    },
    "systemNotificationsEnabled": true
  }
}
```

### Bottom Menu Configuration

Each entry in the `tabs` array defines a **navigation tab** within the app’s main bottom bar.
The configuration is parsed into `BottomMenuTabScheme` union variants depending on the `type` value.

#### Common Fields

| Field       | Type     | Default | Description                                                                                                  |
|-------------|----------|---------|--------------------------------------------------------------------------------------------------------------|
| `enabled`   | `bool`   | `true`  | Whether the tab is visible and active in the UI.                                                             |
| `initial`   | `bool`   | `false` | Whether the tab should be selected by default at startup.                                                    |
| `type`      | `string` | —       | Defines which tab variant to render (`favorites`, `recents`, `contacts`, `keypad`, `messaging`, `voicemail`, `callCenter`, `embedded`). |
| `titleL10n` | `string` | —       | Localization key for the tab title.                                                                          |
| `icon`      | `string` | —       | Material icon codepoint (hex string).                                                                        |

---

### Tab Variants

### **FavoritesTabScheme**

Simple favorites list screen.

```json
{
  "type": "favorites",
  "enabled": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_favorites",
  "icon": "0xe5fd"
}
```

### **RecentsTabScheme**

Recent calls or history screen.

```json
{
  "type": "recents",
  "enabled": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_recents",
  "icon": "0xe03a",
  "supportsCallHistory": true,
  "layout": "tabbed"
}
```

| Field                 | Type      | Default    | Description |
| --------------------- | --------- | ---------- | ----------- |
| `supportsCallHistory` | `boolean` | `true`     | Local opt-in for remote call history (CDRs). |
| `layout`              | `string`  | `"tabbed"` | Where the filter and the list's actions sit: `tabbed` or `unified`. |

`layout` arranges the same lists and the same actions two ways:

- `tabbed` - the All / Missed filters as tabs under the title, and the list's actions ("Clear call
  history") on a floating button at the corner of the list. This is the arrangement the app had
  before `layout` existed, and the one a config that says nothing keeps.
- `unified` - the header of the unified contacts screen: the filter is a chooser on the line under
  the title, and the actions open from a menu button at the other end of that line, where contacts
  has its search.

An unknown `layout` value falls back to `tabbed`, so a configurator may offer an arrangement before
an installed app knows how to draw it.

Remote call history (CDRs) is shown only when both signals agree: the resolved local flag is `true`
AND the server advertises the `callHistory` adapter capability in system-info. When either is false
the recents tab falls back to the local device call log. The legacy `useCdrs` key is still accepted
on read and migrated to `supportsCallHistory`.

The local flag can be overridden remotely via the Firebase Remote Config boolean
`feature_call_history_enabled`: when set, it takes precedence over the config `supportsCallHistory`
value; when unset it falls back to the config value. The remote override can flip the local opt-in
either way, but it never bypasses the server `callHistory` capability - the capability gate always
applies. Resolution: `(feature_call_history_enabled ?? supportsCallHistory) && callHistory`.

### **ContactsTabScheme**

Contact list screen.

```json
{
  "type": "contacts",
  "enabled": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_contacts",
  "icon": "0xee35",
  "contactSourceTypes": [
    "local",
    "external"
  ],
  "layout": "unified",
  "favorites": true
}
```

| Field                | Type       | Default    | Description                                                             |
|----------------------|------------|------------|-------------------------------------------------------------------------|
| `contactSourceTypes` | `string[]` | `[]`       | Which address books to offer (`local`, `external`).                     |
| `layout`             | `string`   | `"tabbed"` | How the section is arranged: `tabbed` or `unified`.                     |
| `favorites`          | `bool`     | `true`     | Whether favorites are one of the lists offered. Read for `unified` only. |

`layout` picks between two screens, not two styles of one:

- `tabbed` - a tab per address book, and favorites live in a `favorites` tab of the bottom bar.
  This is the arrangement the app had before `layout` existed, and the one a config that says
  nothing keeps.
- `unified` - one list at a time, named by a chooser on the line under the title: each address
  book, plus - when `favorites` is on - the favorites, as one more entry of that same control.
  Rows of an address book carry a star here, so a favorite is recognisable from the whole list.

An unknown `layout` value falls back to `tabbed`, so a configurator may offer an arrangement
before an installed app knows how to draw it.

`favorites` is read only for `unified`. With `tabbed`, the favorites tab of the bottom bar
decides instead, and stating it here would be a value nothing reads. The list behind the entry
is the favorites section's own - the same rows, in the order a person arranged them - not the
contacts list narrowed down, so the two never disagree. It is not searchable, and the search
control steps aside while it is shown. Turning `favorites` off drops the entry; if the section
also has a single address book, the chooser goes with it and the search box takes the line.

Both surfaces may be enabled at once - a `favorites` tab in the bottom bar and `favorites: true`
here. Nothing forbids it and the two show the same list, but a person then reaches it two ways.

### **KeypadTabScheme**

Dial pad screen.

```json
{
  "type": "keypad",
  "enabled": true,
  "initial": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_keypad",
  "icon": "0xe1ce"
}
```

### **MessagingTabScheme**

Messaging or chat tab.

```json
{
  "type": "messaging",
  "enabled": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_chats",
  "icon": "0xe155"
}
```

### **VoicemailTabScheme**

Voicemail list as a section of its own.

```json
{
  "type": "voicemail",
  "enabled": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_voicemail",
  "icon": "0xe6c1"
}
```

Shown only when the server advertises the `voicemail` capability in system-info; a configured tab
is dropped from the menu on a core without it, the way a contacts tab with no usable source is.

This tab and the `voicemail` item of the settings list are configured independently: a deployment
may offer voicemail from either, from both, or from neither. Both lead to the same screen and share
one local store, so what is read in one place is read in the other.

### **CallCenterTabScheme**

The call queues this user serves as an agent.

```json
{
  "type": "callCenter",
  "enabled": true,
  "titleL10n": "main_BottomNavigationBarItemLabel_callCenter",
  "icon": "0xf0ee"
}
```

Shown only when the server advertises the `callCenter` capability AND the backend has already
answered that this account is an agent of at least one queue - a section that could only say "you
are not an agent" is worse than none. That answer is remembered per account from the previous
session, because the tab set is built before a session can ask; someone made an agent today gets
the section at the next start, with the settings item, which asks live, there for them meanwhile.

This tab and the `callCenter` item of the settings list are configured independently, like the two
voicemail placements, and lead to the same screen over one data layer.

### **EmbeddedTabScheme**

Embedded web resource tab.

```json
{
  "type": "embedded",
  "enabled": false,
  "titleL10n": "main_BottomNavigationBarItemLabel_embedded",
  "icon": "0xe2ce",
  "embeddedResourceId": "example_embedded_payload_data"
}
```

- `embeddedResourceId`: reference to a resource from the `embeddedResources` array in the root
  configuration.
- `showAppBar` (optional, default `true`): whether the tab shows the app bar above the page,
  with the tab title and the account button. Set `false` for a page that has a header of its
  own; the page then starts right below the status bar. The account button goes with the bar,
  so keep the bar on at least one tab, or link to the settings from the page, or users cannot
  reach their account and settings.

### Notes

- The `type` field acts as a discriminator for parsing `BottomMenuTabScheme` variants. Unrecognized
  values will cause deserialization to fail.
- Tabs can be reordered or disabled, and the UI will adapt dynamically.
- `cacheSelectedTab: true` enables the app to remember the last active tab across sessions.

## Call Configuration

```json
{
  "callConfig": {
    "videoEnabled": true,
    "transfer": {
      "enableBlindTransfer": true,
      "enableAttendedTransfer": true
    },
    "ice": {
      "certificateVerification": "verify",
      "certificateVerificationConfigurable": true
    }
  }
}
```

- `videoEnabled`: Enables video calls
- `transfer`: Call forwarding settings
- `ice`: How the certificate of a `turns:` relay is verified

### Transfer Configuration

- `enableBlindTransfer`: Enables blind call transfer.
- `enableAttendedTransfer`: Enables attended call transfer.

### Audio Configuration

`callConfig.audio`:

```json
"audio": {
  "speakerOnMinimize": true,
  "speakerOnMinimizeConfigurable": false,
  "voiceNoiseReduction": false
}
```

- `speakerOnMinimize`: whether an audio call moves to the loudspeaker when its screen is left (the
  Back arrow, the start of a transfer) and back to the earpiece when the screen is opened again.
  `true` by default. Only a call on the earpiece is moved: a headset or a speaker the person turned
  on stays as it is, and so does a video call. Set it to `false` for a deployment where leaving the
  call screen must not change where the call is heard.
- `speakerOnMinimizeConfigurable`: whether media settings offers the switch, letting a person
  change the value on their own device. `false` by default. Where it is offered the device's
  choice wins; where it is not, a choice stored earlier is ignored and the value above applies.
- `voiceNoiseReduction`: whether RNNoise runs on the voice a person sends, for everyone who has not
  chosen in media settings. `false` by default. Media settings always offers the switch, and a choice
  made there wins over this value, off included. A phone the noise reduction cannot run on ignores it.

### ICE Configuration

- `certificateVerification`: `verify` (default) or `disabled`. An unrecognised value reads as
  `verify`, so a configuration naming a policy this build does not know cannot stop it starting.
- `certificateVerificationConfigurable`: whether media settings offers the control, letting a person
  change the value on their own device. The device's choice wins; where none was made, the value
  above applies, and a later change of it still reaches everyone who never touched the control.

`verify` leaves the media library's own check in place, which accepts a certificate the system
trusts. `disabled` stops verifying that connection entirely - **hostname included**, so any
certificate for any name is accepted. It exists for a deployment whose TURN certificate the system
does not trust - self-signed, or from a private CA - and whose calls cannot wait for that to be
fixed properly; call audio and video stay protected by DTLS-SRTP either way. How the library judges
such a certificate is in [ice_servers.md](../architecture/ice_servers.md).

### CRM Button

`callConfig.crmButton` puts a button in the toolbar of the call screen that opens the caller's
record in a CRM, as an embedded page over the call screen. Absent - the default - means no
button.

```json
{
  "callConfig": {
    "crmButton": {
      "enabled": true,
      "embeddedResourceId": "crm",
      "icon": "0xe18b",
      "titleL10n": "CRM",
      "minNumberDigits": 5
    }
  },
  "embeddedResources": [
    {
      "id": "crm",
      "uri": "https://crm.example.com/contact?phone={number}&direction={direction}",
      "payload": ["coreToken"]
    }
  ]
}
```

- `embeddedResourceId`: the resource from `embeddedResources` the button opens. Unset, or naming
  no resource, means no button. The page gets the resource's `payload` like any embedded page
  (`coreToken` signs the user in to the CRM), and its `reconnectStrategy` and `resultStrategy`.
- The resource's `uri` may carry `{number}`, `{number_digits}` and `{direction}` (also written
  `%7Bnumber%7D`). When the button is pressed they are replaced by the remote number of the call,
  by its digits alone and by `inbound` or `outbound`, URL-encoded: `+1 555 0100` arrives as
  `%2B1%20555%200100` in `{number}` and as `15550100` in `{number_digits}`, for a CRM that looks
  numbers up without the plus.
- `icon` (optional): a Material Icons code point in hex, as for the bottom menu. Unset, or not a
  code point, gives the app's own icon (`contact_page_outlined`); `0xe18b` is `contact_page`.
- `titleL10n` (optional): the name of the button, read by a screen reader, and the title of the
  page; a localization key or the text itself. Unset, the button is called "Open CRM" and the page
  takes the resource's `toolbar.titleL10n`.
- `minNumberDigits` (optional, default `5`): how many digits the remote number must have. Only
  digits count, so `+`, spaces and dashes do not; the default leaves out calls between extensions
  of up to four digits.
- `enabled` (optional, default `true`): switches the button off without removing the entry.

When it is shown: on the call screen of a phone (not on a watch), for the call in focus, while
it is not an incoming call still ringing - the screen is about answering it then - and not
ended. An outgoing call has it from the start, while it rings.

What the page does to the call: nothing. The call screen stays under the page and the call goes
on; Back, or the page's back arrow, returns to it. A call that starts ringing meanwhile closes
the page, so it can be answered, and the call ending closes it together with the call screen.

### Call Pull Video Strategy

Call Pull lets a user take over (pull) a call that is active on another of their
devices. Pulling a **video** call used to fail: the pull offer was audio-only, so
the server's answer kept the original `m=video` and `setRemoteDescription` rejected
it ("order of m-lines in answer doesn't match order in offer"). The behaviour is
controlled by a strategy configured under the top-level `supported` array:

```json
{
  "supported": [
    {
      "type": "callPull",
      "videoStrategy": "softMute"
    }
  ]
}
```

`videoStrategy` must match a `CallPullVideoStrategy` enum name. If the entry is
omitted or the value is invalid, it defaults to `softMute`.

| Strategy | Pull offer | Local camera | Needs backend `has_video` | Video-call result |
|----------|------------|--------------|---------------------------|-------------------|
| `softMute` (default) | recvonly video m-line | stays off | no | remote video is received, camera off; user can enable it afterwards |
| `hideVideo` | no video m-line | stays off | yes | known-video dialogs are excluded from the pull list |
| `mirror` | `video = has_video` | on for a video pull | yes | a video dialog is pulled as a full video call |

- `softMute`: the offer carries a `recvonly` video m-line (no camera opened), so the
  offer/answer media layouts match without any backend change. This is the safe
  default and works where dialog-info carries no media-type flag (e.g. PortaSwitch).
- `hideVideo`: video dialogs are dropped from the pull list, so only audio calls are
  pullable. Requires the backend to report media type via dialog-info `has_video`.
- `mirror`: the pull mirrors the real media - a video dialog is pulled through the
  normal video-call path (camera-backed video m-line) and an audio dialog as audio.
  Requires `has_video` and a server that answers a matching video answer; it opens
  the local camera on a video pull.

**Runtime override.** The strategy can also be set via the Firebase Remote Config
key `feature_call_pull_video_strategy`, which takes precedence over the configurator
default (resolution order: Remote Config override > configurator default >
`softMute`). On web the realtime Remote Config stream is skipped (see [web.md](../guides/web.md)), so a
change there applies on the next startup rather than live.

## Settings Configuration

### Settings Sections

```json
{
  "sections": [
    {
      "titleL10n": "settings_ListViewTileTitle_settings",
      "enabled": true,
      "items": [
        {
          "type": "network",
          "titleL10n": "settings_ListViewTileTitle_network",
          "icon": "0xe424"
        },
        {
          "type": "mediaSettings",
          "titleL10n": "settings_ListViewTileTitle_mediaSettings",
          "icon": "0xf1cf"
        },
        {
          "type": "embedded",
          "titleL10n": "settings_ListViewTileTitle_termsConditions",
          "icon": "0xeedf",
          "embeddedResourceId": 4
        }
      ]
    }
  ]
}
```

- `titleL10n`: Localized section title
- `enabled`: Whether the section is active
- `items`: List of settings in the section

### Settings Items

Each settings item includes:

- `type`: Setting type (`network`, `mediaSettings`, `voicemail`, `callCenter`, `embedded`, ...)
- `titleL10n`: Localized name
- `icon`: Item icon

## Embedded Pages

Embedded pages allow extending the PortaPhone app with custom web content. These pages can be
integrated either as a bottom
menu tab or as a settings item.
See [embedded_resources.md](application_embedded_config.md) for full details of the embedded web
pages configuration.
