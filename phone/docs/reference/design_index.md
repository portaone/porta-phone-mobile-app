# Design index

Every screen of the app, one row each, with its artboard on the PortaPhone design canvas.
An artboard holds the screen in every state the backend capabilities and the brand configuration
allow: the base state first, then one card per gate and per environment state, each with a note
naming the gate, the variant and the source screenshot. A grey card is a state that could not be
reached on the test stand, with the reason.

How the index is used and kept up to date: [design.md](../guides/design.md).

## Phone

On the canvas (link: `tool/scripts/design_url.sh`, see [design.md](../guides/design.md)): the drawn screens on page Phone, the shots on page Phone: shots. Each artboard title starts with the screen code.

| Screen | Name | Shots | Unreachable |
|---|---|---|---|
| `B-LOGIN-START` | Start screen (mode select) | 13 | 0 |
| `B-LOGIN-WAYS` | Sign-in method choice (LoginSwitch) | 8 | 1 |
| `B-LOGIN-OTP-REQ` | OTP: request | 3 | 0 |
| `B-LOGIN-OTP-CODE` | OTP: code entry | 1 | 0 |
| `B-LOGIN-PASS` | Password sign-in | 2 | 0 |
| `B-LOGIN-SIGNUP-REQ` | Sign-up: request | 1 | 0 |
| `B-LOGIN-SIGNUP-CODE` | Sign-up: code | 0 | 1 |
| `B-LOGIN-QR` | QR sign-in: scanner, camera permission, check | 4 | 0 |
| `B-LOGIN-CORE` | Custom Core URL | 1 | 0 |
| `B-LOGIN-EMB` | Embedded full-screen sign-in page | 2 | 0 |
| `B-DEVICE-LIMIT` | Device limit | 0 | 1 |
| `B-TERMS` | User agreement | 1 | 0 |
| `B-CONTACTS-AGREE` | Contacts consent | 1 | 0 |
| `B-PERMS` | Permissions, vendor hints and special permissions | 2 | 0 |
| `B-MAIN` | Main: bottom tab bar and tab app bar (status, avatar, bell, pickup badge) | 27 | 2 |
| `B-PICK` | Destination pick mode | 5 | 0 |
| `B-FAV` | Favorites | 12 | 0 |
| `B-RECENTS-LOG` | Recents (device call log) | 10 | 0 |
| `B-RECENTS-CDR` | Recents (server history) | 19 | 1 |
| `B-CONTACTS-TABS` | Contacts (tabbed) | 15 | 0 |
| `B-CONTACTS-UNIFIED` | Contacts (unified) | 18 | 0 |
| `B-KEYPAD` | Keypad | 8 | 0 |
| `B-CHATS` | Chats | 16 | 0 |
| `B-CHATS-UNSUPPORTED` | Chats (not supported) | 2 | 0 |
| `B-VM` | Voicemail | 10 | 1 |
| `B-CC` | Call center | 7 | 1 |
| `B-EMB-TAB` | Embedded page as a tab | 6 | 0 |
| `B-CONTACT` | Contact card | 16 | 0 |
| `B-NUMBER-LOG` | Calls with a number (device log, server history) | 5 | 0 |
| `B-CHAT-CONV` | Conversation: chat | 6 | 0 |
| `B-SMS-CONV` | Conversation: SMS | 0 | 2 |
| `B-CONV-INFO` | Conversation and group info | 3 | 0 |
| `B-NEW-CHAT` | New chat: contact, group members, group name | 5 | 0 |
| `B-NEW-SMS` | New SMS | 2 | 0 |
| `B-VM-MSG` | Voicemail message | 0 | 3 |
| `B-CALL-OUT` | Outgoing: connecting, ringing | 1 | 0 |
| `B-CALL-IN` | Incoming | 5 | 0 |
| `B-CALL-AUDIO` | Active audio call | 9 | 2 |
| `B-CALL-VIDEO` | Active video call (remote video, preview, Fit/Cover/Blur) | 6 | 0 |
| `B-CALL-HOLD` | On hold | 1 | 0 |
| `B-CALL-MULTI` | Several lines, incoming among several | 5 | 0 |
| `B-CALL-KEYPAD` | DTMF keypad | 2 | 0 |
| `B-CALL-TRANSFER` | Transfer menu | 3 | 0 |
| `B-CALL-AUDIODEV` | Audio device choice | 0 | 1 |
| `B-CALL-MINI` | Minimised call over a screen | 5 | 0 |
| `B-CALL-MORE` | More grid | 0 | 2 |
| `B-SETTINGS` | Settings list | 26 | 1 |
| `B-NOTIF` | System notifications | 2 | 0 |
| `B-UPDATE` | Update required | 1 | 0 |
| `B-COMPAT` | Incompatible Core | 2 | 0 |
| `B-SESSION-RESTART` | Session restart: loading, Core unreachable | 1 | 0 |
| `B-TEARDOWN` | Signing out | 1 | 0 |
| `B-CONFIRM` | Confirmation dialogs | 1 | 0 |
| `B-ERROR` | Error snackbar and error details | 4 | 1 |
| `B-CALL-LOG` | Call log | 1 | 0 |
| `E-CALL-OVER` | Over a call | 2 | 0 |
| `E-NET-BACK` | Network back | 2 | 0 |
| `E-NET-OFF` | No network | 3 | 0 |
| `E-PERM` | Permission denied | 1 | 0 |
| `E-SERVICE` | Service unavailable | 2 | 0 |
| `E-UPDATE-STUCK` | Update required that stays | 1 | 0 |
| `EXT-CONF` | Extension: conference | 1 | 0 |
| `EXT-MUTE-SHEET` | Extension: mute sheet | 1 | 0 |

