import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:logging/logging.dart';

import 'package:api/api.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/utils/utils.dart';

import 'push_tokens_state.dart';

final _logger = Logger('PushTokensService');

/// Sends one push token of this install to the Core of the signed-in session.
typedef PushTokenUpload = Future<void> Function(AppPushTokenType type, String value);

/// The one owner of this install's push tokens - FCM, APNs and the iOS VoIP
/// token - for as long as the process lives.
///
/// The tokens belong to the install, not to a session: one account signs out,
/// the next one signs in on the same tokens. So they are obtained, refreshed
/// and deleted here, and a session only borrows them: the main shell of a
/// signed-in session calls [bind] with the way to its Core, and ends the
/// [PushTokenSession] it got when it goes. While bound, every token obtained
/// or refreshed is sent to that Core; while unbound, a token that arrives is
/// kept for the next session.
///
/// [state] describes the bound session's registration: it starts empty at
/// every [bind], as it would for a session that has not registered yet.
abstract interface class PushTokensService implements Disposable {
  /// What is known now.
  PushTokensState get state;

  /// Every change of [state].
  Stream<PushTokensState> get stream;

  /// The FCM token of this install as last obtained; null before the first
  /// session asked for it and after a sign-out deleted it.
  String? get fcmToken;

  /// Lends the tokens to a signed-in session: every token known or obtained
  /// from now on goes to [upload], until the returned session is ended. A
  /// session bound before is let go first.
  PushTokenSession bind(PushTokenUpload upload);

  /// Asks the push service of the device anew and records the answer in [state].
  Future<PushSystemAvailability> refreshAvailability();

  /// The signed-in account is gone: the FCM token is deleted, so the account
  /// that signs in next gets a token of its own rather than one the server of
  /// the previous account still sends to.
  ///
  /// A session bound while this runs asks for its token only after the
  /// deletion. Completes when Firebase has answered; nothing is done when no
  /// session was ever bound in this process.
  Future<void> deleteFcmToken();
}

/// [PushTokensService] on Firebase (the FCM and APNs tokens) and callkeep
/// (the iOS VoIP token).
class PushTokensServiceImpl implements PushTokensService, PushRegistryDelegate {
  PushTokensServiceImpl({required this.callkeep, required this.pushEnvironment, FirebaseMessaging? firebaseMessaging})
    : _messaging = firebaseMessaging;

  final Callkeep callkeep;
  final PushEnvironment pushEnvironment;

  /// Null where the app runs without Firebase (the web, a host's preview): no
  /// FCM token is then retrieved, refreshed or deleted.
  final FirebaseMessaging? _messaging;

  final _changes = StreamController<PushTokensState>.broadcast();

  /// The tokens known now, by type; each sent to every session that binds.
  final _tokens = <AppPushTokenType, String>{};

  PushTokensState _state = PushTokensState.initial();

  /// The FCM token calls in order: a token asked for while the previous one is
  /// being deleted waits for the deletion, so it is a new token, not the deleted one.
  Future<void> _fcmQueue = Future<void>.value();

  StreamSubscription<String>? _onTokenRefreshSubscription;
  _Binding? _binding;
  bool _started = false;
  bool _disposed = false;

  @override
  PushTokensState get state => _state;

  @override
  Stream<PushTokensState> get stream => _changes.stream;

  @override
  String? get fcmToken => _tokens[AppPushTokenType.fcm];

  @override
  PushTokenSession bind(PushTokenUpload upload) {
    final previous = _binding;
    if (previous != null) _endBinding(previous);

    final binding = _Binding(upload);
    final session = PushTokenSession._(() => _unbind(binding));
    if (_disposed) return session;
    _start();
    _binding = binding;
    _emit(PushTokensState.initial());

    // No push on the web yet.
    if (kIsWeb) return session;
    final platform = defaultTargetPlatform;
    if (_messaging != null && (platform == TargetPlatform.android || platform == TargetPlatform.iOS)) {
      unawaited(_guarded('FCM token', () => _retrieveFcmToken(binding)));
    }
    if (_messaging != null && platform == TargetPlatform.iOS) {
      unawaited(_guarded('APNS token', () => _retrieveApnsToken(binding)));
    }
    // The VoIP token comes from the system when the call plugin sets up, which
    // may be before this session bound.
    final voip = _tokens[AppPushTokenType.apkvoip];
    if (voip != null) unawaited(_upload(binding, AppPushTokenType.apkvoip, voip));
    return session;
  }

