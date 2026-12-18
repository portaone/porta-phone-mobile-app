import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/features/attachments_settings/attachments_settings.dart';
import 'package:webtrit_phone/features/messaging/features/attachments_settings/widgets/attachments_cache_usage_chart.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../../helpers/semantics.dart';
import '../../../mocks/mock_app_preferences.dart';

class _MockStackRouter extends Mock implements StackRouter {}

/// A cache of a known size, whose trims and clears are only counted: the
/// files themselves are the repository's, tested with it.
class _Cache extends AttachmentsRepository {
  _Cache() : super.withLinks('/nowhere', AttachmentLinks((ids) async => {}));

  int bytes = 3 * 1024 * 1024;
  final trims = <(Duration, int?)>[];
  int wipes = 0;

  @override
  Future<AttachmentsCacheUsage> usage() async => AttachmentsCacheUsage({
    if (bytes > 0) AttachmentsCachePart.videos: bytes - bytes ~/ 3,
    if (bytes > 0) AttachmentsCachePart.photos: bytes ~/ 3,
  });

  @override
  Future<int> trim({required Duration unusedFor, int? maxBytes, DateTime? now}) async {
    trims.add((unusedFor, maxBytes));
    return 0;
  }

  @override
  Future<void> wipe() async {
    wipes++;
    bytes = 0;
  }
}

void main() {
  late _Cache cache;
  late AttachmentsSettingsRepository settings;

  setUp(() {
    cache = _Cache();
    settings = AttachmentsSettingsRepositoryPrefsImpl(MockAppPreferences());
  });

  tearDown(() => cache.dispose());

  Widget wrap() {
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

    return MaterialApp(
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
          child: BlocProvider(
            create: (_) => AttachmentsSettingsCubit(settingsRepository: settings, attachmentsRepository: cache),
            child: const AttachmentsSettingsScreen(),
          ),
        ),
      ),
    );
  }

  /// Shows the screen on a surface tall enough for every row at once: the
  /// list builds only what is on screen, and the default surface of a test
  /// cuts it short.
  Future<void> show(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(wrap());
  }

  testWidgets('every row is a named control with its id, saying its value; the screen has its anchor', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    await tester.pumpAndSettle();

    expect(find.bySemanticsIdentifier(attachmentsSettingsScreenId), findsOneWidget);
    for (final (id, label) in [
      (attachmentsSettingsWifiLimitId, 'Download automatically on Wi-Fi\nFiles up to 25 MB'),
      (attachmentsSettingsMobileLimitId, 'Download automatically on mobile data\nFiles up to 5 MB'),
      (attachmentsSettingsKeepDaysId, 'Remove files not opened for\n1 month'),
      (attachmentsSettingsSizeLimitId, 'Cache size limit\n2 GB'),
      (attachmentsSettingsClearId, 'Clear'),
    ]) {
      expectTapTargetSemantics(tester, find.bySemanticsIdentifier(id), label: label, identifier: id);
    }
    expect(find.text('3.0 MB'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    handle.dispose();
  });

  testWidgets('what takes the space is listed by part with its size, read out as one line each', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    await tester.pumpAndSettle();

    // Two of the six parts take something: only they are listed.
    expect(find.bySemanticsLabel('Videos\n2.0 MB'), findsOneWidget);
    expect(find.bySemanticsLabel('Photos\n1.0 MB'), findsOneWidget);
    expect(find.text('Audio'), findsNothing);
    expect(find.text('Other'), findsNothing);

    // The bar: a block per listed part, as tall as the bar and as wide as its share.
    final blocks = find.descendant(of: find.byType(AttachmentsCacheUsageChart), matching: find.byType(ColoredBox));
    expect(blocks, findsNWidgets(2));
    final videos = tester.getSize(blocks.at(0));
    final photos = tester.getSize(blocks.at(1));
    expect(videos.height, 8);
    expect(photos.height, 8);
    expect(videos.width / photos.width, closeTo(2, 0.05));

    handle.dispose();
  });

  testWidgets('an empty cache has no list of parts', (tester) async {
    cache.bytes = 0;
    await show(tester);
    await tester.pumpAndSettle();

    expect(find.text('Videos'), findsNothing);
    expect(find.text('0 B'), findsOneWidget);
  });

  testWidgets('a row opens its choice; an option chosen is kept and shown, the sheet closed', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    await tester.pumpAndSettle();

    await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentsSettingsWifiLimitId));
    await tester.pumpAndSettle();
    expect(find.bySemanticsIdentifier(attachmentsSettingsSheetId), findsOneWidget);
    for (final mb in AttachmentsSettings.downloadLimitStepsMb) {
      final id = settingsOptionId(attachmentsSettingsOptionIdPrefix, 'wifiLimit$mb');
      final label = mb == 0 ? 'Off' : 'Files up to $mb MB';
      expectTapTargetSemantics(tester, find.bySemanticsIdentifier(id), label: label, identifier: id);
    }
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tapViaSemantics(tester, find.bySemanticsIdentifier('attachmentsSettingsOptionWifiLimit0'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsIdentifier(attachmentsSettingsSheetId), findsNothing);
    expect(settings.getAttachmentsSettings().wifiLimitMb, 0);
    expect(find.text('Off'), findsOneWidget);
    // A limit of a download does not touch the cache.
    expect(cache.trims, isEmpty);

    handle.dispose();
  });

  testWidgets('no size limit trims by the period alone; Clear empties the cache', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    await tester.pumpAndSettle();

    await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentsSettingsSizeLimitId));
    await tester.pumpAndSettle();
    await tapViaSemantics(tester, find.bySemanticsIdentifier('attachmentsSettingsOptionSizeLimit0'));
    await tester.pumpAndSettle();

    expect(find.text('No limit'), findsOneWidget);
    expect(cache.trims, [(const Duration(days: 30), null)]);

    await tapViaSemantics(tester, find.bySemanticsIdentifier(attachmentsSettingsClearId));
    await tester.pumpAndSettle();
    expect(cache.wipes, 1);
    expect(find.text('0 B'), findsOneWidget);

    handle.dispose();
  });
}