## Watch

On the canvas (link: `tool/scripts/design_url.sh`, see [design.md](../guides/design.md)): the drawn screens on page Watch, the shots on page Watch: shots. Each artboard title starts with the screen code.

| Screen | Name | Shots | Unreachable |
|---|---|---|---|
| `B-LOGIN-START` | Start screen (mode select) | 6 | 2 |
| `B-LOGIN-WAYS` | Sign-in method choice (LoginSwitch) | 7 | 2 |
| `B-LOGIN-OTP-REQ` | OTP: request | 4 | 0 |
| `B-LOGIN-OTP-CODE` | OTP: code entry | 0 | 1 |
| `B-LOGIN-PASS` | Password sign-in | 5 | 0 |
| `B-LOGIN-SIGNUP-REQ` | Sign-up: request | 1 | 0 |
| `B-LOGIN-SIGNUP-CODE` | Sign-up: code | 0 | 1 |
| `B-LOGIN-QR` | QR sign-in: scanner, camera permission, check | 0 | 2 |
| `B-LOGIN-CORE` | Custom Core URL | 0 | 1 |
| `B-LOGIN-EMB` | Embedded full-screen sign-in page | 2 | 1 |
| `B-DEVICE-LIMIT` | Device limit | 0 | 1 |
| `B-TERMS` | User agreement | 5 | 0 |
| `B-CONTACTS-AGREE` | Contacts consent | 5 | 0 |
| `B-PERMS` | Permissions, vendor hints and special permissions | 8 | 0 |
| `B-MAIN` | Main: bottom tab bar and tab app bar (status, avatar, bell, pickup badge) | 31 | 6 |
| `B-PICK` | Destination pick mode | 4 | 1 |
| `B-FAV` | Favorites | 8 | 3 |
| `B-RECENTS-LOG` | Recents (device call log) | 1 | 2 |
| `B-RECENTS-CDR` | Recents (server history) | 12 | 4 |
| `B-CONTACTS-TABS` | Contacts (tabbed) | 7 | 3 |
| `B-CONTACTS-UNIFIED` | Contacts (unified) | 11 | 0 |
| `B-KEYPAD` | Keypad | 8 | 1 |
| `B-CHATS` | Chats | 13 | 1 |
| `B-CHATS-UNSUPPORTED` | Chats (not supported) | 0 | 2 |
| `B-VM` | Voicemail | 7 | 4 |
| `B-CC` | Call center | 4 | 1 |
| `B-EMB-TAB` | Embedded page as a tab | 5 | 2 |
| `B-CONTACT` | Contact card | 18 | 4 |
| `B-NUMBER-LOG` | Calls with a number (device log, server history) | 3 | 0 |
| `B-CHAT-CONV` | Conversation: chat | 5 | 1 |
| `B-SMS-CONV` | Conversation: SMS | 0 | 2 |
| `B-CONV-INFO` | Conversation and group info | 0 | 3 |
| `B-NEW-CHAT` | New chat: contact, group members, group name | 3 | 0 |
| `B-NEW-SMS` | New SMS | 2 | 0 |
| `B-VM-MSG` | Voicemail message | 0 | 3 |
| `B-CALL-OUT` | Outgoing: connecting, ringing | 6 | 0 |
| `B-CALL-IN` | Incoming | 9 | 0 |
| `B-CALL-AUDIO` | Active audio call | 7 | 3 |
| `B-CALL-VIDEO` | Active video call (remote video, preview, Fit/Cover/Blur) | 3 | 1 |
| `B-CALL-HOLD` | On hold | 2 | 0 |
| `B-CALL-MULTI` | Several lines, incoming among several | 6 | 0 |
| `B-CALL-KEYPAD` | DTMF keypad | 1 | 0 |
| `B-CALL-TRANSFER` | Transfer menu | 7 | 0 |
| `B-CALL-AUDIODEV` | Audio device choice | 0 | 1 |
| `B-CALL-MINI` | Minimised call over a screen | 4 | 0 |
| `B-CALL-MORE` | More grid | 11 | 0 |
| `B-SETTINGS` | Settings list | 42 | 2 |
| `B-NOTIF` | System notifications | 0 | 3 |
| `B-UPDATE` | Update required | 2 | 0 |
| `B-COMPAT` | Incompatible Core | 1 | 0 |
| `B-CONFIRM` | Confirmation dialogs | 2 | 0 |
| `B-ERROR` | Error snackbar and error details | 3 | 2 |

