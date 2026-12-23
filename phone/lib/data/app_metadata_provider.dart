import 'package:device_profile/device_profile.dart' show userAgentToken;

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// Provides application metadata, including device information,
/// package details, and configuration labels.
abstract class AppMetadataProvider {
  /// Builds a map of labels containing diagnostic and environment information.
  ///
  /// These labels are typically used for logging or appending metadata
  /// to external requests.
  Map<String, String> get logLabels;

  /// Who the app acts as, as the remote log records name them: the signed-in user; null while nobody is signed in.
  ///
  /// Read from the stored session and the cached user info, so that a background isolate, which shares
  /// the storage and not the app's state, names the same user.
  RemoteLogIdentity? get logIdentity;

  /// Returns a formatted User-Agent string for HTTP requests and Presence.
  ///
  /// Format: `AppName/AppVersion (DeviceName; OSName: OSVersion)`. The device
  /// name is the one a person knows the device by, escaped for the header:
  /// `;` and parentheses replaced, anything outside ASCII percent-encoded.
  String get userAgent;

  /// Provides a summary of the application name, version, and build details.
  String get appInfo;

  /// Returns a concise description of the hardware model and operating system environment.
  String get deviceInfo;

  /// Generates a standardized prefix for filenames used in data exports or file sharing.
  ///
  /// Typically includes the app name, version, and device details to facilitate
  /// issue tracking when files are analyzed externally.
  ///
  /// Format: `AppName_AppVersion_Identifier_Model_StoreVersion_BuildNumber_OS_OSVersion`
  /// Note: Spaces in the metadata are replaced with underscores.
  String get exportFilenamePrefix;
}

class DefaultAppMetadataProvider implements AppMetadataProvider {
  static Future<AppMetadataProvider> init(
    PackageInfo packageInfo,
    DeviceInfo deviceInfo,
    AppInfo appInfo,
    SecureStorage secureStorage, {
    FeatureAccess? featureAccess,
    UserLocalDatasource? userLocalDatasource,
  }) async {
    return DefaultAppMetadataProvider._(
      packageInfo,
      deviceInfo,
      appInfo,
      secureStorage,
      featureAccess,
      userLocalDatasource,
    );
  }

  DefaultAppMetadataProvider._(
    this._packageInfo,
    this._deviceInfo,
    this._appInfo,
    this._secureStorage,
    this._featureAccess,
    this._userLocalDatasource,
  );

  final PackageInfo _packageInfo;
  final DeviceInfo _deviceInfo;
  final AppInfo _appInfo;
  final SecureStorage _secureStorage;
  final FeatureAccess? _featureAccess;
  final UserLocalDatasource? _userLocalDatasource;

  @override
  Map<String, String> get logLabels {
    final token = _secureStorage.readToken();
    final coreUrl = _secureStorage.readCoreUrl();
    final tenantId = _secureStorage.readTenantId();
    final urls = _featureAccess?.embeddedConfig.embeddedResources.map((e) => urlForLog('${e.uri}')).toList();

    return <String, String>{
      'app': _packageInfo.appName,
      'appVersion': _appInfo.version.toString(),
      'appSessionIdentifier': _appInfo.identifier,
      'storeVersion': _packageInfo.version,
      'packageName': _packageInfo.packageName,
      'buildNumber': _packageInfo.buildNumber,
      'manufacturer': _deviceInfo.manufacturer,
      'model': _deviceInfo.model,
      'os': _deviceInfo.systemName,
      'osVersion': _deviceInfo.systemVersion,
      'authorization': token != null ? 'authorized' : 'unauthorized',
      if (urls != null && urls.isNotEmpty) 'embeddedUrls': urls.join(', '),
      'coreUrl': ?coreUrl,
      'tenantId': ?tenantId,
    };
  }

  @override
  RemoteLogIdentity? get logIdentity {
    if (_secureStorage.readToken() == null) return null;
    return (
      userId: _secureStorage.readUserId() ?? '',
      tenantId: _secureStorage.readTenantId() ?? '',
      numbers: _userLocalDatasource?.getInfo()?.numbers,
    );
  }

  /// Builds the [userAgent] value without an instance, for the places that need
  /// it before the provider exists - the API client factory is created in
  /// `bootstrap` earlier than the provider.
  ///
  /// Kept as the single source of the format, so the `User-Agent` header the
  /// backend stores on a session matches the device name shown in presence.
  ///
  /// The device is named by [DeviceInfo.displayName], the platform model where
  /// there is none. The name is escaped here, not where it is read: a maker's
  /// name can hold the `;` and parentheses the `(Model; OS: version)` comment
  /// is parsed by, and a header value has to be ASCII.
  static String buildUserAgent(PackageInfo packageInfo, AppInfo appInfo, DeviceInfo deviceInfo) {
    final device = userAgentToken(deviceInfo.displayName ?? deviceInfo.model);
    return '${packageInfo.appName}/${appInfo.version} ($device; ${deviceInfo.systemName}: ${deviceInfo.systemVersion})';
  }

  @override
  String get userAgent => buildUserAgent(_packageInfo, _appInfo, _deviceInfo);

  @override
  String get appInfo {
    return '${_packageInfo.appName}/${_appInfo.version}(${_packageInfo.version}+${_packageInfo.buildNumber})';
  }

  @override
  String get deviceInfo {
    return '${_deviceInfo.model}; ${_deviceInfo.systemName}: ${_deviceInfo.systemVersion}';
  }

  @override
  String get exportFilenamePrefix {
    String sanitize(String input) => input.trim().replaceAll(RegExp(r'\s+'), '_');

    final parts = [
      _packageInfo.appName,
      _appInfo.version.toString(),
      _appInfo.identifier,
      _deviceInfo.model,
      _packageInfo.version,
      _packageInfo.buildNumber,
      _deviceInfo.systemName,
      _deviceInfo.systemVersion,
    ];

    return parts.where((part) => part.isNotEmpty).map(sanitize).join('_');
  }
}
