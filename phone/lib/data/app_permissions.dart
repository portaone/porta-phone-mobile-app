import 'package:flutter/foundation.dart';

import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

export 'package:permission_handler/permission_handler.dart' show Permission, PermissionStatus;

typedef ExcludePermissions = List<Permission> Function();

final _logger = Logger('AppPermissions');

class AppPermissions {
  /// The list of all possible permissions that the app may request.
  ///
  /// None of them is required to open the app: each is asked for once on the way in from a
  /// sign-in, and a missing one is reported where it is used.
  static const _fullPermissions = [Permission.microphone, Permission.camera, Permission.contacts];

  /// Permissions supported by permission_handler's web implementation. Requesting
  /// or querying any other permission on web throws UnsupportedError, so on web
  /// the requested set is restricted to these. (contacts are not available on
  /// web; camera + microphone cover the call use case.)
  static const _webSupportedPermissions = [Permission.microphone, Permission.camera];

  /// A list of special permissions the app may ask for, handled via `webtrit_callkeep`.
  ///
  /// Being on this list only means the app explains the permission and offers a way
  /// to grant it - none of them keeps the user out of the app.
  static const _specialPermissions = [CallkeepSpecialPermissions.fullScreenIntent];

  /// [CallkeepPermission.readPhoneState] and [CallkeepPermission.readPhoneNumbers]
  /// are included here to verify if the user has granted the necessary access for:
  ///
  /// **READ_PHONE_STATE:** Essential for the successful registration of the
  ///     `PhoneAccount` with the Android Telecom framework, and to monitor the
  ///     telephony state of the device (e.g., detecting if a native call is
  ///     already ongoing).
  ///
  /// **READ_PHONE_NUMBERS:** Required for accessing sensitive telephony
  ///     information, such as phone numbers associated with the SIM/device,
  ///     which may be implicitly needed by the Android system (TelecomManager)
  ///     when retrieving detailed `PhoneAccount` properties or running specific
  ///     diagnostics, particularly on API 26 (Oreo) and higher.
  ///
  static const _callkeepDiagnosticPermissions = [
    CallkeepPermission.readPhoneState,
    CallkeepPermission.readPhoneNumbers,
  ];

  /// The time-to-live for the permissions cache.
  static const _cacheTTL = Duration(seconds: 1);

  static Future<AppPermissions> init(ExcludePermissions excludePermissions) async {
    return AppPermissions._(excludePermissions, WebtritCallkeepPermissions());
  }

  AppPermissions._(this._excludePermissions, this._webtritCallkeepPermissions) {
    _permissionsCache = ExpiringCache(ttl: _cacheTTL, compute: _computePermissions);
  }

  /// Whether [permission] can be queried or requested on the current platform.
  /// On web, permission_handler only implements [_webSupportedPermissions];
  /// querying or requesting anything else throws UnsupportedError.
  static bool _isPermissionSupported(Permission permission) => !kIsWeb || _webSupportedPermissions.contains(permission);

  /// The non-excluded permissions to request. On web, permissions the platform
  /// cannot handle are dropped - otherwise request()/status throw UnsupportedError.
  List<Permission> _computePermissions() {
    final excluded = _excludePermissions();
    return _fullPermissions.where((p) => !excluded.contains(p)).where(_isPermissionSupported).toList();
  }

  /// Manages permissions related to `webtrit_callkeep` plugin.
  final WebtritCallkeepPermissions _webtritCallkeepPermissions;

  /// A function that returns a list of permissions to be excluded from the [_fullPermissions].
  final ExcludePermissions _excludePermissions;

  /// A cache for permissions with TTL-based expiration.
  late final ExpiringCache<List<Permission>> _permissionsCache;

  /// The list of permissions that the app may request, excluding those specified by [_excludePermissions].
  List<Permission> get permissions => _permissionsCache.value;

