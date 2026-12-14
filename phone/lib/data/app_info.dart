import 'dart:async';

import 'package:flutter/services.dart' as services;

import 'package:logging/logging.dart';
import 'package:pub_semver/pub_semver.dart';

import 'package:webtrit_phone/app/assets.gen.dart';
import 'package:webtrit_phone/common/common.dart';

final Logger _logger = Logger('AppInfo');

class AppInfo implements Disposable {
  static Future<AppInfo> init(AppIdProvider appIdProvider) async {
    final id = await appIdProvider.getId();

    final appVersion = await getAppVersion();
    return AppInfo._(appIdProvider, id, appVersion);
  }

  /// Parses the custom `app_version` field from the bundled pubspec.yaml as a
  /// semantic [Version]. This is the version shared across the whole codebase,
  /// NOT the platform build version (`PackageInfo.version`), which is derived
  /// from the standard pubspec `version:` (pinned to `0.0.0`) and differs per
  /// client build. A missing or unparseable value yields [Version.none]
  /// (`0.0.0`).
  static Future<Version> getAppVersion() async {
    try {
      return parseAppVersion(await services.rootBundle.loadString(Assets.pubspec));
    } catch (e) {
      _logger.warning(e);
      return Version.none;
    }
  }

  /// The `app_version` of [pubspec]: `1.22.0+1` of a release, or
  /// `1.23.0-canary.1` of a canary build of `master` ahead of `1.23.0`, which
  /// sorts below that release. [Version.none] when the key is absent.
  static Version parseAppVersion(String pubspec) {
    final regExp = RegExp(r'app_version:\s*(\d+\.\d+\.\d+(?:-canary\.\d+)?(?:\+\d+)?)');
    final raw = regExp.firstMatch(pubspec)?.group(1);
    return raw == null ? Version.none : Version.parse(raw);
  }

  AppInfo._(this.appInfo, this._identifier, this._appVersion) {
    _idChangeSubscription = appInfo.onIdChange.listen((String id) {
      _identifier = id;
    });
  }

  final AppIdProvider appInfo;

  late final StreamSubscription<String> _idChangeSubscription;

  String _identifier;

  final Version _appVersion;

  String get identifier => _identifier;

  Version get version => _appVersion;

  @override
  Future<void> dispose() async {
    await _idChangeSubscription.cancel();
    final appIdProvider = appInfo;
    if (appIdProvider case final Disposable disposable) {
      await disposable.dispose();
    }
  }
}
