import 'package:flutter/widgets.dart' hide Notification;
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/app/router/app_shell.dart';

class _AnyNotification extends MessageNotification {
  const _AnyNotification();

  @override
  String l10n(BuildContext context) => 'anything';
}

/// A notification is shown where the person is and nowhere else, and "where the
/// person is" is a stack rather than a single screen: settings leads on to a
/// dozen screens, and a person on one of them is still in settings.
void main() {
  bool Function(String) activeRoutes(Set<String> names) => names.contains;

  test('and so does a conversation, opened over the main screen and beside it in the stack', () {
    // What a conversation says - a picked file that was not taken, a mute
    // that did not go through - was dropped without a word.
    for (final conversation in [
      ChatConversationScreenPageRoute.name,
      SmsConversationScreenPageRoute.name,
      GroupMmsConversationScreenPageRoute.name,
    ]) {
      final active = activeRoutes({MainShellRoute.name, conversation});

      expect(AppShell.isNotificationInScope(const _AnyNotification(), active), isTrue, reason: conversation);
    }
  });

  test('a notification is in scope on the screens of the app and nowhere else', () {
    for (final (names, inScope, why) in [
      // The case that was silently dropping everything: voicemail is reached
      // through settings, so neither the main screen nor the settings screen
      // itself is what is on screen.
      (
        {MainShellRoute.name, SettingsRouterPageRoute.name, VoicemailScreenPageRoute.name},
        true,
        'a settings sub-screen',
      ),
      ({MainShellRoute.name, SettingsRouterPageRoute.name, SettingsScreenPageRoute.name}, true, 'the settings screen'),
      ({MainShellRoute.name, MainScreenPageRoute.name}, true, 'a bottom-menu section'),
      ({WatchTextScreenPageRoute.name}, true, 'the text page a watch opens over any screen'),
      // Nothing of the app's own is on screen - a notification here would land on
      // whatever the person is looking at instead.
      ({'SomeOtherPageRoute'}, false, 'a route belonging to none of the scopes'),
    ]) {
      expect(AppShell.isNotificationInScope(const _AnyNotification(), activeRoutes(names)), inScope, reason: why);
    }
  });
}
