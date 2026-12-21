import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

part 'attachments_settings_state.dart';

part 'attachments_settings_cubit.freezed.dart';

final _logger = Logger('AttachmentsSettingsCubit');

/// Keeps this device's choice about the files of received messages - what is
/// fetched ahead on each network and the two thresholds of the cache - and
/// measures and clears the cache of attachments; the view only renders
/// [AttachmentsSettingsState].
class AttachmentsSettingsCubit extends Cubit<AttachmentsSettingsState> {
  AttachmentsSettingsCubit({
    required AttachmentsSettingsRepository settingsRepository,
    required AttachmentsRepository attachmentsRepository,
  }) : _settingsRepository = settingsRepository,
       _attachmentsRepository = attachmentsRepository,
       super(AttachmentsSettingsState(settings: settingsRepository.getAttachmentsSettings())) {
    _measure();
  }

  final AttachmentsSettingsRepository _settingsRepository;
  final AttachmentsRepository _attachmentsRepository;

  /// Keeps [settings] as this device's choice. A changed threshold of the
  /// cache brings it within at once, and the cache is measured again.
  Future<void> setSettings(AttachmentsSettings settings) async {
    final before = state.settings;
    if (settings == before) return;

    emit(state.copyWith(settings: settings));
    try {
      await _settingsRepository.setAttachmentsSettings(settings);
    } catch (e, st) {
      _logger.warning('Failed to keep the attachments settings', e, st);
    }

    if (settings.keepDays == before.keepDays && settings.cacheLimitMb == before.cacheLimitMb) return;
    if (!isClosed) emit(state.copyWith(measuring: true, measureFailed: false));
    try {
      await _attachmentsRepository.trim(unusedFor: settings.keepFor, maxBytes: settings.cacheLimitBytes);
    } catch (e) {
      // The type alone: a failure of the file system names a path, whose file name is an id.
      _logger.warning('Failed to trim the attachments cache: ${e.runtimeType}');
    }
    await _measure();
  }

  /// Removes every file of the cache; each is downloaded again when it is
  /// shown or opened.
  Future<void> clear() async {
    if (state.clearing) return;
    emit(state.copyWith(clearing: true, cacheUsage: null, measuring: true, measureFailed: false));
    try {
      await _attachmentsRepository.wipe();
    } catch (e) {
      // The type alone: a failure of the file system names a path, whose file name is an id.
      _logger.warning('Failed to clear the attachments cache: ${e.runtimeType}');
    }
    // Stays clearing through the measure, so Clear cannot start a second
    // one while the new size is not known.
    await _measure();
    if (!isClosed) emit(state.copyWith(clearing: false));
  }

  Future<void> _measure() async {
    try {
      final usage = await _attachmentsRepository.usage();
      if (!isClosed) emit(state.copyWith(cacheUsage: usage, measuring: false, measureFailed: false));
    } catch (e) {
      // The type alone: a failure of the file system names a path, whose file name is an id.
      _logger.warning('Failed to measure the attachments cache: ${e.runtimeType}');
      if (!isClosed) emit(state.copyWith(cacheUsage: null, measuring: false, measureFailed: true));
    }
  }
}
