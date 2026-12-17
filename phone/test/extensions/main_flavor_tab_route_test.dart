import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  test('a tab route names its section; a screen inside a tab is not the tab itself', () {
    for (final (route, flavor) in [
      // The tab opens the call history when the backend can answer for it and
      // the plain list otherwise. The call history was missing here, so on any
      // build with it the section was reported as no section at all.
      (RecentsRouterPageRoute.name, MainFlavor.recents),
      (RecentCdrsRouterPageRoute.name, MainFlavor.recents),
      // The near miss worth guarding: these sit under the tab routes and share
      // their family name, so anything that matched by prefix would take them.
      (RecentsScreenPageRoute.name, null),
      (RecentCdrsScreenPageRoute.name, null),
    ]) {
      expect(mainFlavorOfTabRoute(route), flavor, reason: route);
    }
  });

  test('every section of the main screen is reachable by some tab route', () {
    // The mapping takes a route name, so the compiler cannot demand a case per
    // section. This is what does: a section added later, or one whose route is
    // renamed, leaves nothing to find it by and fails here.
    final routeNames = [
      FavoritesRouterPageRoute.name,
      RecentsRouterPageRoute.name,
      RecentCdrsRouterPageRoute.name,
      ContactsRouterPageRoute.name,
      KeypadScreenPageRoute.name,
      ConversationsScreenPageRoute.name,
      VoicemailRouterPageRoute.name,
      CallCenterTabPageRoute.name,
      EmbeddedTabPageRoute.name,
    ];

    final recognised = routeNames.map(mainFlavorOfTabRoute).nonNulls.toSet();

    expect(recognised, MainFlavor.values.toSet());
  });
}
