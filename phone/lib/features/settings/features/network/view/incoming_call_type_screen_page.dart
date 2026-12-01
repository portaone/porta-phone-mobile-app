import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/models/models.dart';

import 'incoming_call_type_screen.dart';

/// The screen of one incoming call type, `network/type/<name>` in the settings
/// stack; its [NetworkCubit] comes from `NetworkRouterPage`.
@RoutePage()
class IncomingCallTypeScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const IncomingCallTypeScreenPage({@PathParam('type') required this.type});

  /// The name of an [IncomingCallType].
  final String type;

  @override
  Widget build(BuildContext context) {
    final incomingCallType = IncomingCallType.values.asNameMap()[type];
    // A path the app does not write: nothing to show, back to the list.
    if (incomingCallType == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => context.router.maybePop());
      return const SizedBox.shrink();
    }
    return IncomingCallTypeScreen(
      type: incomingCallType,
      onOpenDiagnostic: () => context.router.navigate(const DiagnosticScreenPageRoute()),
    );
  }
}
