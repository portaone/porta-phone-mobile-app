import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:firebase_analytics/firebase_analytics.dart';

/// What the app reports to analytics: the screens it shows, through the
/// navigator observer, and the events it counts.
abstract interface class AppAnalyticsRepository {
  NavigatorObserver createObserver();

  /// Counts one occurrence of [name]. Never throws and never waits: a count
  /// that could not be recorded must not disturb what was being counted.
  void logEvent(String name, {Map<String, Object> parameters});
}

/// Firebase Analytics-backed implementation.
class FirebaseAppAnalyticsRepository implements AppAnalyticsRepository {
  FirebaseAppAnalyticsRepository({FirebaseAnalytics? instance}) : _instance = instance ?? FirebaseAnalytics.instance;

  final FirebaseAnalytics _instance;

  @override
  NavigatorObserver createObserver() {
    return FirebaseAnalyticsObserver(
      analytics: _instance,
      nameExtractor: (settings) {
        final routeSettingsName = settings.name;
        if (routeSettingsName == null) {
          return null;
        } else {
          final routeSettingsArguments = settings.arguments;
          if (routeSettingsArguments is! Map<String, dynamic>) {
            return routeSettingsName;
          } else {
            return Uri.parse(routeSettingsName).replace(queryParameters: routeSettingsArguments).toString();
          }
        }
      },
    );
  }

  @override
  void logEvent(String name, {Map<String, Object> parameters = const {}}) {
    try {
      unawaited(_instance.logEvent(name: name, parameters: parameters).catchError((Object _) {}));
    } catch (_) {
      // Ignored, see the interface.
    }
  }
}

/// No-op implementation for builds that run without Firebase (e.g. embedded in a
/// host that owns the default Firebase app). Attaches a plain observer that
/// records nothing, so consumers need no Firebase-aware branching.
class NoopAppAnalyticsRepository implements AppAnalyticsRepository {
  const NoopAppAnalyticsRepository();

  @override
  NavigatorObserver createObserver() => NavigatorObserver();

  @override
  void logEvent(String name, {Map<String, Object> parameters = const {}}) {}
}
