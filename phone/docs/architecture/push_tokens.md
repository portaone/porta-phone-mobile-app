# Push tokens

Who obtains this install's push tokens, who sends them to Core, and what a sign-out does to
them. Last reviewed: 2026-12-21.

## The tokens belong to the install

The app holds up to three push tokens: FCM (Android, and iOS for messages), APNs (iOS) and the
iOS VoIP token (`apkvoip`). Each is issued to the install by the system or by Firebase, not to an
account: one account signs out, the next one signs in on the same tokens, and Core stores a token
per session it was sent to.

So one object owns them for as long as the process lives: `PushTokensService`
(`lib/services/push_tokens/`). It is built by `bootstrap()` (`lib/bootstrap.dart`) with the
messaging client of the `FirebaseIntegration` (none without Firebase), shared with the tree like
every process-long dependency and released by the application. It alone:

- listens to `FirebaseMessaging.onTokenRefresh`;
- is the callkeep `PushRegistryDelegate`, so the VoIP token the system delivers at any time
  reaches it whether a session is signed in or not;
- asks Firebase for the FCM and APNs tokens, with backoff;
- asks the push service of the device whether it is usable (`PushEnvironment`).

`FirebaseMessaging` comes from the `FirebaseIntegration` bootstrap runs on, after it has set
Firebase up. A host running the app without Firebase (the configurator's preview, the web) gives
none, and `PushTokensService` then retrieves, refreshes and deletes no FCM token.

## A session borrows them

The main shell of a signed-in session calls `bind` with the way to its Core
(`PushTokensRepository.insertOrUpdatePushToken`, in `main_shell_services.dart`) and gets a
`PushTokenSession`; the shell's provider ends it when the shell goes. While bound:

- the FCM token (Android and iOS) and the APNs token (iOS) are asked for, as a new session always
  did;
- the VoIP token delivered before this session is sent at once; the FCM token is asked for again
  (`getToken` gives the token Firebase holds, also one refreshed while no session was bound);
- every token obtained or refreshed is sent, retried with backoff until it goes through.

Ending the session cancels its retries; an upload still in flight when it ends changes nothing
afterwards. Binding a new session lets the previous one go first, and ending a session that a
newer one replaced does nothing.

## The state the screens read

`PushTokensState` (`pushToken`, `errorMessage`, `availability`) describes the bound session's
registration: it starts empty at every `bind`, as it would for a session that has not registered
yet. It is read through the `PushTokensService` interface (`state`, `stream`,
`refreshAvailability`) by `SessionStatusCubit`, `DiagnosticCubit` and `PushDeliveryCubit`
([push-delivery-check.md](../features/push-delivery-check.md)).

`refreshAvailability` asks the push service again. A service that was unusable and is usable now,
with no token held, makes `PushTokensService` ask for the FCM token it gave up on at `bind`.

## Sign-out

When a session ends and no user token is left in the secure storage (a sign-out rather than a
remount of the same sign-in), the FCM token is deleted, so the next account gets a fresh one.
