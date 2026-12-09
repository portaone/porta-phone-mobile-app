# Embedded Resources Configuration

## Overview

This document describes how to integrate embedded web pages into the **PortaPhone** app. These
pages, rendered in a
`WebView`, can extend the application with client-specific features and are configured in
`app.embedded.config.json`.
They can be launched as a bottom menu tab, a settings item, the CRM button of the call screen,
or as part of a custom login flow.

## Table of Contents

- [Resource Definition](#resource-definition)
    - [Structure](#structure)
    - [Example](#example)
- [Data Injection (from App to Web)](#data-injection-from-app-to-web)
    - [JavaScript Hooks](#javascript-hooks)
    - [Injection Order & Timing](#injection-order--timing)
    - [Payload Injection](#payload-injection)
    - [MediaQuery Injection](#mediaquery-injection)
    - [Device & App Info Injection](#device--app-info-injection)
- [JavaScript Channels (from Web to App)](#javascript-channels-from-web-to-app)
    - [Console Log Capture Channel](#console-log-capture-channel)
    - [Reload Channel](#reload-channel)
    - [Former Names](#former-names)
- [Advanced Features](#advanced-features)
    - [Connectivity Recovery](#connectivity-recovery)
    - [Request Results](#request-results)
    - [External Navigation Protocol](#external-navigation-protocol)
- [Best Practices](#best-practices)

---

## Resource Definition

An embedded resource is defined by an object with a unique `id` and a `uri`. It can also include
configurations for data
payloads, connectivity, and native UI elements like the toolbar.

### Structure

| Key                       | Type            | Description                                                                                            |
|---------------------------|-----------------|--------------------------------------------------------------------------------------------------------|
| `id`                      | `string`        | A unique identifier for the resource.                                                                  |
| `uri`                     | `string`        | The URL of the web page to load. A resource opened by the call screen's CRM button may carry `{number}`, `{number_digits}` and `{direction}` (see [application_config.md](application_config.md#crm-button)). |
| `type`                    | `string?`       | Optional type specifier (e.g., `terms`).                                                               |
| `payload`                 | `List<string>?` | A list of data keys to be injected into the page (see [Payload Injection](#payload-injection)).        |
| `toolbar`                 | `object?`       | Configuration for the native toolbar displayed above the `WebView`. Whether a bottom menu tab shows its app bar is the tab's own `showAppBar` (see [application_config.md](application_config.md)), not this object. |
| `reconnectStrategy`       | `string?`       | The strategy for handling network interruptions (see [Connectivity Recovery](#connectivity-recovery)). |
| `resultStrategy`          | `string?`       | What the app does with the page when a request it posted ends without success (see [Request Results](#request-results)). |
| `enableConsoleLogCapture` | `bool?`         | If `true`, captures `console.*` messages from the web page.                                            |

### Example

The following demonstrates a list of `embeddedResources`, as it would appear in
`app.embedded.config.json`.

```json
{
  "embeddedResources": [
    {
      "id": "example_spa",
      "uri": "https://webtrit-app.web.app/example/example_embedded_spa.html",
      "enableConsoleLogCapture": true,
      "reconnectStrategy": "notifyOnly",
      "payload": [
        "coreToken",
        "userId"
      ]
    },
    {
      "id": "privacy-policy",
      "uri": "https://webtrit.com/legal/privacy-policy-for-webtrit-app/",
      "type": "terms",
      "toolbar": {
        "titleL10n": "settings_ListViewTileTitle_termsConditions"
      }
    }
  ]
}
```

---

## Data Injection (from App to Web)

The application can inject various types of data into a loaded web page, enabling the page to become
context-aware. This
is achieved by calling global JavaScript functions (hooks) on the `window` object.

### JavaScript Hooks

The web page must implement these global functions to receive data from the app.

| Function             | Payload Description                          |
|----------------------|----------------------------------------------|
| `onPayloadDataReady` | Business-level data like tokens and user ID. |
| `onMediaQueryReady`  | Device screen metrics and theme info.        |
| `onDeviceInfoReady`  | Application and device identification data.  |
| `onAppResult`    | The outcome of a request the page posted, when its resource has `resultStrategy: notify` (see [Request Results](#request-results)). |

### Injection Order & Timing

- The app injects data only after the page has loaded successfully, plus a short debounce (~500 ms).
  No data is injected if the page fails to load.
- Injections occur in a specific order:
    1. Console log wrapper (if enabled)
    2. MediaQuery data
    3. Device/App info
    4. Business payload

### Payload Injection

The `payload` field in the resource definition specifies which dynamic business data to inject.

**Supported values**:

- `userId`
- `coreToken`
- `externalPageToken`

If a requested value is unavailable (e.g., `externalPageToken`), the app will fetch it from the
server before loading the page.

**Hook & Example Payload:**

```javascript
function onPayloadDataReady(payload) {
  console.log('Business payload received:', payload);
}
```

```json
{
  "userId": "123",
  "coreToken": "xxxxx",
  "externalPageToken": {
    "accessToken": "xxxxx",
    "refreshToken": "xxxxx",
    "expiresAt": "2025-04-30T10:21:13.274710Z"
  }
}
```

### MediaQuery Injection

The app injects native context details, allowing the web page to adapt to the device's UI, such as
safe areas and the
system theme.

**Hook & Example Payload:**

```javascript
function onMediaQueryReady(payload) {
  document.body.style.paddingTop = `${payload.topSafeInset}px`;
  document.body.style.paddingBottom = `${payload.bottomSafeInset}px`;
}
```

```json
{
  "brightness": "dark",
  "devicePixelRatio": 2.75,
  "topSafeInset": 44,
  "bottomSafeInset": 34
}
```

### Device & App Info Injection

Injects high-level identifiers for the app and device.

**Hook & Example Payload:**

```javascript
function onDeviceInfoReady(payload) {
  console.log('Device info received:', payload);
}
```

```json
{
  "app": "PortaPhone",
  "appVersion": "1.8.0",
  "manufacturer": "Google",
  "model": "Pixel 7",
  "os": "Android",
  "osVersion": "14",
  "coreUrl": "https://core.example.com"
}
```

---

## JavaScript Channels (from Web to App)

JS channels allow the web page to send events to the native app via
`window.<ChannelName>.postMessage()`. The message
must be a JSON string with an `event` and an optional `data` field.

```json
{
  "event": "EVENT_NAME",
  "data": {}
}
```

### Console Log Capture Channel

- **Channel:** `AppConsoleLogChannel`
- **Enablement:** Set `enableConsoleLogCapture: true` in the resource definition.
- **Description:** Forwards `console.log/info/warn/error/debug` messages to the native logs. No
  changes are required on the web page; continue using `console` as usual.

### Reload Channel

- **Channel:** `AppPageReloadChannel`
- **Event:** `reload`
- **Description:** Allows the web page to request a native reload. The app debounces and rate-limits
  these requests.

**Example:**

```javascript
function requestNativeReload() {
  if (window.AppPageReloadChannel) {
    window.AppPageReloadChannel.postMessage(JSON.stringify({ event: 'reload' }));
  }
}
```

### Former Names

The channels and hooks were renamed so that a page names nothing but the app. The app still
takes the former names, so a page written with them keeps working unchanged:

| Name | Former name | What the app does with the former one |
|---|---|---|
| `AppLoginChannel` | `WebtritLoginChannel` | listens to it as well |
| `AppConsoleLogChannel` | `WebtritConsoleLogChannel` | listens to it as well |
| `AppPageReloadChannel` | `WebtritPageReloadChannel` | listens to it as well |
| `window.onAppResult` | `window.onWebTritResult` | calls it when the page does not define `onAppResult`, with the channel under its former name |
| `window.onAppReconnect` | `window.onWebTritReconnect` | calls it when the page does not define `onAppReconnect` |

App builds from before the rename know only the former names.

---

## Advanced Features

### Connectivity Recovery

The `reconnectStrategy` field in the resource definition controls how the `WebView` handles network
interruptions.

**Strategies:**

- `none`: Shows a fallback error screen.
- `notifyOnly`: (Default) Does not reload. Calls the `window.onAppReconnect()` JavaScript hook
  when connectivity is restored, allowing SPAs to handle reconnection internally.
- `softReload`: Retries `WebView.reload()`.
- `hardReload`: Reloads the original URI forcibly.

To set a strategy, add it to the resource definition:

```json
{
  "id": "example_spa",
  "uri": "...",
  "reconnectStrategy": "notifyOnly"
}
```

### Request Results

Some events a page posts on a channel are requests: the page puts itself into a waiting state - a
spinner, a disabled form - and the app does the work. When the request succeeds the app usually
leaves the page; when it ends without success the page cannot learn that by itself, so the app
brings it back as the resource's `resultStrategy` says. If a screen of the app opens over the page
for that outcome (a dialog, the device limit screen), the page is answered after the user leaves
that screen, so it is answered while it is in front of the user.

**Strategies:**

- `historyBack` (default, also for a value the app does not know): back in the page's own history,
  or a reload when it has none. A page that knows nothing of this setting keeps working. The
  reload has the caveat of `reload`.
- `notify`: calls `window.onAppResult(result)` and leaves the rest to the page - it keeps
  what the user typed. A page without that function gets `historyBack`.
- `restart`: loads the page again from its `uri`, with a fresh history.
- `reload`: reloads the current page. A single-page app that submits again when a step is shown
  (from `history.state`, which survives a reload) would post the same request again: use it only
  for pages without such a step.
- `none`: leaves the page as it is.

```json
{
  "id": "login_page",
  "uri": "...",
  "resultStrategy": "notify"
}
```

**The result** has the same shape for every request; `channel` and `event` name the request it
answers, and the `reason` values belong to that request's contract:

```javascript
window.onAppResult = function (result) {
  // { "channel": "AppLoginChannel", "event": "signup", "ok": false, "reason": "device_limit" }
  if (result.channel === "AppLoginChannel" && result.event === "signup") {
    setLoading(false); // clear the page's own waiting state, show a message, stay on the form
  }
};
```

A page should ignore a result for a `channel` and `event` it does not know, and treat an unknown
`reason` as a failure.

A request that ends within 5 seconds after the app moved the page for the one before it - a page
that posts again by itself as soon as it is shown - is not answered by moving the page again: the
page is left as it is, still waiting, instead of being reloaded for as long as the backend refuses.
Telling the page (`notify`) is not held back.

**Requests answered today:**

| Channel               | Event    | Reasons                                                                       | Contract                                                         |
|-----------------------|----------|-------------------------------------------------------------------------------|------------------------------------------------------------------|
| `AppLoginChannel` | `signup` | `device_limit`, `device_switch_limit`, `request_failed`, `unsupported_backend` | [Custom Login](custom_login.md#flutter-side-handling)            |

### External Navigation Protocol

To open a link in the system's external browser instead of within the `WebView`, use the `app://`
custom URL scheme.

- **In-WebView (Standard):** `<a href="https://webtrit.com">Home</a>`
- **External Browser:** `<a href="app://openInExternalBrowser?url=https://webtrit.com">Home</a>`

---

## Best Practices

- Always check that JS hooks and channels (`window.on...`, `window.App...Channel`) exist before
  using them.
- Send only valid JSON strings via channels.
- Use the `notifyOnly` reconnect strategy for Single-Page Applications (SPAs) to manage reconnection
  state internally.
- Avoid spamming the `AppPageReloadChannel`, as requests are rate-limited.
