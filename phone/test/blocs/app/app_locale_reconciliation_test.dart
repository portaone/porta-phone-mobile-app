import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:pub_semver/pub_semver.dart';

import 'package:webtrit_phone/blocs/app/app_bloc.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/resolvers/resolvers.dart';

class _MockUserAgreementStatusRepository extends Mock implements UserAgreementStatusRepository {}

class _MockContactsAgreementStatusRepository extends Mock implements ContactsAgreementStatusRepository {}

class _MockSessionRepository extends Mock implements SessionRepository {}

class _MockLocaleRepository extends Mock implements LocaleRepository {}

class _MockThemeModeRepository extends Mock implements ThemeModeRepository {}

class _MockSystemInfoRepository extends Mock implements SystemInfoRepository {}

class _MockUserSessionCleanupResolver extends Mock implements UserSessionCleanupResolver {}

class _MockAppInfo extends Mock implements AppInfo {}

void main() {
  late _MockUserAgreementStatusRepository userAgreementStatusRepository;
  late _MockContactsAgreementStatusRepository contactsAgreementStatusRepository;
  late _MockSessionRepository sessionRepository;
  late _MockLocaleRepository localeRepository;
  late _MockThemeModeRepository themeModeRepository;
  late _MockSystemInfoRepository systemInfoRepository;
  late _MockUserSessionCleanupResolver userSessionCleanupResolver;
  late _MockAppInfo appInfo;
  late StreamController<WebtritSystemInfo> infoStreamController;

  setUpAll(() {
    registerFallbackValue(FetchPolicy.cacheFirst);
  });

  setUp(() {
    userAgreementStatusRepository = _MockUserAgreementStatusRepository();
    contactsAgreementStatusRepository = _MockContactsAgreementStatusRepository();
    sessionRepository = _MockSessionRepository();
    localeRepository = _MockLocaleRepository();
    themeModeRepository = _MockThemeModeRepository();
    systemInfoRepository = _MockSystemInfoRepository();
    userSessionCleanupResolver = _MockUserSessionCleanupResolver();
    appInfo = _MockAppInfo();
    infoStreamController = StreamController<WebtritSystemInfo>.broadcast();

    when(() => sessionRepository.getCurrent()).thenReturn(const Session());
    when(() => themeModeRepository.getThemeMode()).thenReturn(ThemeMode.system);
    when(() => userAgreementStatusRepository.getUserAgreementStatus()).thenReturn(AgreementStatus.accepted);
    when(() => contactsAgreementStatusRepository.getContactsAgreementStatus()).thenReturn(AgreementStatus.accepted);
    when(() => appInfo.version).thenReturn(Version(1, 0, 0));

    when(() => systemInfoRepository.infoStream).thenAnswer((_) => infoStreamController.stream);
    when(() => systemInfoRepository.getSystemInfo(fetchPolicy: any(named: 'fetchPolicy')))
        .thenAnswer((_) async => null);
  });

  tearDown(() async {
    await infoStreamController.close();
  });

  AppBloc buildBloc({required Locale persisted, required List<Locale> supportedLocales}) {
    when(() => localeRepository.getLocale()).thenReturn(persisted);
    return AppBloc(
      userAgreementStatusRepository: userAgreementStatusRepository,
      contactsAgreementStatusRepository: contactsAgreementStatusRepository,
      sessionRepository: sessionRepository,
      localeRepository: localeRepository,
      themeModeRepository: themeModeRepository,
      systemInfoRepository: systemInfoRepository,
      userSessionCleanupResolver: userSessionCleanupResolver,
      appInfo: appInfo,
      appCompatibilityResolver: const DefaultAppCompatibilityResolver(),
      deleteFcmToken: () async {},
      supportedLocales: supportedLocales,
    );
  }

  test('the initial locale is reconciled against the supported locales', () {
    const en = Locale('en');
    const uk = Locale('uk');
    const it = Locale('it');
    const followSystem = LocaleExtension.defaultNull;

    for (final (persisted, supportedLocales, locale, effectiveLocale, why)
        in <(Locale, List<Locale>, Locale, Matcher?, String)>[
          (en, [en, uk], en, null, 'keeps the persisted locale when it is still supported'),
          (
            en,
            [uk, it],
            followSystem,
            isNull,
            'falls back to default when the persisted locale is no longer supported',
          ),
          (followSystem, [uk, it], followSystem, null, 'keeps follow-system untouched with multiple languages'),
          (en, [uk], uk, equals(uk), 'pins to the only supported language when the persisted locale differs'),
          (followSystem, [uk], uk, null, 'pins to the only supported language even when following the system'),
          (en, [], en, null, 'treats an empty supported list as unrestricted and keeps the persisted locale'),
        ]) {
      final bloc = buildBloc(persisted: persisted, supportedLocales: supportedLocales);
      addTearDown(bloc.close);

      expect(bloc.state.locale, locale, reason: why);
      if (effectiveLocale != null) expect(bloc.state.effectiveLocale, effectiveLocale, reason: why);
    }
  });
}
