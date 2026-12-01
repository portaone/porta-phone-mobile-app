import 'package:flutter/widgets.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/features/push_delivery/bloc/push_delivery_cubit.dart';
import 'package:webtrit_phone/widgets/app_lifecycle_aware.dart';

import '../bloc/session_status_cubit.dart';

/// Re-reads the side issues that can change while the app is not looking.
///
/// The microphone and the full-screen call permission are granted on a system
/// screen, so their answers only change when the user leaves and comes back. The
/// issue badge is on every tab, so the refresh lives with the shell, not with
/// one screen. Coming back is also when the push delivery check gets its turn:
/// the network may have changed its mind while the app was away.
class SessionIssuesRefresher extends StatefulWidget {
  const SessionIssuesRefresher({super.key, required this.child});

  final Widget child;

  @override
  State<SessionIssuesRefresher> createState() => _SessionIssuesRefresherState();
}

class _SessionIssuesRefresherState extends State<SessionIssuesRefresher> with AppLifecycleAware {
  @override
  void onAppLifecycleChanged(AppLifecycleState? state) {
    if (state != AppLifecycleState.resumed) return;
    context.read<SessionStatusCubit>().refreshPermissionIssues();
    context.read<PushDeliveryCubit>().onResumed();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
