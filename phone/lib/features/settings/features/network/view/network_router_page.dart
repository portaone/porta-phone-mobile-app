import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';
import 'package:signaling_service/signaling_service.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/repositories/incoming_call_type/incoming_call_type_repository.dart';

import '../bloc/network_cubit.dart';

/// The Network settings as a stack of their own: the list of incoming call
/// types and the screen of each. Both read the one [NetworkCubit] provided
/// here, so a type switched on its screen is seen on the list at once, and what
/// follows a switch (the reminder, the battery warning) stays with the list.
@RoutePage()
class NetworkRouterPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const NetworkRouterPage();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        BlocProvider(
          create: (context) {
            final pushDelivery = context.read<PushDeliveryCubit>();
            return NetworkCubit(context.read<DeviceInfo>(), context.read<IncomingCallTypeRepository>(), (type) async {
              // Here and not in a listener of the screen: the person may leave
              // the screen before the change lands, and the push check has to
              // learn of it all the same (the repository holds the new type).
              pushDelivery.onIncomingCallTypeChanged();
              await WebtritSignalingService.updateMode(type.toSignalingServiceMode());
            }, WebtritCallkeepPermissions());
          },
        ),
      ],
      child: const AutoRouter(),
    );
  }
}
