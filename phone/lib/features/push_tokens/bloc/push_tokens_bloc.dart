import 'dart:async';
import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';

import 'package:api/api.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

part 'push_tokens_bloc.freezed.dart';

part 'push_tokens_event.dart';

part 'push_tokens_state.dart';

final _logger = Logger('PushTokensBloc');

// TODO: Refactor PushTokensBloc by extracting push token logic into dedicated services and repositories for better separation of concerns and testability.
class PushTokensBloc extends Bloc<PushTokensEvent, PushTokensState> implements PushRegistryDelegate {
  PushTokensBloc({
    required this.pushTokensRepository,
    required this.secureStorage,
    required this.appPreferences,
    this.firebaseMessaging,
    required this.callkeep,
    required this.pushEnvironment,
  }) : super(PushTokensState.initial()) {
    // The FCM token APIs (onTokenRefresh, getToken, deleteToken) are deprecated in
    // firebase_messaging 17 for register()/onRegistered, which give a Firebase Installation ID
    // instead of an FCM token; the push backend sends to FCM tokens, so the app keeps them.
    // ignore: deprecated_member_use
    _onTokenRefreshSubscription = firebaseMessaging?.onTokenRefresh.listen((fcmToken) {
      add(PushTokensEventInsertedOrUpdated(AppPushTokenType.fcm, fcmToken));
    });
    callkeep.setPushRegistryDelegate(this);

    on<PushTokensEventStarted>(_onStarted);
    on<PushTokensEventInsertedOrUpdated>(_onInsertedOrUpdated);
    on<PushTokensEventAvailabilityChecked>(_onAvailabilityChecked);
    on<PushTokensEventError>(_onError);
  }

  final PushTokensRepository pushTokensRepository;
  final SecureStorage secureStorage;
  final AppPreferences appPreferences;

  /// Null where there is no Firebase app (the web): no FCM token is then
  /// retrieved, refreshed or deleted.
  final FirebaseMessaging? firebaseMessaging;
  final Callkeep callkeep;
  final PushEnvironment pushEnvironment;

  late StreamSubscription? _onTokenRefreshSubscription;

  // TODO: Move to repository when repository is ready
  bool get _isSignedIn => secureStorage.readToken() != null;

  // Retry handler with exponential backoff to handle scenarios where Google or Apple services
  // throw exceptions, such as when there is no internet connection, or in cases where
  // services are disabled by the user (e.g., Google Play Services on Android).
  final _backoffRetries = BackoffRetries();

  /// Closes the bloc and releases push/FCM resources in a safe order.
  @override
  Future<void> close() async {
    try {
      callkeep.setPushRegistryDelegate(null);

      await _cancelInternalDisposables();
      await _deleteFcmTokenIfSignedOut();
    } finally {
      await super.close();
    }
  }

  Future<void> _cancelInternalDisposables() async {
    try {
      await _onTokenRefreshSubscription?.cancel();
    } catch (e, stackTrace) {
      _logger.warning('Failed to cancel token refresh subscription', e, stackTrace);
    }

    try {
      _backoffRetries.cancel();
    } catch (e, stackTrace) {
      _logger.warning('Failed to cancel backoff retries', e, stackTrace);
    }
  }

  Future<void> _deleteFcmTokenIfSignedOut() async {
    final firebaseMessaging = this.firebaseMessaging;
    if (firebaseMessaging == null) return;
    if (_isSignedIn) {
      _logger.finest('Skipping FCM token deletion because a user token is still present.');
      return;
    }

    try {
      // ignore: deprecated_member_use
      await firebaseMessaging.deleteToken();
      _logger.fine('FCM token deleted successfully.');
    } catch (e, stackTrace) {
      _logger.warning('Failed to delete FCM token', e, stackTrace);
    }
  }

  void _onStarted(PushTokensEvent event, Emitter<PushTokensState> emit) async {
    // dart:io's Platform throws on the web, where there is no push yet.
    if (kIsWeb) return;
    if (firebaseMessaging != null && (Platform.isAndroid || Platform.isIOS)) {
      unawaited(retrieveAndStoreFcmToken());
    }
    if (firebaseMessaging != null && Platform.isIOS) {
      unawaited(retrieveAndStoreApnsToken());
    }
  }

