import 'dart:async';

import 'package:material_ui/material_ui.dart' hide Notification;

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'app_router.dart';

final _logger = Logger('AppShell');

@RoutePage()
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  /// Map scopes to their associated routes.
  ///
  /// Named by the router of a stack rather than by the screen at its root: a
  /// scope is "the person is somewhere in here", and a sub-screen is still in
  /// here. Settings used to be named by its own first screen, so every
  /// notification raised from a screen it leads to - voicemail, network,
  /// diagnostics - was judged out of scope and dropped without a word.
  static const Map<NotificationScope, List<String>> _scopeRoutes = {
    // The watch's text page lies over every other route, so whatever opened it
    // stops counting as active while the person is reading.
    NotificationScope.login: [LoginRouterPageRoute.name, WatchTextScreenPageRoute.name],
    // A conversation is opened over the main screen, beside it in the stack,
    // and has its own things to say: a file that was not taken, a mute that
    // did not go through.
    NotificationScope.main: [
      MainScreenPageRoute.name,
      SettingsRouterPageRoute.name,
      ChatConversationScreenPageRoute.name,
      SmsConversationScreenPageRoute.name,
      GroupMmsConversationScreenPageRoute.name,
      WatchTextScreenPageRoute.name,
    ],
    NotificationScope.call: [CallScreenPageRoute.name],
  };

  /// Whether [notification] belongs where the person currently is.
  ///
  /// [isRouteActive] is `context.router.isRouteActive` in the app and a plain
  /// set of names in a test, which is the whole reason this is separate: the
  /// decision is worth checking without a router to build.
  @visibleForTesting
  static bool isNotificationInScope(Notification notification, bool Function(String routeName) isRouteActive) {
    return notification.scopes().any((scope) => (_scopeRoutes[scope] ?? const []).any(isRouteActive));
  }

  @override
  Widget build(BuildContext context) {
    return Provider<DiagnosticService>(
      create: (context) => _createDiagnosticService(context),
      dispose: (_, service) => service.dispose(),
      lazy: true,
      child: MultiBlocListener(
        listeners: [BlocListener<NotificationsBloc, NotificationsState>(listener: _onNotificationListener)],
        child: const AutoRouter(),
      ),
    );
  }

  void _onNotificationListener(BuildContext context, NotificationsState state) {
    if (!context.mounted) return;

    final lastNotification = state.lastNotification;
    if (lastNotification == null) return;

    final inScope = isNotificationInScope(lastNotification, context.router.isRouteActive);
    context.read<NotificationsBloc>().add(const NotificationsCleared());
    unawaited(
      context.read<NotificationPresenter>().present(
        lastNotification,
        inScope: inScope,
        text: lastNotification.l10n(context),
        showInApp: () {
          if (context.mounted) _showNotificationSnackBar(context, lastNotification);
        },
      ),
    );
  }

  void _showNotificationSnackBar(BuildContext context, Notification notification) {
    switch (notification) {
      case ErrorNotification():
      case MessageNotification():
        context.showSnackBar(
          notification.l10n(context),
          action: notification.action(context),
          persist: notification.persist,
          identifier: notification.identifier ?? appSnackBarId,
        );
      case SuccessNotification():
        context.showSuccessSnackBar(
          notification.l10n(context),
          action: notification.action(context),
          persist: notification.persist,
          identifier: notification.identifier ?? appSnackBarId,
        );
    }
  }

  /// Use AppShell as an entry point because I need material/router context.
  DiagnosticService _createDiagnosticService(BuildContext context) {
    final appPermissions = context.read<AppPermissions>();
    final diagnostics = AndroidCallkeepUtils.diagnostics;

    return DiagnosticServiceImpl(
      strategies: [AndroidCallkeepDiagnosticStrategy(appPermissions: appPermissions, callkeepDiagnostics: diagnostics)],
      dialogLauncher: () => _showDiagnosticDialog(context),
      rebootLauncher: () => _showSystemErrorDialog(context),
      errorLauncher: () => _showDiagnosticDialog(context),
    );
  }

  Future<DiagnosticReportOptions?> _showDiagnosticDialog(BuildContext context) async {
    /// AppShell is the root widget, so it persists for the entire app session.
    /// While a rebuild allows the context to remain valid, an unmount (e.g., app termination) invalidates it.
    /// We check `mounted` to prevent crashes in such edge cases, simply skipping the dialog if the context is detached.
    if (!context.mounted) {
      _logger.warning('Context is detached, skipping diagnostic dialog.');
      return null;
    }
    return showDialog<DiagnosticReportOptions>(context: context, builder: (_) => const DiagnosticReportDialog());
  }

  Future<void> _showSystemErrorDialog(BuildContext context) async {
    if (!context.mounted) return;
    return showDialog(context: context, builder: (_) => const SystemErrorDialog());
  }
}

class SystemErrorDialog extends StatelessWidget {
  const SystemErrorDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.call_SystemErrorDialog_title),
      content: Text(context.l10n.call_SystemErrorDialog_description),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l10n.alertDialogActions_ok)),
      ],
    );
  }
}
