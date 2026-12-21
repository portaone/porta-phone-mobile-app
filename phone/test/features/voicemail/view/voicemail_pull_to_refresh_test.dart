import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/voicemail/bloc/bloc.dart';
import 'package:webtrit_phone/features/voicemail/cubits/cubits.dart';
import 'package:webtrit_phone/features/voicemail/models/models.dart';
import 'package:webtrit_phone/features/voicemail/view/voicemail_screen.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/voicemail/user_voicemail.dart';
import 'package:webtrit_phone/services/audio_playback/audio_playback_service.dart';
import 'package:webtrit_phone/utils/view_params/presence_view_params.dart';

import '../../../mocks/fake_app_lifecycle.dart';
import '../../../helpers/stack_router.dart';

class _MockVoicemailCubit extends MockCubit<VoicemailState> implements VoicemailCubit {}

class _MockVoicemailSessionCubit extends MockCubit<VoicemailSessionState> implements VoicemailSessionCubit {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

Voicemail _voicemail(String id) => Voicemail(
  id: id,
  date: '2026-07-06 10:00:00',
  duration: 10.0,
  sender: '555001',
  receiver: '555002',
  status: ReadStatus.read,
  size: 1024,
  type: 'voicemail',
  url: 'https://example.com/vm/$id.mp3',
);

VoicemailSessionState _mailbox(List<Voicemail> items) =>
    VoicemailSessionState(status: VoicemailStatus.loaded, items: items);

void main() {
  setUpAll(() {
    registerFallbackValue(AudioSource.uri(Uri.parse('file:///fallback')));
  });

  late _MockVoicemailCubit cubit;
  late _MockVoicemailSessionCubit session;
  late _MockAudioPlayer player;
  late StreamController<PlayerState> playerStateController;
  late AudioPlaybackService controller;
  late FakeAppLifecycle appLifecycle;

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

    appLifecycle = FakeAppLifecycle();
    controller = AudioPlaybackService(appLifecycle: appLifecycle, player: player, setupAudioSession: (_) async {});
  });

  tearDown(() async {
    await playerStateController.close();
  });

  Widget host() {
    return MaterialApp(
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

  Future<void> pullDown(WidgetTester tester) async {
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
  }

  // A mailbox short enough to have nothing to scroll is the case that breaks
  // first: a list that cannot scroll swallows the drag unless it is told to
  // accept one anyway.
  testWidgets('pulling a list too short to scroll fetches the mailbox again', (tester) async {
    whenListen(cubit, const Stream<VoicemailState>.empty(), initialState: const VoicemailState());
    whenListen(session, const Stream<VoicemailSessionState>.empty(), initialState: _mailbox([_voicemail('vm-1')]));

    await tester.pumpWidget(host());
    await pullDown(tester);

    verify(() => cubit.refresh()).called(1);
  });

  testWidgets('pulling an empty mailbox fetches it again', (tester) async {
    whenListen(cubit, const Stream<VoicemailState>.empty(), initialState: const VoicemailState());
    whenListen(session, const Stream<VoicemailSessionState>.empty(), initialState: _mailbox([]));

    await tester.pumpWidget(host());
    await pullDown(tester);

    verify(() => cubit.refresh()).called(1);
  });
}
