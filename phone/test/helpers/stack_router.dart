import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:mocktail/mocktail.dart';

class _MockStackRouter extends Mock implements StackRouter {}

/// Puts [child] under a router that has nowhere to go back to, which is what a
/// screen bar needs to build in a widget test: its back button is auto_route's,
/// and asks the router whether it can pop.
///
/// Each route the screen pushes goes to [pushed], so a test can tell where a
/// tap leads without a route table.
Widget withRootStackRouter(Widget child, {List<PageRouteInfo>? pushed}) {
  registerFallbackValue(const PageRouteInfo<void>('fallback'));
  final router = _MockStackRouter();
  when(() => router.push<Object?>(any())).thenAnswer((invocation) async {
    pushed?.add(invocation.positionalArguments.first as PageRouteInfo);
    return null;
  });
  stubNoWayBack(router);
  return withStackRouter(router, child);
}

/// Answers for a test's own mock [router] what the back button of a screen
/// bar asks: there is nowhere to go back to.
void stubNoWayBack(StackRouter router) {
  when(
    () => router.canPop(
      ignoreChildRoutes: any(named: 'ignoreChildRoutes'),
      ignoreParentRoutes: any(named: 'ignoreParentRoutes'),
      ignorePagelessRoutes: any(named: 'ignorePagelessRoutes'),
    ),
  ).thenReturn(false);
  when(() => router.topPage).thenReturn(null);
  when(() => router.pagelessRoutesObserver).thenReturn(PagelessRoutesObserver());
}

/// Puts [child] under [router] the way an auto_route router puts its pages:
/// both the scope the back button reads and the one `context.router` does.
Widget withStackRouter(StackRouter router, Widget child) {
  return RouterScope(
    controller: router,
    inheritableObserversBuilder: () => const [],
    stateHash: 0,
    navigatorObservers: const [],
    child: StackRouterScope(controller: router, stateHash: 0, child: child),
  );
}
