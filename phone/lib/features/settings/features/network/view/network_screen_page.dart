import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'network_screen.dart';

/// The list of the incoming call types; its [NetworkCubit] comes from
/// `NetworkRouterPage`.
@RoutePage()
class NetworkScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const NetworkScreenPage();

  @override
  Widget build(BuildContext context) => const NetworkScreen();
}
