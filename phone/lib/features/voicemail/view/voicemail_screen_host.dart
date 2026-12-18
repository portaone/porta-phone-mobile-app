import 'package:flutter/widgets.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

import '../bloc/bloc.dart';
import '../cubits/cubits.dart';
import '../models/models.dart';
import '../utils/utils.dart';

import 'voicemail_screen.dart';

/// Everything the voicemail screen needs, for either of the places it is
/// offered from: the settings list and the bottom menu.
///
/// Built per entry point rather than for the session: the cubit's state is the
/// screen's - which view is on, what is selected, the trash while it is looked
/// at - and the playback controller stops the audio when the screen it belongs
/// to goes away. The mailbox itself, and the count behind a badge, are the
/// session's: `VoicemailSessionCubit`, which the screen's cubit follows.
class VoicemailScreenHost extends StatelessWidget {
  const VoicemailScreenHost({super.key, required this.child});

  /// The screen these dependencies are built for.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final featureAccess = context.read<FeatureAccess>();
    final secureStorage = context.read<SecureStorage>();
    final appTime = context.read<AppTime>();
    final appPath = context.read<AppPath>();
    final callBloc = context.read<CallBloc>();
    final notificationsBloc = context.read<NotificationsBloc>();

    final mediaHeaders = MediaHeadersBuilder(secureStorage: secureStorage).build();

    final screenContext = VoicemailScreenContext(
      mediaCacheBasePath: appPath.mediaCacheBasePath,
      dateFormat: appTime.dateTimeFormat(Localizations.localeOf(context)),
      mediaHeaders: mediaHeaders,
    );

    return MultiProvider(
      providers: [
        BlocProvider(
          create: (context) => VoicemailCubit(
            repository: context.read<VoicemailRepository>(),
            session: context.read<VoicemailSessionCubit>(),
            contactsRepository: context.read<ContactsRepository>(),
            onCallStarted: (number) => callBloc.add(CallControlEvent.started(number: number, video: false)),
            onSubmitNotification: (n) => notificationsBloc.add(NotificationsSubmitted(n)),
            // What the backend supports decides which views are offered at
            // all. A filter the mailbox cannot serve is absent rather than
            // shown greyed out, so nothing here promises a list that would
            // come back empty for a reason the person cannot see.
            saveSupported: featureAccess.voicemailSaveAvailable,
            trashSupported: featureAccess.voicemailTrashAvailable,
            forwardSupported: featureAccess.voicemailForwardAvailable,
          ),
        ),
        // Built again on every rebuild (a language change among them), so
        // the dates follow the app language.
        Provider<VoicemailScreenContext>.value(value: screenContext),
        ChangeNotifierProvider(
          create: (context) => AudioPlaybackController(appLifecycle: context.read<AppLifecycle>()),
        ),
      ],
      child: child,
    );
  }
}

@RoutePage()
class VoicemailScreenPage extends StatelessWidget {
  // ignore: use_key_in_widget_constructors
  const VoicemailScreenPage();

  @override
  Widget build(BuildContext context) => const VoicemailScreenHost(child: VoicemailScreen());
}
