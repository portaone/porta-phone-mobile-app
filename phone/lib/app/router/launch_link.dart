import 'package:flutter/widgets.dart';

/// Keeps a link the platform hands over before the app's router exists.
///
/// The platform delivers a link either as the initial route the engine starts
/// with, which the router reads when it is built, or as a pushed route
/// information, which only a router that is already listening receives. Android
/// pushes it when it restores a task whose process was killed: the activity is
/// recreated with the intent that first opened it, and the link comes in
/// `onNewIntent` while the app is still in its bootstrap. Nothing listens then,
/// and the link is gone.
///
/// Installed first thing in `main`, before the bootstrap, it keeps the last such
/// link; the app hands it to its router as the route to open first.
class LaunchLink with WidgetsBindingObserver {
  LaunchLink._();

  /// Starts listening on the binding, which must be initialized.
  factory LaunchLink.install() {
    final launchLink = LaunchLink._();
    WidgetsBinding.instance.addObserver(launchLink);
    return launchLink;
  }

  RouteInformation? _pushed;

  /// The link pushed so far, if any; stops listening, since from now on the
  /// router receives what the platform pushes.
  RouteInformation? take() {
    WidgetsBinding.instance.removeObserver(this);
    final pushed = _pushed;
    _pushed = null;
    return pushed;
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    _pushed = routeInformation;
    // Not claimed: a router that already listens gets the link as well.
    return false;
  }
}