  // If PushSystemAvailability status is unknown then it will retry in case if google_api_availability package could not get status because of vendor.
  // In other statuses except of updating an success it will stop retrying.
  @visibleForTesting
  Future<void> retrieveAndStoreFcmToken() async {
    final vapidKey = EnvironmentConfig.FCM_VAPID_KEY;

    final initialStatus = await _checkAvailability();

    if (initialStatus.isTerminal) {
      _logger.warning('GMS status is terminal ($initialStatus). Aborting.');
      return;
    }

    final fcmToken = await _backoffRetries.execute<String?>(
      // ignore: deprecated_member_use
      (_) => firebaseMessaging!.getToken(vapidKey: vapidKey),
      shouldRetry: (e, attempt) async {
        _logger.warning('Attempt $attempt failed: $e');

        final retryStatus = await _checkAvailability();

        if (retryStatus.isTerminal) {
          _logger.warning('Stopping retries. GMS became terminal: $retryStatus');
          return false;
        }

        return true;
      },
    );

    if (fcmToken != null) {
      if (!isClosed) add(PushTokensEventInsertedOrUpdated(AppPushTokenType.fcm, fcmToken));
    } else {
      _logger.warning('FCM token retrieval completed without a token');
    }
  }

  @visibleForTesting
  Future<void> retrieveAndStoreApnsToken() async {
    final apnsToken = await _backoffRetries.execute<String?>(
      (attempt) => firebaseMessaging!.getAPNSToken(),
      shouldRetry: (e, attempt) {
        if (!isClosed) add(PushTokensEventError('Failed to retrieve APNS token: $e at attempt $attempt'));
        return true;
      },
    );

    if (apnsToken != null) {
      if (!isClosed) add(PushTokensEventInsertedOrUpdated(AppPushTokenType.apns, apnsToken));
    } else {
      _logger.warning('APNS token retrieval completed without a token');
    }
  }

  void _onInsertedOrUpdated(PushTokensEventInsertedOrUpdated event, Emitter<PushTokensState> emit) async {
    try {
      await _backoffRetries.execute<void>(
        (attempt) async {
          _logger.fine('_onInsertedOrUpdated attempt $attempt');
          await pushTokensRepository.insertOrUpdatePushToken(event.type, event.value);
        },
        shouldRetry: (e, attempt) {
          _logger.warning('Retrying insertOrUpdatePushToken due to: $e (attempt: $attempt)');
          return true;
        },
      );

      emit(state.copyWith(pushToken: event.value));

      if (event.type == AppPushTokenType.fcm) {
        await appPreferences.setFcmPushToken(event.value);
      }

      _logger.fine('Push token inserted or updated: ${event.type} ${event.value}');
    } catch (e, stackTrace) {
      _logger.warning('_onInsertedOrUpdated', e, stackTrace);
    }
  }

  /// Asks the push service of the device anew and records the answer in the
  /// state - the one place the rest of the app learns it from.
  ///
  /// The token is asked for once, at start, and that is given up on a service
  /// that cannot work. So when the service is found usable again here (the
  /// person installed, enabled or updated it) and no token is held, the token
  /// is asked for again rather than waiting for the next start of the app.
  Future<PushSystemAvailability> refreshAvailability() async {
    final wasUnavailable = state.isServiceUnavailable;
    final availability = await _checkAvailability();

    final recovered = wasUnavailable && !availability.isTerminal;
    // Only Android can recover: iOS never reports the service unusable, other platforms always do.
    if (recovered && !state.isRegistered && !isClosed && firebaseMessaging != null) {
      unawaited(retrieveAndStoreFcmToken());
    }
    return availability;
  }

  Future<PushSystemAvailability> _checkAvailability() async {
    final availability = await pushEnvironment.getAvailability();
    if (!isClosed) add(PushTokensEventAvailabilityChecked(availability));
    return availability;
  }

  void _onAvailabilityChecked(PushTokensEventAvailabilityChecked event, Emitter<PushTokensState> emit) {
    emit(state.copyWith(availability: event.availability));
  }

  void _onError(PushTokensEventError event, Emitter<PushTokensState> emit) async {
    // The failure replaces the token; what is known of the push service stays.
    emit(PushTokensState.uploadFailure(event.errorMessage).copyWith(availability: state.availability));
  }

  @override
  void didUpdatePushTokenForPushTypeVoIP(String? token) {
    if (token != null) {
      add(PushTokensEventInsertedOrUpdated(AppPushTokenType.apkvoip, token));
    } else {
      // TODO: null mean that the system invalidated the push token for VoIP type
    }
  }
}