  /// Whether the system may still ask for a permission the app asks for ([permissions]).
  ///
  /// Decides whether the permissions screen is shown after a sign-in. Only a permission that
  /// reads denied counts: granted and limited (a selection of contacts) are answers, and a
  /// permanent refusal or a restriction is not asked about again. On Android a permanent
  /// refusal still reads denied (only a request can tell), so there the screen comes once
  /// per sign-in.
  ///
  /// Special permissions are deliberately not part of this: they change how a call is
  /// presented, not whether the app works.
  Future<bool> get anyNotGranted async {
    for (final permission in permissions) {
      if ((await permission.status).isDenied) return true;
    }
    return false;
  }

  /// Checks the status of all [_specialPermissions].
  Future<Map<CallkeepSpecialPermissions, CallkeepSpecialPermissionStatus>> getSpecialPermissionStatuses() async {
    const targetPermissions = _specialPermissions;

    if (targetPermissions.isEmpty) return {};

    final entries = await Future.wait(
      targetPermissions.map((permission) async {
        final status = await permission.status();
        return MapEntry(permission, status);
      }),
    );

    return Map.fromEntries(entries);
  }

  /// Checks the status of every non-excluded permission (the filtered list from [_fullPermissions]).
  Future<Map<Permission, PermissionStatus>> getPermissionStatuses() async {
    final targetPermissions = permissions;

    if (targetPermissions.isEmpty) return {};

    final entries = await Future.wait(
      targetPermissions.map((permission) async {
        final status = await permission.status;
        return MapEntry(permission, status);
      }),
    );

    return Map.fromEntries(entries);
  }

  /// Requests permissions and returns a map of permissions to their statuses.
  ///
  /// Every permission the app asks for, one prompt after another: for the way
  /// in from a sign-in and for a call. What needs one of them alone asks for
  /// that one ([requestMicrophonePermission], [requestCameraPermission]), or
  /// the user who pressed "record a voice message" is asked about the camera.
  Future<Map<Permission, PermissionStatus>> request() async {
    final permissionStatuses = await permissions.request();
    _logger.info('Requested permissions statuses: $permissionStatuses');

    return permissionStatuses;
  }

  /// Requests specific permissions via the native plugin required for generating diagnostic logs.
  ///
  /// This triggers the native implementation to ask for `READ_PHONE_STATE` / `READ_PHONE_NUMBERS`
  /// without triggering the broader `CALL_PHONE` permission request flow.
  ///
  /// Returns a Map of the requested permissions and their results (Granted/Denied).
  Future<Map<CallkeepPermission, CallkeepSpecialPermissionStatus>> requestDiagnosticsPermissions() async {
    _logger.info('Checking diagnostics permission statuses via native bridge');
    try {
      final results = await _webtritCallkeepPermissions.requestPermissions(_callkeepDiagnosticPermissions);
      _logger.info('Diagnostics permissions results: $results');
      return results;
    } catch (e, s) {
      _logger.severe('Failed to check diagnostics permission statuses', e, s);
      return {};
    }
  }

  Future<Map<CallkeepPermission, CallkeepSpecialPermissionStatus>> getDiagnosticPermissionStatuses() async {
    _logger.info('Requesting diagnostics permission statuses via native bridge');
    try {
      final results = await _webtritCallkeepPermissions.checkPermissionsStatus(_callkeepDiagnosticPermissions);
      _logger.info('Diagnostics permissions results: $results');
      return results;
    } catch (e, s) {
      _logger.severe('Failed to request diagnostics permissions', e, s);
      return {};
    }
  }

  /// Opens the app settings page.
  Future<void> toAppSettings() => openAppSettings();

  /// Status of the permission that lets an incoming call take over the lock screen.
  /// Reports granted where it does not apply (Android below 14, iOS, web).
  Future<CallkeepSpecialPermissionStatus> fullScreenIntentStatus() =>
      _webtritCallkeepPermissions.getFullScreenIntentPermissionStatus();

