import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/voicemail/bloc/bloc.dart';
import 'package:webtrit_phone/features/voicemail/cubits/cubits.dart';
import 'package:webtrit_phone/features/voicemail/models/models.dart';
import 'package:webtrit_phone/features/voicemail/view/voicemail_screen.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/audio_playback/audio_playback_service.dart';
import 'package:webtrit_phone/utils/view_params/presence_view_params.dart';

import '../../../mocks/fake_app_lifecycle.dart';
import '../../../helpers/stack_router.dart';

class _MockVoicemailCubit extends MockCubit<VoicemailState> implements VoicemailCubit {}

class _MockVoicemailSessionCubit extends MockCubit<VoicemailSessionState> implements VoicemailSessionCubit {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

Voicemail _voicemail(String id) => Voicemail(
  id: id,
  date: '2026-09-15 10:00:00',
  duration: 10.0,
  sender: '555001',
  senderContact: Contact(
    id: 1,
    sourceType: ContactSourceType.external,
    kind: ContactKind.visible,
    aliasName: 'User 555001',
  ),
  receiver: '555002',
  status: ReadStatus.read,
  size: 1024,
  type: 'voicemail',
  url: 'https://example.test/$id.mp3',
);

// Deleting a message means two different things, and the difference is the
// whole point of this change: with a trash it happens and is offered back,
// without one it is asked about first and then final.
void main() {
  late _MockVoicemailCubit cubit;
  late _MockVoicemailSessionCubit session;
  late _MockAudioPlayer player;
  late StreamController<PlayerState> playerStateController;
  late AudioPlaybackService controller;
  late FakeAppLifecycle appLifecycle;

  setUpAll(() {
    registerFallbackValue(AudioSource.uri(Uri.parse('file:///fallback')));
  });

  setUp(() {
    cubit = _MockVoicemailCubit();
    session = _MockVoicemailSessionCubit();
    player = _MockAudioPlayer();
    playerStateController = StreamController<PlayerState>.broadcast(sync: true);

    when(() => player.playerStateStream).thenAnswer((_) => playerStateController.stream);
    when(() => player.playing).thenReturn(false);
    when(() => player.stop()).thenAnswer((_) async {});
    when(() => player.dispose()).thenAnswer((_) async {});
    when(() => player.positionStream).thenAnswer((_) => Stream.value(Duration.zero));
    when(() => player.duration).thenReturn(const Duration(seconds: 10));
    when(() => cubit.refresh()).thenAnswer((_) async {});
    when(() => cubit.removeVoicemail(any())).thenAnswer((_) async {});
    when(() => cubit.restoreVoicemail(any())).thenAnswer((_) async {});
    when(() => cubit.removeVoicemailPermanently(any())).thenAnswer((_) async {});

    appLifecycle = FakeAppLifecycle();
    controller = AudioPlaybackService(appLifecycle: appLifecycle, player: player, setupAudioSession: (_) async {});
  });

  tearDown(() async {
    await playerStateController.close();
  });

  /// What the session knows of the mailbox, which the screen reads beside its
  /// own state.
  void mailboxHolds(List<Voicemail> items) => whenListen(
    session,
    const Stream<VoicemailSessionState>.empty(),
    initialState: VoicemailSessionState(status: VoicemailStatus.loaded, items: items),
  );

  VoicemailState loaded({
    VoicemailFilter filter = VoicemailFilter.all,
    List<VoicemailFilter> filters = VoicemailFilter.values,
    List<Voicemail>? items,
  }) {
    final messages = items ?? [_voicemail('vm-1')];
    final inTrash = filter == VoicemailFilter.trash;
    mailboxHolds(inTrash ? const [] : messages);
    return VoicemailState(trashedItems: inTrash ? messages : const [], filter: filter, filters: filters);
  }

  Widget host() {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: withRootStackRouter(
        MultiProvider(
          providers: [
            BlocProvider<VoicemailCubit>.value(value: cubit),
            BlocProvider<VoicemailSessionCubit>.value(value: session),
            Provider<AppCacheManager>(create: (_) => AppCacheManager(sections: const [])),
            Provider<VoicemailScreenContext>(
              create: (_) => VoicemailScreenContext(
                mediaCacheBasePath: '/tmp/vm-cache',
                dateFormat: DateFormat('yyyy-MM-dd HH:mm'),
                mediaHeaders: const {},
              ),
            ),
            Provider<AppLifecycle>.value(value: appLifecycle),
            ChangeNotifierProvider<AudioPlaybackService>.value(value: controller),
          ],
          child: const PresenceViewParams(
            hybridPresenceSupport: false,
            blfViaSipSupport: false,
            presenceViaSipSupport: false,
            child: VoicemailScreen(),
          ),
        ),
      ),
    );
  }

  Future<void> chooseFromMenu(WidgetTester tester, String action) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  testWidgets('moving to the trash asks nothing', (tester) async {
    // A question before every delete trains people to dismiss it, and this one
    // has nothing to warn about: the message can be had back. What is said
    // afterwards is the mailbox's, not this row's.
    whenListen(cubit, const Stream<VoicemailState>.empty(), initialState: loaded());

    await tester.pumpWidget(host());
    await chooseFromMenu(tester, 'Move to trash');

    expect(find.text('Delete voicemail?'), findsNothing);
    verify(() => cubit.removeVoicemail('vm-1')).called(1);
  });

  testWidgets('restoring asks the mailbox to put the message back', (tester) async {
    whenListen(cubit, const Stream<VoicemailState>.empty(), initialState: loaded(filter: VoicemailFilter.trash));

    await tester.pumpWidget(host());
    await chooseFromMenu(tester, 'Restore');

    verify(() => cubit.restoreVoicemail('vm-1')).called(1);
  });

  testWidgets('without a trash the delete asks first and then is final', (tester) async {
    whenListen(
      cubit,
      const Stream<VoicemailState>.empty(),
      initialState: loaded(filters: const [VoicemailFilter.all, VoicemailFilter.unheard]),
    );

    await tester.pumpWidget(host());
    await chooseFromMenu(tester, 'Delete');

    expect(find.text('Delete voicemail?'), findsOneWidget);
    verifyNever(() => cubit.removeVoicemail(any()));

    await tester.tap(find.byKey(confirmDialogYesButtonKey));
    await tester.pumpAndSettle();

    verify(() => cubit.removeVoicemail('vm-1')).called(1);
  });

  testWidgets('deleting for good from the trash asks first', (tester) async {
    whenListen(cubit, const Stream<VoicemailState>.empty(), initialState: loaded(filter: VoicemailFilter.trash));

    await tester.pumpWidget(host());
    await chooseFromMenu(tester, 'Delete permanently');

    expect(find.text('Delete permanently?'), findsOneWidget);
    verifyNever(() => cubit.removeVoicemailPermanently(any()));

    await tester.tap(find.byKey(confirmDialogYesButtonKey));
    await tester.pumpAndSettle();

    verify(() => cubit.removeVoicemailPermanently('vm-1')).called(1);
  });

  testWidgets('the trash says what it still costs', (tester) async {
    whenListen(cubit, const Stream<VoicemailState>.empty(), initialState: loaded(filter: VoicemailFilter.trash));

    await tester.pumpWidget(host());

    expect(find.text('Messages in the trash still use mailbox space until the trash is emptied.'), findsOneWidget);
  });
}
