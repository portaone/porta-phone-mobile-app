import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:mocktail/mocktail.dart';
import 'package:async/async.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

import '../mocks/mocks.dart';
import '../helpers/helpers.dart';

class _StubSessionRepository extends Mock implements SessionRepository {
  _StubSessionRepository(this._session);

  final Session _session;

  @override
  Session getCurrent() => _session;
}

void main() {
  late MockAppThemes mockAppThemes;
  late MockSystemInfoRepository mockSystemInfoRepository;
  late MockRemoteConfigService mockRemoteConfigService;
  late MockRemoteConfigSnapshot mockSnapshot;
  late FeatureAccessStreamFactory factory;

  late StreamController<WebtritSystemInfo> systemInfoController;
  late StreamController<RemoteConfigSnapshot> remoteConfigController;

  setUpAll(() {
    registerFallbackValue(FetchPolicy.cacheOnly);
    registerFallbackValue(createMockSystemInfo());
  });

  setUp(() {
    mockAppThemes = MockAppThemes();
    mockSystemInfoRepository = MockSystemInfoRepository();
    mockRemoteConfigService = MockRemoteConfigService();
    mockSnapshot = MockRemoteConfigSnapshot();

    systemInfoController = StreamController<WebtritSystemInfo>.broadcast();
    remoteConfigController = StreamController<RemoteConfigSnapshot>.broadcast();

    final mockAppConfig = createMockAppConfig();
    final mockTermsResource = createMockTermsResource();

    when(() => mockAppThemes.appConfig).thenReturn(mockAppConfig);
    when(() => mockAppThemes.embeddedResources).thenReturn([mockTermsResource]);

    when(() => mockRemoteConfigService.snapshot).thenReturn(mockSnapshot);
    when(() => mockRemoteConfigService.startupSnapshot).thenReturn(mockSnapshot);
    when(() => mockRemoteConfigService.onConfigUpdated).thenAnswer((_) => remoteConfigController.stream);
    when(() => mockSnapshot.getBool(any())).thenReturn(null);

    when(() => mockSystemInfoRepository.infoStream).thenAnswer((_) => systemInfoController.stream);

    factory = FeatureAccessStreamFactory(
      appThemes: mockAppThemes,
      systemInfoRepository: mockSystemInfoRepository,
      remoteConfigService: mockRemoteConfigService,
      appPreferences: MockAppPreferences(),
      sessionRepository: _StubSessionRepository(const Session()),
    );
  });

  tearDown(() {
    systemInfoController.close();
    remoteConfigController.close();
  });

  group('FeatureAccessStreamFactory', () {
    test('getInitialSnapshot fetches from cache and uses current remote snapshot', () async {
      final cachedSystemInfo = createMockSystemInfo();

      when(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly))
          .thenAnswer((_) async => cachedSystemInfo);

      final result = await factory.getInitialSnapshot();

      expect(result, isA<FeatureAccess>());
      verify(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly)).called(1);
    });

    test('create() emits update when SystemInfo stream emits', () async {
      final cachedSystemInfo = createMockSystemInfo();
      final newSystemInfo = createMockSystemInfo();

      when(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly))
          .thenAnswer((_) async => cachedSystemInfo);

      final stream = factory.create();
      final queue = StreamQueue(stream);

      await queue.next;

      systemInfoController.add(newSystemInfo);

      final secondEmission = await queue.next;
      expect(secondEmission, isA<FeatureAccess>());

      await queue.cancel();
    });

    test('create() emits update when RemoteConfig stream emits', () async {
      final cachedSystemInfo = createMockSystemInfo();
      final newRemoteSnapshot = MockRemoteConfigSnapshot();
      when(() => newRemoteSnapshot.getBool(any())).thenReturn(true);

      when(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly))
          .thenAnswer((_) async => cachedSystemInfo);

      final stream = factory.create();
      final queue = StreamQueue(stream);

      await queue.next;

      remoteConfigController.add(newRemoteSnapshot);

      final secondEmission = await queue.next;
      expect(secondEmission, isA<FeatureAccess>());
      expect(secondEmission.overrides.isVideoCallEnabled, isTrue);

      await queue.cancel();
    });

    test('create() handles missing SystemInfo (null cache) gracefully', () async {
      when(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly))
          .thenAnswer((_) async => null);
      when(() => mockSnapshot.getBool(any())).thenReturn(true);

      final stream = factory.create();
      final queue = StreamQueue(stream);

      final result = await queue.next;

      expect(result, isA<FeatureAccess>());
      expect(result.coreSupport.supportsVoicemail, isFalse);
      expect(result.overrides.isVideoCallEnabled, isTrue);

      await queue.cancel();
    });
  });

  test(
    'create() takes monitorCheckInterval from RemoteConfig, zero disables, invalid or out of bounds is ignored',
    () async {
      when(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly))
          .thenAnswer((_) async => createMockSystemInfo());

      final queue = StreamQueue(factory.create());
      await queue.next;

      for (final (value, override, logging) in <(String, Duration?, Duration?)>[
        ('30', const Duration(seconds: 30), const Duration(seconds: 30)),
        ('0', Duration.zero, Duration.zero),
        ('invalid_string', null, const Duration(seconds: 15)),
        ('-1', null, null),
        ('3601', null, null),
      ]) {
        final newRemoteSnapshot = MockRemoteConfigSnapshot();
        when(() => newRemoteSnapshot.getString('feature_monitor_check_interval_sec')).thenReturn(value);
        when(() => newRemoteSnapshot.getBool(any())).thenReturn(null);

        remoteConfigController.add(newRemoteSnapshot);
        final emission = await queue.next;

        expect(emission.overrides.monitorCheckInterval, override, reason: value);
        if (logging != null) expect(emission.loggingConfig.monitorCheckInterval, logging, reason: value);
      }

      await queue.cancel();
    },
  );

  test('create() propagates logLevel from RemoteConfig', () async {
    final cachedSystemInfo = createMockSystemInfo();
    final newRemoteSnapshot = MockRemoteConfigSnapshot();

    when(() => newRemoteSnapshot.getString('feature_log_level')).thenReturn('WARNING');
    when(() => newRemoteSnapshot.getBool(any())).thenReturn(null);

    when(() => mockSystemInfoRepository.getSystemInfo(fetchPolicy: FetchPolicy.cacheOnly))
        .thenAnswer((_) async => cachedSystemInfo);

    final stream = factory.create();
    final queue = StreamQueue(stream);

    await queue.next;

    remoteConfigController.add(newRemoteSnapshot);

    final secondEmission = await queue.next;

    expect(secondEmission.overrides.logLevel, Level.WARNING);
    expect(secondEmission.loggingConfig.logLevel, Level.WARNING);

    await queue.cancel();
  });
}