  /// Status of the OEM "display pop-up windows while running in background"
  /// capability (MIUI/HyperOS), which gates showing the incoming-call UI over
  /// the lock screen. Reports granted where the capability does not apply.
  Future<CallkeepSpecialPermissionStatus> backgroundActivityStartStatus() =>
      _webtritCallkeepPermissions.getBackgroundActivityStartPermissionStatus();

  /// Opens the OEM permissions screen hosting the "display pop-up windows while
  /// running in background" toggle (falls back to app settings natively).
  Future<void> toBackgroundActivityStartSettings() => _webtritCallkeepPermissions.openBackgroundActivityStartSettings();

  /// Status of the OEM "show on lock screen" capability (MIUI/HyperOS), which
  /// gates showing the incoming-call UI over the lock screen. Reports granted
  /// where the capability does not apply.
  Future<CallkeepSpecialPermissionStatus> showOnLockscreenStatus() =>
      _webtritCallkeepPermissions.getShowWhenLockedPermissionStatus();

  /// Opens the OEM permissions screen hosting the "show on lock screen"
  /// toggle (falls back to app settings natively).
  Future<void> toShowOnLockscreenSettings() => _webtritCallkeepPermissions.openShowWhenLockedSettings();

  /// Attempts to open the settings screen for the given special permission.
  ///
  /// If the specific permission screen (e.g., full screen intent) is not supported
  /// on the current Android version or fails to open, it falls back to opening
  /// the general app settings screen instead. This is useful for permissions that
  /// are typically located outside the standard app settings.
  Future<void> toSpecialPermissionsSetting(CallkeepSpecialPermissions permission) async {
    try {
      switch (permission) {
        case CallkeepSpecialPermissions.fullScreenIntent:
          await _webtritCallkeepPermissions.openFullScreenIntentSettings();
        // Not reached via the current flow (backgroundActivityStart is not in
        // _specialPermissions); the live trigger is toBackgroundActivityStartSettings().
        case CallkeepSpecialPermissions.backgroundActivityStart:
          await _webtritCallkeepPermissions.openBackgroundActivityStartSettings();
      }
    } catch (e) {
      await _webtritCallkeepPermissions.openSettings();
    }
  }

  Future<bool> isPermissionGranted(Permission permission) async {
    final status = await permission.status;
    return status.isGranted;
  }

  /// How much of the address book the app may read right now.
  ///
  /// A selection is access, not a refusal: reading succeeds and returns the
  /// picked contacts, so it must not be folded into [ContactsAccess.none].
  Future<ContactsAccess> contactsAccess() async {
    if (!_isPermissionSupported(Permission.contacts)) return ContactsAccess.none;
    return switch (await Permission.contacts.status) {
      PermissionStatus.granted => ContactsAccess.all,
      PermissionStatus.limited => ContactsAccess.selected,
      _ => ContactsAccess.none,
    };
  }

  /// Full camera permission status (unlike the boolean helpers, callers need
  /// to distinguish a permanent denial to offer the settings screen instead
  /// of a pointless request).
  Future<PermissionStatus> getCameraPermissionStatus() async {
    if (!_isPermissionSupported(Permission.camera)) return PermissionStatus.denied;
    return Permission.camera.status;
  }

  /// Asks for the microphone alone and answers what the user said; one who
  /// allowed it before is not asked again.
  Future<PermissionStatus> requestMicrophonePermission() async {
    if (!_isPermissionSupported(Permission.microphone)) return PermissionStatus.denied;
    final status = await Permission.microphone.request();
    _logger.info('Microphone permission request result: $status');
    return status;
  }

  Future<PermissionStatus> requestCameraPermission() async {
    if (!_isPermissionSupported(Permission.camera)) return PermissionStatus.denied;
    final status = await Permission.camera.request();
    _logger.info('Camera permission request result: $status');
    return status;
  }
}