## Tablet

On the canvas (link: `tool/scripts/design_url.sh`, see [design.md](../guides/design.md)): the drawn screens on page Tablet, the shots on page Tablet: shots. Each artboard title starts with the screen code.

| Screen | Name | Shots | Unreachable |
|---|---|---|---|
| `B-LOGIN-START` | Start screen (mode select) | 12 | 0 |
| `B-LOGIN-WAYS` | Sign-in method choice (LoginSwitch) | 5 | 1 |
| `B-LOGIN-OTP-REQ` | OTP: request | 2 | 0 |
| `B-LOGIN-OTP-CODE` | OTP: code entry | 0 | 1 |
| `B-LOGIN-PASS` | Password sign-in | 1 | 0 |
| `B-LOGIN-SIGNUP-REQ` | Sign-up: request | 1 | 0 |
| `B-LOGIN-SIGNUP-CODE` | Sign-up: code | 0 | 1 |
| `B-LOGIN-QR` | QR sign-in: scanner, camera permission, check | 2 | 0 |
| `B-LOGIN-CORE` | Custom Core URL | 1 | 0 |
| `B-LOGIN-EMB` | Embedded full-screen sign-in page | 2 | 0 |
| `B-DEVICE-LIMIT` | Device limit | 0 | 1 |
| `B-TERMS` | User agreement | 1 | 0 |
| `B-CONTACTS-AGREE` | Contacts consent | 1 | 0 |
| `B-PERMS` | Permissions, vendor hints and special permissions | 3 | 0 |
| `B-MAIN` | Main: bottom tab bar and tab app bar (status, avatar, bell, pickup badge) | 25 | 2 |
| `B-PICK` | Destination pick mode | 5 | 0 |
| `B-FAV` | Favorites | 6 | 1 |
| `B-RECENTS-LOG` | Recents (device call log) | 5 | 0 |
| `B-RECENTS-CDR` | Recents (server history) | 13 | 1 |
| `B-CONTACTS-TABS` | Contacts (tabbed) | 17 | 0 |
| `B-CONTACTS-UNIFIED` | Contacts (unified) | 10 | 0 |
| `B-KEYPAD` | Keypad | 4 | 0 |
| `B-CHATS` | Chats | 13 | 2 |
| `B-CHATS-UNSUPPORTED` | Chats (not supported) | 2 | 0 |
| `B-VM` | Voicemail | 5 | 4 |
| `B-CC` | Call center | 7 | 1 |
| `B-EMB-TAB` | Embedded page as a tab | 4 | 0 |
| `B-CONTACT` | Contact card | 10 | 0 |
| `B-NUMBER-LOG` | Calls with a number (device log, server history) | 3 | 0 |
| `B-CHAT-CONV` | Conversation: chat | 5 | 0 |
| `B-SMS-CONV` | Conversation: SMS | 0 | 2 |
| `B-CONV-INFO` | Conversation and group info | 2 | 1 |
| `B-NEW-CHAT` | New chat: contact, group members, group name | 5 | 0 |
| `B-NEW-SMS` | New SMS | 2 | 0 |
| `B-VM-MSG` | Voicemail message | 0 | 3 |
| `B-CALL-OUT` | Outgoing: connecting, ringing | 3 | 0 |
| `B-CALL-IN` | Incoming | 3 | 0 |
| `B-CALL-AUDIO` | Active audio call | 7 | 2 |
| `B-CALL-VIDEO` | Active video call (remote video, preview, Fit/Cover/Blur) | 7 | 0 |
| `B-CALL-HOLD` | On hold | 1 | 0 |
| `B-CALL-MULTI` | Several lines, incoming among several | 4 | 0 |
| `B-CALL-KEYPAD` | DTMF keypad | 1 | 0 |
| `B-CALL-TRANSFER` | Transfer menu | 5 | 0 |
| `B-CALL-AUDIODEV` | Audio device choice | 0 | 1 |
| `B-CALL-MINI` | Minimised call over a screen | 3 | 0 |
| `B-CALL-MORE` | More grid | 0 | 2 |
| `B-SETTINGS` | Settings list | 21 | 2 |
| `B-NOTIF` | System notifications | 3 | 0 |
| `B-UPDATE` | Update required | 1 | 0 |
| `B-COMPAT` | Incompatible Core | 2 | 0 |
| `B-SESSION-RESTART` | Session restart: loading, Core unreachable | 2 | 0 |
| `B-TEARDOWN` | Signing out | 1 | 0 |
| `B-CONFIRM` | Confirmation dialogs | 2 | 0 |
| `B-ERROR` | Error snackbar and error details | 4 | 1 |
| `E-UPDATE-STUCK` | Update required that stays | 1 | 0 |

