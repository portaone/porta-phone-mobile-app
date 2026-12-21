import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/features/attachments_settings/attachments_settings.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../../mocks/mock_app_preferences.dart';

void main() {
  late Directory root;
  late AttachmentsRepository cache;
  late AttachmentsSettingsRepository settings;

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachments_settings_cubit_test_');
    cache = AttachmentsRepository.withLinks('${root.path}/cache', AttachmentLinks((ids) async => {}));
    settings = AttachmentsSettingsRepositoryPrefsImpl(MockAppPreferences());
  });

  tearDown(() {
    cache.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  File put(String name, int size, {Duration ago = Duration.zero}) {
    final file = File('${root.path}/cache/$name')..createSync(recursive: true);
    file.writeAsBytesSync(List.filled(size, 0));
    file.setLastModifiedSync(DateTime.now().subtract(ago));
    return file;
  }

  Future<AttachmentsSettingsCubit> opened() async {
    final cubit = AttachmentsSettingsCubit(settingsRepository: settings, attachmentsRepository: cache);
    await cubit.stream.firstWhere((state) => state.cacheBytes != null);
    return cubit;
  }

  test('opens with this device choice and the size of the cache', () async {
    put('a', 100);
    put('a.thumb', 20);
    await settings.setAttachmentsSettings(const AttachmentsSettings(wifiLimitMb: 50));

    final cubit = await opened();

    expect(cubit.state.settings, const AttachmentsSettings(wifiLimitMb: 50));
    expect(cubit.state.cacheBytes, 120);
    // With no database to tell the files apart, all of it is left over.
    expect(cubit.state.cacheUsage?.parts, [AttachmentsCachePart.other]);
    await cubit.close();
  });

  test('a limit of a download is kept and leaves the cache alone', () async {
    final old = put('old', 10, ago: const Duration(days: 40));
    final cubit = await opened();

    await cubit.setSettings(cubit.state.settings.copyWith(mobileLimitMb: 0));

    expect(settings.getAttachmentsSettings().mobileLimitMb, 0);
    expect(old.existsSync(), isTrue);
    await cubit.close();
  });

  test('a shorter period brings the cache within it at once, and the size is measured again', () async {
    put('old', 10, ago: const Duration(days: 8));
    put('new', 5);
    final cubit = await opened();
    expect(cubit.state.cacheBytes, 15);

    await cubit.setSettings(cubit.state.settings.copyWith(keepDays: 7));

    expect(settings.getAttachmentsSettings().keepDays, 7);
    expect(cubit.state.cacheBytes, 5);
    await cubit.close();
  });

  test('while the cache is measured again, the last measure stays and only says it is being measured', () async {
    put('old', 10, ago: const Duration(days: 8));
    put('new', 5);
    final cubit = await opened();
    final states = <AttachmentsSettingsState>[];
    final listening = cubit.stream.listen(states.add);

    await cubit.setSettings(cubit.state.settings.copyWith(keepDays: 7));
    await listening.cancel();

    // Never a state with no usage: the chart under it would collapse and the rows move.
    expect(states.where((state) => state.cacheUsage == null), isEmpty);
    expect(states.where((state) => state.measuring).map((state) => state.cacheBytes), [15]);
    expect(cubit.state.measuring, isFalse);
    expect(cubit.state.cacheBytes, 5);
    await cubit.close();
  });

  test('a smaller size limit removes what was used longest ago', () async {
    put('older', AttachmentsSettings.megabyte, ago: const Duration(days: 2));
    put('newer', AttachmentsSettings.megabyte, ago: const Duration(days: 1));
    final cubit = await opened();

    // No step of the screen is this small: a megabyte stands for any limit.
    await cubit.setSettings(cubit.state.settings.copyWith(cacheLimitMb: 1));

    expect(File('${root.path}/cache/older').existsSync(), isFalse);
    expect(cubit.state.cacheBytes, AttachmentsSettings.megabyte);
    await cubit.close();
  });

  test('clearing empties the cache and shows it empty', () async {
    put('a', 100);
    final cubit = await opened();

    await cubit.clear();

    expect(cubit.state.cacheBytes, 0);
    expect(cubit.state.clearing, isFalse);
    await cubit.close();
  });
}
