import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call_routing/call_routing.dart';
import 'package:webtrit_phone/features/cdrs/cdrs.dart';
import 'package:webtrit_phone/features/cdrs/widgets/call_recording_clip.dart';
import 'package:webtrit_phone/features/cdrs/widgets/recent_cdrs_list.dart';
import 'package:webtrit_phone/features/session_status/session_status.dart';
import 'package:webtrit_phone/features/user_info/user_info.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/theme/theme.dart';

import '../../mocks/fake_app_lifecycle.dart';

class _MockFullRecentCdrsCubit extends MockCubit<CdrsListState> implements FullRecentCdrsCubit {}

class _MockMissedRecentCdrsCubit extends MockCubit<CdrsListState> implements MissedRecentCdrsCubit {}

class _MockRecordedRecentCdrsCubit extends MockCubit<CdrsListState> implements RecordedRecentCdrsCubit {}

class _MockCdrsHistoryClearCubit extends MockCubit<CdrsHistoryClearState> implements CdrsHistoryClearCubit {}

class _MockSessionStatusCubit extends MockCubit<SessionStatusState> implements SessionStatusCubit {}

class _MockUserInfoCubit extends MockCubit<UserInfoState> implements UserInfoCubit {}

class _MockCallBloc extends MockBloc<CallEvent, CallState> implements CallBloc {}

class _MockCallRoutingCubit extends MockCubit<CallRoutingState?> implements CallRoutingCubit {}

class _MockContactsRepository extends Mock implements ContactsRepository {}

class _MockSmsRepository extends Mock implements SmsRepository {}