  @override
  Future<PushSystemAvailability> refreshAvailability() async {
    final binding = _binding;
    final wasUnavailable = _state.isServiceUnavailable;
    final availability = await _checkAvailability(binding);

    // The token is asked for once, at bind, and that is given up on a service
    // that cannot work. So when the service is found usable again here (the
    // person installed, enabled or updated it) and no token is held, the token
    // is asked for again rather than waiting for the next session.
    // Only Android can recover: iOS never reports the service unusable, other platforms always do.
    final recovered = wasUnavailable && !availability.isTerminal;
    if (recovered && !_state.isRegistered && binding != null && binding.active && _messaging != null) {
      unawaited(_guarded('FCM token', () => _retrieveFcmToken(binding)));
    }
    return availability;
  }

  @override
  Future<void> deleteFcmToken() async {
    if (!_started || _disposed) return;
    final firebaseMessaging = _messaging;
    if (firebaseMessaging == null) return;
    _tokens.remove(AppPushTokenType.fcm);
    await _serialFcm(() async {
      try {
        // ignore: deprecated_member_use
        await firebaseMessaging.deleteToken();
        _logger.fine('FCM token deleted successfully.');
      } catch (e, stackTrace) {
        _logger.warning('Failed to delete FCM token', e, stackTrace);
      }
    });
  }

  @override
  void didUpdatePushTokenForPushTypeVoIP(String? token) {
    if (token == null) {
      // The system invalidated the VoIP token (callkeep's tearDown does it at
      // every sign-out): it is not kept for the next session, which gets the
      // token the system delivers again when callkeep sets up.
      _tokens.remove(AppPushTokenType.apkvoip);
      return;
    }
    _tokens[AppPushTokenType.apkvoip] = token;
    final binding = _binding;
    if (binding != null) unawaited(_upload(binding, AppPushTokenType.apkvoip, token));
  }

