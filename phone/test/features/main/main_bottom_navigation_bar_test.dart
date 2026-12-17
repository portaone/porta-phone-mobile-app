import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/main/main.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/features/voicemail/voicemail.dart';
import 'package:webtrit_phone/features/voicemail/widgets/voicemail_flavor_overlay.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class _MockUnreadCountCubit extends MockCubit<UnreadCountState> implements UnreadCountCubit {}

class _MockVoicemailSessionCubit extends MockCubit<VoicemailSessionState> implements VoicemailSessionCubit {}

void main() {
  final tabs = <BottomMenuTab>[
    const FavoritesBottomMenuTab(
      enabled: true,
      initial: false,
      titleL10n: 'main_BottomNavigationBarItemLabel_favorites',
      icon: Icons.star,
    ),
    const KeypadBottomMenuTab(
      enabled: true,
      initial: true,
      titleL10n: 'main_BottomNavigationBarItemLabel_keypad',
      icon: Icons.dialpad,
    ),
    ContactsBottomMenuTab(
      contactSourceTypes: const [ContactSourceType.local],
      layout: const ContactsTabbedLayout(),
      enabled: true,
      initial: false,
      titleL10n: 'main_BottomNavigationBarItemLabel_contacts',
      icon: Icons.contacts,
    ),
    const RecentsBottomMenuTab(
      supportsCallHistory: true,
      enabled: true,
      initial: false,
      titleL10n: 'main_BottomNavigationBarItemLabel_recents',
      icon: Icons.history,
    ),
    const MessagingBottomMenuTab(
      enabled: true,
      initial: false,
      titleL10n: 'main_BottomNavigationBarItemLabel_chats',
      icon: Icons.chat,
    ),
    const VoicemailBottomMenuTab(
      enabled: true,
      initial: false,
      titleL10n: 'main_BottomNavigationBarItemLabel_voicemail',
      icon: Icons.voicemail,
    ),
    // The embedded sections are switched off in the stand's configuration, so
    // this is the only place their entry is exercised at all.
    const EmbeddedBottomMenuTab(
      id: 'help',
      enabled: true,
      initial: false,
      titleL10n: 'main_BottomNavigationBarItemLabel_embedded',
      icon: Icons.help_outline,
    ),
  ];

  late _MockUnreadCountCubit unreadCountCubit;
  late _MockVoicemailSessionCubit voicemailSessionCubit;

  setUp(() {
    unreadCountCubit = _MockUnreadCountCubit();
    when(() => unreadCountCubit.state).thenReturn(UnreadCountState.initial());
    voicemailSessionCubit = _MockVoicemailSessionCubit();
    when(() => voicemailSessionCubit.state).thenReturn(const VoicemailSessionState());
  });

  Widget wrap({
    required ValueChanged<int> onTap,
    int currentIndex = 1,
    List<BottomMenuTab>? menu,
    TabIconDecorator? decorateIcon,
    bool provideUnreadState = true,
  }) {
    final scaffold = Scaffold(
      bottomNavigationBar: MainBottomNavigationBar(
        tabs: menu ?? tabs,
        currentIndex: currentIndex,
        onTap: onTap,
        decorateIcon: decorateIcon,
      ),
    );
    return MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: provideUnreadState
          ? MultiBlocProvider(
              providers: [
                BlocProvider<UnreadCountCubit>.value(value: unreadCountCubit),
                BlocProvider<VoicemailSessionCubit>.value(value: voicemailSessionCubit),
              ],
              child: scaffold,
            )
          : scaffold,
    );
  }

  testWidgets('a bare bar renders a messaging tab with no messaging state around', (tester) async {
    // The badge used to be built into the bar, which made every host owe it
    // an UnreadCountCubit; a host that forgot one compiled clean and
    // red-screened at build time.
    await tester.pumpWidget(wrap(onTap: (_) {}, provideUnreadState: false));

    expect(tester.takeException(), isNull);
    expect(find.byType(MessagingFlavorOverlay), findsNothing);
  });

  testWidgets('composed decorations each reach their own entry and no other', (tester) async {
    // The bar takes one decorator, so a menu with more than one badge composes
    // them. A composition that dropped one, or let one wrap every entry, is
    // exactly what this catches.
    when(() => unreadCountCubit.state).thenReturn(UnreadCountState.fromCountPerChat(const {1: 2}, const {}));
    when(() => voicemailSessionCubit.state).thenReturn(const VoicemailSessionState(unreadCount: 3));

    await tester.pumpWidget(
      wrap(
        onTap: (_) {},
        decorateIcon: composeTabIconDecorators([MessagingFlavorOverlay.forTab, VoicemailFlavorOverlay.forTab]),
      ),
    );

    expect(find.byType(MessagingFlavorOverlay), findsOneWidget);
    expect(find.byType(VoicemailFlavorOverlay), findsOneWidget);
    // Both badges really draw; the overlays being present is not the same as
    // the counts reaching them.
    expect(find.byType(CountBadge), findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('a section with nothing unread carries no badge', (tester) async {
    await tester.pumpWidget(
      wrap(onTap: (_) {}, decorateIcon: composeTabIconDecorators([VoicemailFlavorOverlay.forTab])),
    );

    expect(find.byType(CountBadge), findsNothing);
  });

  testWidgets('a decoration without its state degrades to a bare icon, not a crash', (tester) async {
    // A future host can copy the decoration without copying the provider; the
    // ornament must not be able to take the navigation down.
    for (final decorator in [
      MessagingFlavorOverlay.forTab,
      composeTabIconDecorators([VoicemailFlavorOverlay.forTab]),
    ]) {
      await tester.pumpWidget(wrap(onTap: (_) {}, decorateIcon: decorator, provideUnreadState: false));

      expect(tester.takeException(), isNull);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(CountBadge), findsNothing);
    }
  });
}