class _MockCallRecordingsRepository extends Mock implements CallRecordingsRepository {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

CdrRecord _call(String id, {String? recordingId, int minute = 0}) => CdrRecord(
  callId: id,
  direction: CallDirection.incoming,
  status: CdrStatus.accepted,
  callee: '1000',
  calleeNumber: '1000',
  caller: '2000',
  callerNumber: '2000',
  connectTime: DateTime.utc(2026, 1, 1, 10, minute),
  disconnectTime: DateTime.utc(2026, 1, 1, 10, minute, 42),
  disconnectReason: 'normal',
  duration: const Duration(seconds: 42),
  recordingId: recordingId,
);

void main() {
  setUpAll(() {
    registerFallbackValue(AudioSource.uri(Uri.parse('file:///fallback')));
  });

  late _MockFullRecentCdrsCubit fullCubit;
  late _MockMissedRecentCdrsCubit missedCubit;
  late _MockRecordedRecentCdrsCubit recordedCubit;
  late _MockCdrsHistoryClearCubit clearCubit;
  late _MockSessionStatusCubit sessionStatusCubit;
  late _MockUserInfoCubit userInfoCubit;
  late _MockCallBloc callBloc;
  late _MockCallRoutingCubit callRoutingCubit;
  late _MockContactsRepository contactsRepository;
  late _MockSmsRepository smsRepository;
  late _MockCallRecordingsRepository recordings;
  late _MockAudioPlayer player;
  late StreamController<PlayerState> playerStates;
  late AudioPlaybackService playback;

  final calls = [_call('recorded', recordingId: '36495', minute: 2), _call('plain', minute: 1)];

  setUp(() {
    fullCubit = _MockFullRecentCdrsCubit();
    missedCubit = _MockMissedRecentCdrsCubit();
    recordedCubit = _MockRecordedRecentCdrsCubit();
    clearCubit = _MockCdrsHistoryClearCubit();
    sessionStatusCubit = _MockSessionStatusCubit();
    userInfoCubit = _MockUserInfoCubit();
    callBloc = _MockCallBloc();
    callRoutingCubit = _MockCallRoutingCubit();
    contactsRepository = _MockContactsRepository();
    smsRepository = _MockSmsRepository();
    recordings = _MockCallRecordingsRepository();
    player = _MockAudioPlayer();
    playerStates = StreamController<PlayerState>.broadcast(sync: true);

    whenListen(
      fullCubit,
      const Stream<CdrsListState>.empty(),
      initialState: CdrsListState(records: calls, isLoading: false),
    );
    whenListen(missedCubit, const Stream<CdrsListState>.empty(), initialState: const CdrsListState(isLoading: false));
    whenListen(
      recordedCubit,
      const Stream<CdrsListState>.empty(),
      initialState: CdrsListState(records: [calls.first], isLoading: false),
    );
    whenListen(clearCubit, const Stream<CdrsHistoryClearState>.empty(), initialState: CdrsHistoryClearState.idle);
    whenListen(sessionStatusCubit, const Stream<SessionStatusState>.empty(), initialState: const SessionStatusState());
    whenListen(userInfoCubit, const Stream<UserInfoState>.empty(), initialState: const UserInfoState());
    whenListen(callBloc, const Stream<CallState>.empty(), initialState: const CallState());
    whenListen(callRoutingCubit, const Stream<CallRoutingState?>.empty(), initialState: null);
    when(() => contactsRepository.watchContactByPhoneNumber(any())).thenAnswer((_) => Stream.value(null));
    when(() => smsRepository.watchUserSmsNumbers()).thenAnswer((_) => Stream.value(const []));

    when(() => recordings.peaksFile(any())).thenReturn(File('/nonexistent/36495.peaks'));
    when(() => recordings.file(any())).thenAnswer((_) async => File('/cache/call_recordings/36495/000_recording.mp3'));

    when(() => player.playerStateStream).thenAnswer((_) => playerStates.stream);
    when(() => player.playing).thenReturn(false);
    when(() => player.stop()).thenAnswer((_) async {});
    when(() => player.dispose()).thenAnswer((_) async {});
    when(() => player.setAudioSource(any())).thenAnswer((_) async => const Duration(seconds: 42));
    when(() => player.play()).thenAnswer((_) async {});
    when(() => player.positionStream).thenAnswer((_) => Stream.value(Duration.zero));
    when(() => player.duration).thenReturn(const Duration(seconds: 42));
    playback = AudioPlaybackService(appLifecycle: FakeAppLifecycle(), player: player, setupAudioSession: (_) async {});
  });

  tearDown(() async {
    playback.dispose();
    await playerStates.close();
  });

  Widget app({required bool recordingsEnabled}) {
    return ThemeProvider(
      settings: const ThemeSettings(),
      lightDynamic: null,
      darkDynamic: null,
      child: RepositoryProvider<AppTime>.value(
        value: AppTime(is24HourFormat: true),
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiProvider(
            providers: [
              RepositoryProvider<ContactsRepository>.value(value: contactsRepository),
              RepositoryProvider<SmsRepository>.value(value: smsRepository),
              RepositoryProvider<CallRecordingsRepository>.value(value: recordings),
              ChangeNotifierProvider<AudioPlaybackService>.value(value: playback),
              BlocProvider<FullRecentCdrsCubit>.value(value: fullCubit),
              BlocProvider<MissedRecentCdrsCubit>.value(value: missedCubit),
              BlocProvider<RecordedRecentCdrsCubit>.value(value: recordedCubit),
              BlocProvider<CdrsHistoryClearCubit>.value(value: clearCubit),
              BlocProvider<SessionStatusCubit>.value(value: sessionStatusCubit),
              BlocProvider<UserInfoCubit>.value(value: userInfoCubit),
              BlocProvider<CallBloc>.value(value: callBloc),
              BlocProvider<CallRoutingCubit>.value(value: callRoutingCubit),
            ],
            child: CallControllerScope(
              controller: CallController(callBloc: callBloc),
              child: RecentCdrsScreen(
                watchTitle: 'Recents',
                transferEnabled: false,
                videoEnabled: false,
                chatsEnabled: false,
                smssEnabled: false,
                recordingsEnabled: recordingsEnabled,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Something on the screen keeps animating, so it never settles: the rows
  // fade in and a row opens well within this.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Finder row(int index) => find.bySemanticsIdentifier(numberedId(recentsCdrItemId, index));
  Finder playButton() => find.bySemanticsIdentifier(callRecordingPlaybackId);

  testWidgets('a recorded call says so beside its length, and only that call', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(recordingsEnabled: true));
    await settle(tester);

    expect(tester.getSemantics(row(0)).label, contains('Recorded'));
    expect(tester.getSemantics(row(1)).label, isNot(contains('Recorded')));
    expect(playButton(), findsNothing, reason: 'the player is in the opened row only');
    semantics.dispose();
  });

  testWidgets('without recordings on the server nothing is marked and there is no Recorded filter', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(recordingsEnabled: false));
    await settle(tester);

    expect(tester.getSemantics(row(0)).label, isNot(contains('Recorded')));
    expect(find.bySemanticsIdentifier(recentsTabRecordedId), findsNothing);

    await tester.tap(row(0));
    await settle(tester);
    expect(playButton(), findsNothing);
    semantics.dispose();
  });

  testWidgets('the opened row of a recorded call plays its recording, fetched on the first press', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(recordingsEnabled: true));
    await settle(tester);

    await tester.tap(row(0));
    await settle(tester);
    expect(playButton(), findsOneWidget);
    verifyNever(() => recordings.file(any()));

    await tester.tap(playButton());
    await tester.pump();
    await tester.pump();

    verify(() => recordings.file('36495')).called(1);
    final source = verify(() => player.setAudioSource(captureAny())).captured.single as UriAudioSource;
    expect(source.uri.toFilePath(), '/cache/call_recordings/36495/000_recording.mp3');
    expect(playback.activeId, CallRecordingClip.clipIdOf('36495'));
    semantics.dispose();
  });

  testWidgets('a tap on the player that misses its controls keeps the row open', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(recordingsEnabled: true));
    await settle(tester);

    await tester.tap(row(0));
    await settle(tester);
    final clip = tester.getRect(find.byType(CallRecordingClip));
    await tester.tapAt(clip.bottomRight - const Offset(4, 4));
    await settle(tester);

    expect(playButton(), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('an opened row of a call with no recording has no player', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(recordingsEnabled: true));
    await settle(tester);

    await tester.tap(row(1));
    await settle(tester);

    expect(playButton(), findsNothing);
    semantics.dispose();
  });

  testWidgets('the Recorded filter lists the recorded calls', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(recordingsEnabled: true));
    await settle(tester);

    await tester.tap(find.bySemanticsIdentifier(recentsTabRecordedId));
    await settle(tester);

    final list = tester.widget<RecentCdrsList<RecordedRecentCdrsCubit>>(
      find.byType(RecentCdrsList<RecordedRecentCdrsCubit>),
    );
    expect(list.recordingsEnabled, isTrue);
    expect(row(0), findsOneWidget);
    expect(row(1), findsNothing);
    semantics.dispose();
  });
}
