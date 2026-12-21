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
  reaches it whether a session is signed in or not; a null token (the system invalidated it, as
  callkeep's tearDown does at every sign-out) makes it forget the held one;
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
- every token obtained or refreshed is sent, retried with backoff until it goes through; a value
  the session has already sent (or is sending) is not sent again - Firebase announces a new token
  through `onTokenRefresh` right after `getToken` handed it out.

Ending the session cancels its retries; an upload still in flight when it ends changes nothing
afterwards. Binding a new session lets the previous one go first, and ending a session that a
newer one replaced does nothing.

## The state the screens read

`PushTokensState` (`pushToken`, `errorMessage`, `availability`) describes the bound session's
registration: it starts empty at every `bind`, as it would for a session that has not registered
yet. It is read through the `PushTokensService` interface (`state`, `stream`,
`refreshAvailability`) by `SessionStatusCubit`, `DiagnosticCubit` and `PushDeliveryCubit`
([push-delivery-check.md](../features/push-delivery-check.md)).

The About screen shows the FCM token `PushTokensService` holds (`fcmToken`): the token last
obtained, none after a sign-out deleted it. No copy of it is kept in the preferences.

`refreshAvailability` asks the push service again. A service that was unusable and is usable now,
with no token held, makes `PushTokensService` ask for the FCM token it gave up on at `bind`.

## Sign-out

When the account signs out, `AppBloc`'s cleanup calls `PushTokensService.deleteFcmToken` and waits
for it, at most 5 s, before the app shows itself signed out. Firebase then issues a new token, so
the account that signs in next gets a token of its own. Ending a session deletes nothing: a remount
of the same sign-in ([session_remount.md](session_remount.md)) keeps its token.

The FCM calls go one at a time. A session bound while the deletion runs - a relogin, an
auto-provisioning link - asks for its token only after Firebase has answered the deletion, so it
registers the new token, not the one being deleted. Before this order was kept, the closing
session's deletion and the new session's `getToken` ran side by side: `getToken` answered with
the cached old token, the new session sent it to Core, the deletion then made it invalid, and
Core's pushes to that session failed as `unregistered` - a killed app did not ring.

A token the ended session asked for and got only after the sign-out is sent nowhere: that session's
binding is over, and the next session asks Firebase itself. If Firebase does not answer the deletion
within the 5 s (offline), the sign-out goes on; the deletion still holds the queue, so a session
bound meanwhile waits for it the same way.
