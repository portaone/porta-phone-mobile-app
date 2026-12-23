import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:pub_semver/pub_semver.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockPackageInfo extends Mock implements PackageInfo {}

class _MockDeviceInfo extends Mock implements DeviceInfo {}

class _MockAppInfo extends Mock implements AppInfo {}

class _MockSecureStorage extends Mock implements SecureStorage {}

class _MockUserLocalDatasource extends Mock implements UserLocalDatasource {}

class _MockFeatureAccess extends Mock implements FeatureAccess {}

void main() {
  late _MockPackageInfo packageInfo;
  late _MockDeviceInfo deviceInfo;
  late _MockAppInfo appInfo;

  setUp(() {
    packageInfo = _MockPackageInfo();
    deviceInfo = _MockDeviceInfo();
    appInfo = _MockAppInfo();

    when(() => packageInfo.appName).thenReturn('PortaPhone');
    when(() => appInfo.version).thenReturn(Version(1, 8, 2));
    when(() => deviceInfo.model).thenReturn('iPhone');
    when(() => deviceInfo.displayName).thenReturn('iPhone 13 mini');
    when(() => deviceInfo.systemName).thenReturn('iOS');
    when(() => deviceInfo.systemVersion).thenReturn('17.4');
  });

  test('buildUserAgent names the app build and the device by its marketing name', () {
    expect(
      DefaultAppMetadataProvider.buildUserAgent(packageInfo, appInfo, deviceInfo),
      equals('PortaPhone/1.8.2 (iPhone 13 mini; iOS: 17.4)'),
    );
  });

  test('buildUserAgent names the device by its model where no marketing name is known', () {
    when(() => deviceInfo.displayName).thenReturn(null);

    expect(
      DefaultAppMetadataProvider.buildUserAgent(packageInfo, appInfo, deviceInfo),
      equals('PortaPhone/1.8.2 (iPhone; iOS: 17.4)'),
    );
  });

  test('buildUserAgent escapes a device name the User-Agent comment could not carry', () {
    when(() => deviceInfo.displayName).thenReturn('Lenovo Tab M8 (4th Gen); Wi-Fi');

    expect(
      DefaultAppMetadataProvider.buildUserAgent(packageInfo, appInfo, deviceInfo),
      equals('PortaPhone/1.8.2 (Lenovo Tab M8 [4th Gen], Wi-Fi; iOS: 17.4)'),
    );
  });

  test('the log labels name the embedded pages without the parameters of their addresses', () async {
    when(() => packageInfo.version).thenReturn('1.8.2');
    when(() => packageInfo.packageName).thenReturn('com.example');
    when(() => packageInfo.buildNumber).thenReturn('1');
    when(() => appInfo.identifier).thenReturn('id');
    when(() => deviceInfo.manufacturer).thenReturn('Apple');
    final featureAccess = _MockFeatureAccess();
    when(() => featureAccess.embeddedConfig).thenReturn(
      EmbeddedConfig([
        EmbeddedData(
          id: 'a',
          reconnectStrategy: ReconnectStrategy.none,
          uri: Uri.parse('https://a.example.com/page?access=secret#auth=secret'),
        ),
        EmbeddedData(id: 'b', reconnectStrategy: ReconnectStrategy.none, uri: Uri.parse('https://b.example.com/')),
      ]),
    );

    final provider = await DefaultAppMetadataProvider.init(
      packageInfo,
      deviceInfo,
      appInfo,
      _MockSecureStorage(),
      featureAccess: featureAccess,
    );

    expect(provider.logLabels['embeddedUrls'], 'https://a.example.com/page, https://b.example.com/');
  });

  group('logIdentity', () {
    late _MockSecureStorage storage;
    late _MockUserLocalDatasource userInfo;

    setUp(() {
      storage = _MockSecureStorage();
      userInfo = _MockUserLocalDatasource();
      when(storage.readUserId).thenReturn('1001193');
      when(storage.readTenantId).thenReturn('t1');
      when(userInfo.getInfo).thenReturn(
        const UserInfo(
          numbers: Numbers(main: '555006', ext: '106', additional: ['555106']),
        ),
      );
    });

    Future<AppMetadataProvider> provider({UserLocalDatasource? userLocalDatasource}) => DefaultAppMetadataProvider.init(
      packageInfo,
      deviceInfo,
      appInfo,
      storage,
      userLocalDatasource: userLocalDatasource,
    );

    test('is nobody while there is no session', () async {
      when(storage.readToken).thenReturn(null);

      expect((await provider(userLocalDatasource: userInfo)).logIdentity, isNull);
    });

    test('is the user of the session, with the numbers of the cached user info', () async {
      when(storage.readToken).thenReturn('x');

      expect((await provider(userLocalDatasource: userInfo)).logIdentity, (
        userId: '1001193',
        tenantId: 't1',
        numbers: const Numbers(main: '555006', ext: '106', additional: ['555106']),
      ));
    });

    test('has no numbers before the user info is cached', () async {
      when(storage.readToken).thenReturn('x');
      when(userInfo.getInfo).thenReturn(null);

      expect((await provider(userLocalDatasource: userInfo)).logIdentity?.numbers, isNull);
      expect((await provider()).logIdentity, (userId: '1001193', tenantId: 't1', numbers: null));
    });
  });
}