## Desktop (web build)

On the canvas (link: `tool/scripts/design_url.sh`, see [design.md](../guides/design.md)): the drawn screens on page Desktop, the shots on page Desktop: shots. Each artboard title starts with the screen code.

| Screen | Name | Shots | Unreachable |
|---|---|---|---|
| `B-LOGIN-START` | Start screen (mode select) | 4 | 3 |
| `B-LOGIN-WAYS` | Sign-in method choice (LoginSwitch) | 5 | 2 |
| `B-LOGIN-OTP-REQ` | OTP: request | 4 | 0 |
| `B-LOGIN-OTP-CODE` | OTP: code entry | 0 | 1 |
| `B-LOGIN-PASS` | Password sign-in | 1 | 0 |
| `B-LOGIN-SIGNUP-REQ` | Sign-up: request | 1 | 0 |
| `B-LOGIN-SIGNUP-CODE` | Sign-up: code | 0 | 1 |
| `B-LOGIN-QR` | QR sign-in: scanner, camera permission, check | 3 | 0 |
| `B-LOGIN-CORE` | Custom Core URL | 0 | 1 |
| `B-LOGIN-EMB` | Embedded full-screen sign-in page | 2 | 0 |
| `B-DEVICE-LIMIT` | Device limit | 0 | 1 |
| `B-TERMS` | User agreement | 2 | 0 |
| `B-CONTACTS-AGREE` | Contacts consent | 1 | 0 |
| `B-PERMS` | Permissions, vendor hints and special permissions | 0 | 2 |
| `B-MAIN` | Main: bottom tab bar and tab app bar (status, avatar, bell, pickup badge) | 21 | 5 |
| `B-PICK` | Destination pick mode | 2 | 1 |
| `B-FAV` | Favorites | 11 | 1 |
| `B-RECENTS-LOG` | Recents (device call log) | 6 | 1 |
| `B-RECENTS-CDR` | Recents (server history) | 13 | 1 |
| `B-CONTACTS-TABS` | Contacts (tabbed) | 13 | 3 |
| `B-CONTACTS-UNIFIED` | Contacts (unified) | 12 | 0 |
| `B-KEYPAD` | Keypad | 8 | 0 |
| `B-CHATS` | Chats | 12 | 1 |
| `B-CHATS-UNSUPPORTED` | Chats (not supported) | 1 | 0 |
| `B-VM` | Voicemail | 5 | 5 |
| `B-CC` | Call center | 0 | 4 |
| `B-EMB-TAB` | Embedded page as a tab | 5 | 1 |
| `B-CONTACT` | Contact card | 9 | 1 |
| `B-NUMBER-LOG` | Calls with a number (device log, server history) | 3 | 0 |
| `B-CHAT-CONV` | Conversation: chat | 6 | 0 |
| `B-SMS-CONV` | Conversation: SMS | 0 | 2 |
| `B-CONV-INFO` | Conversation and group info | 4 | 0 |
| `B-NEW-CHAT` | New chat: contact, group members, group name | 5 | 0 |
| `B-NEW-SMS` | New SMS | 2 | 0 |
| `B-VM-MSG` | Voicemail message | 0 | 3 |
| `B-CALL-OUT` | Outgoing: connecting, ringing | 5 | 0 |
| `B-CALL-IN` | Incoming | 4 | 0 |
| `B-CALL-AUDIO` | Active audio call | 10 | 1 |
| `B-CALL-VIDEO` | Active video call (remote video, preview, Fit/Cover/Blur) | 6 | 2 |
| `B-CALL-HOLD` | On hold | 1 | 0 |
| `B-CALL-MULTI` | Several lines, incoming among several | 5 | 0 |
| `B-CALL-KEYPAD` | DTMF keypad | 1 | 0 |
| `B-CALL-TRANSFER` | Transfer menu | 3 | 0 |
| `B-CALL-AUDIODEV` | Audio device choice | 0 | 1 |
| `B-CALL-MINI` | Minimised call over a screen | 6 | 0 |
| `B-CALL-MORE` | More grid | 0 | 2 |
| `B-SETTINGS` | Settings list | 17 | 5 |
| `B-NOTIF` | System notifications | 4 | 0 |
| `B-UPDATE` | Update required | 1 | 0 |
| `B-TEARDOWN` | Signing out | 1 | 0 |
| `B-CONFIRM` | Confirmation dialogs | 2 | 0 |
| `B-ERROR` | Error snackbar and error details | 4 | 1 |