  /// Releases what the first [bind] took; the application calls it once, at the end.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final binding = _binding;
    if (binding != null) _endBinding(binding);
    _binding = null;
    if (_started) callkeep.setPushRegistryDelegate(null);
    try {
      await _onTokenRefreshSubscription?.cancel();
    } catch (e, stackTrace) {
      _logger.warning('Failed to cancel token refresh subscription', e, stackTrace);
    }
    await _changes.close();
  }

  /// Starts listening for token changes, at the first [bind].
  void _start() {
    if (_started) return;
    _started = true;
    // The FCM token APIs (onTokenRefresh, getToken, deleteToken) are deprecated in
    // firebase_messaging 17 for register()/onRegistered, which give a Firebase Installation ID
    // instead of an FCM token; the push backend sends to FCM tokens, so the app keeps them.
    // ignore: deprecated_member_use
    _onTokenRefreshSubscription = _messaging?.onTokenRefresh.listen(_onTokenRefreshed);
    callkeep.setPushRegistryDelegate(this);
  }

  /// The bound session is over: nothing more is sent to its Core.
  Future<void> _unbind(_Binding binding) async {
    if (!identical(_binding, binding)) return;
    _endBinding(binding);
    _binding = null;
    _emit(PushTokensState.initial());
  }

  void _endBinding(_Binding binding) {
    binding.active = false;
    try {
      binding.retries.cancel();
    } catch (e, stackTrace) {
      _logger.warning('Failed to cancel backoff retries', e, stackTrace);
    }
  }

  void _onTokenRefreshed(String fcmToken) {
    _tokens[AppPushTokenType.fcm] = fcmToken;
    final binding = _binding;
    if (binding != null) unawaited(_upload(binding, AppPushTokenType.fcm, fcmToken));
  }

  // If PushSystemAvailability status is unknown then it will retry in case if google_api_availability package could not get status because of vendor.
  // In other statuses except of updating an success it will stop retrying.
  Future<void> _retrieveFcmToken(_Binding binding) async {
    final vapidKey = EnvironmentConfig.FCM_VAPID_KEY;

    final initialStatus = await _checkAvailability(binding);

    if (initialStatus.isTerminal) {
      _logger.warning('GMS status is terminal ($initialStatus). Aborting.');
      return;
    }

    final fcmToken = await binding.retries.execute<String?>(
      // ignore: deprecated_member_use
      (_) => _serialFcm(() => _messaging!.getToken(vapidKey: vapidKey)),
      shouldRetry: (e, attempt) async {
        _logger.warning('Attempt $attempt failed: $e');

        final retryStatus = await _checkAvailability(binding);

        if (retryStatus.isTerminal) {
          _logger.warning('Stopping retries. GMS became terminal: $retryStatus');
          return false;
        }

        return true;
      },
    );

    if (fcmToken != null) {
      _tokens[AppPushTokenType.fcm] = fcmToken;
      await _upload(binding, AppPushTokenType.fcm, fcmToken);
    } else {
      _logger.warning('FCM token retrieval completed without a token');
    }
  }

  Future<void> _retrieveApnsToken(_Binding binding) async {
    final apnsToken = await binding.retries.execute<String?>(
      (attempt) => _messaging!.getAPNSToken(),
      shouldRetry: (e, attempt) {
        _onError(binding, 'Failed to retrieve APNS token: $e at attempt $attempt');
        return true;
      },
    );

    if (apnsToken != null) {
      _tokens[AppPushTokenType.apns] = apnsToken;
      await _upload(binding, AppPushTokenType.apns, apnsToken);
    } else {
      _logger.warning('APNS token retrieval completed without a token');
    }
  }

  Future<void> _upload(_Binding binding, AppPushTokenType type, String value) async {
    if (!binding.active) return;
    // A new FCM token comes twice - from getToken and from the onTokenRefresh
    // that follows it - and Core needs it once per session.
    if (binding.sent[type] == value) return;
    binding.sent[type] = value;
    try {
      await binding.retries.execute<void>(
        (attempt) async {
          _logger.fine('upload attempt $attempt');
          await binding.upload(type, value);
        },
        shouldRetry: (e, attempt) {
          _logger.warning('Retrying the upload of the push token due to: $e (attempt: $attempt)');
          return true;
        },
      );
      if (!binding.active) return;

      _emit(_state.copyWith(pushToken: value));

      _logger.fine('Push token inserted or updated: $type $value');
    } catch (e, stackTrace) {
      if (binding.sent[type] == value) binding.sent.remove(type);
      _logger.warning('_upload', e, stackTrace);
    }
  }

  Future<PushSystemAvailability> _checkAvailability(_Binding? binding) async {
    final availability = await pushEnvironment.getAvailability();
    if (binding != null && binding.active) _emit(_state.copyWith(availability: availability));
    return availability;
  }

  void _onError(_Binding binding, String errorMessage) {
    if (!binding.active) return;
    // The failure replaces the token; what is known of the push service stays.
    _emit(PushTokensState.uploadFailure(errorMessage).copyWith(availability: _state.availability));
  }

  void _emit(PushTokensState next) {
    if (_disposed || next == _state) return;
    _state = next;
    _changes.add(next);
  }

  Future<T> _serialFcm<T>(Future<T> Function() call) async {
    final previous = _fcmQueue;
    final done = Completer<void>();
    _fcmQueue = done.future;
    try {
      await previous;
      return await call();
    } finally {
      done.complete();
    }
  }

  /// Runs a task nobody awaits. Its failure (Firebase refusing the token once
  /// the push service turned unusable, the availability check throwing) is
  /// logged and recorded as a non-fatal error; the PushTokensBloc this replaced
  /// left it to the zone's handler, which reached Crashlytics that way.
  Future<void> _guarded(String what, Future<void> Function() task) async {
    try {
      await task();
    } catch (e, stackTrace) {
      _logger.warning('Failed to retrieve the $what', e, stackTrace);
      unawaited(CrashlyticsUtils.recordError(e, stack: stackTrace, reason: 'PushTokensService: $what'));
    }
  }
}

/// One session's loan of the tokens.
class _Binding {
  _Binding(this.upload);

  final PushTokenUpload upload;

  /// Retries with exponential backoff to handle scenarios where Google or Apple
  /// services throw exceptions, such as when there is no internet connection, or
  /// in cases where services are disabled by the user (e.g., Google Play Services
  /// on Android). Cancelled when the session lets the tokens go.
  final BackoffRetries retries = BackoffRetries();

  /// The token of each type sent to this session's Core, or being sent.
  final sent = <AppPushTokenType, String>{};

  bool active = true;
}

/// A session's hold on the push tokens, from [PushTokensService.bind] until [end].
class PushTokenSession {
  PushTokenSession._(this._end);

  final Future<void> Function() _end;

  /// Lets the tokens go: nothing more is sent to this session's Core. Ending a
  /// session another one has replaced does nothing.
  Future<void> end() => _end();
}
