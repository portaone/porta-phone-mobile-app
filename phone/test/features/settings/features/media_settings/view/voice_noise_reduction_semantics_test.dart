import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/widgets/session_app_bar.dart';
import 'package:webtrit_phone/features/settings/features/media_settings/media_settings.dart';
import 'package:webtrit_phone/features/settings/features/media_settings/view/components/audio_processing_content.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../../../../helpers/helpers.dart';

class _MockMediaSettingsCubit extends MockCubit<MediaSettingsState> implements MediaSettingsCubit {}

class _MockStackRouter extends Mock implements StackRouter {}

MediaSettingsState _state(AudioProcessingSettings audioProcessingSettings) => MediaSettingsState(
  encodingSettings: EncodingSettings.blank(),
  encodingPreset: null,
  audioProcessingSettings: audioProcessingSettings,
  videoCapturingSettings: VideoCapturingSettings.blank(),
  iceSettings: IceSettings.blank(),
  pearConnectionSettings: PeerConnectionSettings.blank(),
  certificateVerificationConfigurable: false,
  speakerOnMinimize: false,
  speakerOnMinimizeConfigurable: false,
);

void main() {
  setUpAll(() => registerFallbackValue(AudioProcessingSettings.blank()));

  late _MockMediaSettingsCubit cubit;

  setUp(() {
    cubit = _MockMediaSettingsCubit();
    when(() => cubit.setAudioProcessingSettings(any())).thenReturn(null);
    when(() => cubit.voiceNoiseReductionDefault).thenReturn(false);
  });

  Widget wrap() => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: BlocProvider<MediaSettingsCubit>.value(value: cubit, child: const AudioProcessingContent()),
      ),
    ),
  );

  final offId = settingsOptionId(mediaSettingsOptionIdPrefix, 'audioProcessingVnrOff');
  final onId = settingsOptionId(mediaSettingsOptionIdPrefix, 'audioProcessingVnrOn');

  testWidgets('the audio processing section opens through semantics and shows the switch', (tester) async {
    final handle = tester.ensureSemantics();
    when(() => cubit.state).thenReturn(_state(AudioProcessingSettings.blank()));
    final router = _MockStackRouter();
    when(
      () => router.canPop(
        ignoreChildRoutes: any(named: 'ignoreChildRoutes'),
        ignoreParentRoutes: any(named: 'ignoreParentRoutes'),
        ignorePagelessRoutes: any(named: 'ignorePagelessRoutes'),
      ),
    ).thenReturn(false);
    when(() => router.topPage).thenReturn(null);
    when(() => router.pagelessRoutesObserver).thenReturn(PagelessRoutesObserver());

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RouterScope(
          controller: router,
          inheritableObserversBuilder: () => const [],
          stateHash: 0,
          navigatorObservers: const [],
          child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: BlocProvider<MediaSettingsCubit>.value(value: cubit, child: const MediaSettingsScreen()),
          ),
        ),
      ),
    );
    final section = find.bySemanticsIdentifier(mediaSettingsAudioProcessingSectionId);
    expect(section, findsOneWidget);
    expect(find.bySemanticsIdentifier(offId), findsNothing);

    await tapViaSemantics(tester, section);
    await tester.pumpAndSettle();

    expect(find.bySemanticsIdentifier(offId), findsOneWidget);

    handle.dispose();
  });

  testWidgets('the list starts below the mini player under the title', (tester) async {
    when(() => cubit.state).thenReturn(_state(AudioProcessingSettings.blank()));
    final router = _MockStackRouter();
    when(
      () => router.canPop(
        ignoreChildRoutes: any(named: 'ignoreChildRoutes'),
        ignoreParentRoutes: any(named: 'ignoreParentRoutes'),
        ignorePagelessRoutes: any(named: 'ignorePagelessRoutes'),
      ),
    ).thenReturn(false);
    when(() => router.topPage).thenReturn(null);
    when(() => router.pagelessRoutesObserver).thenReturn(PagelessRoutesObserver());
    final player = SessionAppBarStrip(child: const SizedBox())..extent = 1;
    addTearDown(player.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RouterScope(
          controller: router,
          inheritableObserversBuilder: () => const [],
          stateHash: 0,
          navigatorObservers: const [],
          child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: ChangeNotifierProvider<SessionAppBarStrip?>.value(
              value: player,
              child: BlocProvider<MediaSettingsCubit>.value(value: cubit, child: const MediaSettingsScreen()),
            ),
          ),
        ),
      ),
    );

    final bar = tester.getBottomLeft(find.byType(AppBar)).dy;
    expect(bar, greaterThan(kToolbarHeight));
    expect(
      tester.getTopLeft(find.bySemanticsIdentifier(mediaSettingsAudioProcessingSectionId)).dy,
      greaterThanOrEqualTo(bar),
    );
  });

  testWidgets('voice noise reduction has only off and on, and shows the choice over the deployment value', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cases = <(String, bool, AudioProcessingSettings, bool)>[
      ('off until chosen', false, AudioProcessingSettings.blank(), false),
      ('a deployment that turns it on shows on until the person chooses', true, AudioProcessingSettings.blank(), true),
      (
        'a person who chose off keeps it off when the deployment turns it on',
        true,
        const AudioProcessingSettings(voiceNoiseReduction: false),
        false,
      ),
    ];

    for (final (name, deploymentDefault, settings, on) in cases) {
      when(() => cubit.voiceNoiseReductionDefault).thenReturn(deploymentDefault);
      when(() => cubit.state).thenReturn(_state(settings));

      // A fresh tree per case: the mocked cubit emits nothing, so a kept tree would show the old state.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap());

      expect(find.bySemanticsIdentifier(offId), findsOneWidget, reason: name);
      expect(find.bySemanticsIdentifier(onId), findsOneWidget, reason: name);
      expect(
        find.bySemanticsIdentifier(settingsOptionId(mediaSettingsOptionIdPrefix, 'audioProcessingVnrAuto')),
        findsNothing,
        reason: name,
      );
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(offId)),
        isSemantics(isChecked: !on, hasTapAction: true),
        reason: name,
      );
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(onId)),
        isSemantics(isChecked: on, hasTapAction: true),
        reason: name,
      );
    }

    handle.dispose();
  });

  testWidgets('choosing on through semantics saves it and keeps the other settings', (tester) async {
    final handle = tester.ensureSemantics();
    const before = AudioProcessingSettings(noiseSuppression: false);
    when(() => cubit.state).thenReturn(_state(before));

    await tester.pumpWidget(wrap());
    await tapViaSemantics(tester, find.bySemanticsIdentifier(onId));

    final saved =
        verify(() => cubit.setAudioProcessingSettings(captureAny())).captured.single as AudioProcessingSettings;
    expect(saved.voiceNoiseReduction, isTrue);
    expect(saved.noiseSuppression, isFalse);

    handle.dispose();
  });
}
