import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/models/models.dart';

ContactsBottomMenuTab _tab({required ContactsLayout layout}) => ContactsBottomMenuTab(
  contactSourceTypes: const [ContactSourceType.external],
  layout: layout,
  enabled: true,
  initial: true,
  titleL10n: 'main_BottomNavigationBarItemLabel_contacts',
  icon: Icons.contacts,
);

RecentsBottomMenuTab _recentsTab({required bool supportsCallHistory}) => RecentsBottomMenuTab(
  supportsCallHistory: supportsCallHistory,
  enabled: true,
  initial: true,
  titleL10n: 'main_BottomNavigationBarItemLabel_recents',
  icon: Icons.history,
);

void main() {
  test('a contacts tab names its screen by layout, never left to the router to guess', () {
    // The contacts router has a default child, so a route built without
    // children silently lands on it - which is the wrong screen for half
    // the deployments and only shows up by running the app.
    for (final (layout, screen) in [
      (const ContactsTabbedLayout(), ContactsScreenPageRoute.name),
      (const ContactsUnifiedLayout(), ContactsFilterScreenPageRoute.name),
    ]) {
      final route = contactsRouteOf(_tab(layout: layout));

      expect(route.initialChildren?.single.routeName, screen, reason: 'layout: $layout');
    }
  });

  test('a recents tab leads to the history it can show', () {
    // Asked in two places as well - the tab set and the initial tab - and the
    // two are the same answer or one of them opens the wrong history.
    for (final (supportsCallHistory, route) in [
      (false, RecentsRouterPageRoute.name),
      (true, RecentCdrsRouterPageRoute.name),
    ]) {
      expect(
        recentsRouteOf(_recentsTab(supportsCallHistory: supportsCallHistory)).routeName,
        route,
        reason: 'call history: $supportsCallHistory',
      );
    }
  });
}
