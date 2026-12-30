import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

final _logger = Logger('UserSessionCleanupResolver');

/// Contract for resolving the cleanup of the user session.
abstract interface class UserSessionCleanupResolver {
  Future<void> resolve();
}

/// Implementation of [UserSessionCleanupResolver] that delegates cleanup logic
/// to specific repositories and the application database.
class RepositoryUserSessionCleanupResolver implements UserSessionCleanupResolver {
  const RepositoryUserSessionCleanupResolver({
    required this.systemInfoRepository,
    required this.registerStatusRepository,
    required this.presenceSettingsRepository,
    required this.queuedTerminationRequestsRepository,
    required this.activeMainTabRepository,
    required this.activeRecentsVisibilityFilterRepository,
    required this.activeContactsListRepository,
    required this.audioProcessingSettingsRepository,
    required this.encodingPresetRepository,
    required this.iceSettingsRepository,
    required this.callAudioSettingsRepository,
    required this.attachmentsSettingsRepository,
    required this.incomingCallTypeRepository,
    required this.peerConnectionSettingsRepository,
    required this.videoCapturingSettingsRepository,
    required this.encodingSettingsRepository,
    required this.localeRepository,
    required this.themeModeRepository,
    required this.userLocalDatasource,
    required this.appDatabase,
    this.attachmentFolders = const [],
    this.attachmentsCachePath,
    this.wipeAttachmentsCache = AttachmentsRepository.wipeFolder,
  });

  final SystemInfoRepository systemInfoRepository;
  final RegisterStatusRepository registerStatusRepository;
  final PresenceSettingsRepository presenceSettingsRepository;
  final QueuedTerminationRequestsRepository queuedTerminationRequestsRepository;
  final ActiveMainTabRepository activeMainTabRepository;
  final ActiveRecentsVisibilityFilterRepository activeRecentsVisibilityFilterRepository;
  final ActiveContactsListRepository activeContactsListRepository;
  final AudioProcessingSettingsRepository audioProcessingSettingsRepository;
  final EncodingPresetRepository encodingPresetRepository;
  final IceSettingsRepository iceSettingsRepository;
  final CallAudioSettingsRepository callAudioSettingsRepository;
  final AttachmentsSettingsRepository attachmentsSettingsRepository;
  final IncomingCallTypeRepository incomingCallTypeRepository;
  final PeerConnectionSettingsRepository peerConnectionSettingsRepository;
  final VideoCapturingSettingsRepository videoCapturingSettingsRepository;
  final EncodingSettingsRepository encodingSettingsRepository;
  final LocaleRepository localeRepository;
  final ThemeModeRepository themeModeRepository;
  final UserLocalDatasource userLocalDatasource;
  final AppDatabase appDatabase;

  /// The folders of the files of messages - those not sent yet and those
  /// downloaded - which belong to the user signing out as the rows do.
  final List<String> attachmentFolders;

  /// The folder of the downloaded files of messages, which also holds the
  /// player's cache: emptied through [wipeAttachmentsCache], since that cache
  /// stays open in the process and its folder is not to be removed from
  /// outside.
  final String? attachmentsCachePath;
  final Future<void> Function(String root) wipeAttachmentsCache;

  @override
  Future<void> resolve() async {
    // Orchestrate parallel cleanup across all repositories using a "Best Effort" strategy.
    // The .suppressError() extension ensures that a failure in a single repository
    // does not abort the collective cleanup, maintaining maximum state consistency
    // during the teardown sequence.
    await Future.wait([
      systemInfoRepository.clear().suppressError('systemInfoRepository'),
      registerStatusRepository.clear().suppressError('registerStatusRepository'),
      presenceSettingsRepository.clear().suppressError('presenceSettingsRepository'),
      queuedTerminationRequestsRepository.clear().suppressError('queuedTerminationRequestsRepository'),
      activeMainTabRepository.clear().suppressError('activeMainTabRepository'),
      activeRecentsVisibilityFilterRepository.clear().suppressError('activeRecentsVisibilityFilterRepository'),
      activeContactsListRepository.clear().suppressError('activeContactsListRepository'),
      audioProcessingSettingsRepository.clear().suppressError('audioProcessingSettingsRepository'),
      encodingPresetRepository.clear().suppressError('encodingPresetRepository'),
      iceSettingsRepository.clear().suppressError('iceSettingsRepository'),
      callAudioSettingsRepository.clear().suppressError('callAudioSettingsRepository'),
      attachmentsSettingsRepository.clear().suppressError('attachmentsSettingsRepository'),
      incomingCallTypeRepository.clear().suppressError('incomingCallTypeRepository'),
      peerConnectionSettingsRepository.clear().suppressError('peerConnectionSettingsRepository'),
      videoCapturingSettingsRepository.clear().suppressError('videoCapturingSettingsRepository'),
      encodingSettingsRepository.clear().suppressError('encodingSettingsRepository'),
      userLocalDatasource.clear().suppressError('userRepository'),
      localeRepository.clear().suppressError('localeRepository'),
      themeModeRepository.clear().suppressError('themeModeRepository'),
    ]);

    // Finalize the teardown by decommissioning the local database.
    // Wrapped in a try-catch block to ensure the logout sequence completes
    // regardless of potential storage corruption or file access issues.
    try {
      await appDatabase.deleteEverything();
    } catch (e, st) {
      _logger.severe('Failed to clear AppDatabase', e, st);
    }

    for (final path in attachmentFolders) {
      await _deleteFolder(path).suppressError('attachments folder');
    }
    final cachePath = attachmentsCachePath;
    if (cachePath != null) await wipeAttachmentsCache(cachePath).suppressError('attachments cache');
  }

  Future<void> _deleteFolder(String path) async {
    final folder = Directory(path);
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}

/// Extension to handle errors gracefully for cleanup tasks, ensuring
/// the "Best Effort" strategy for the teardown process.
extension _SafeFuture on Future<void> {
  Future<void> suppressError(String name) async {
    try {
      await this;
    } catch (e, st) {
      _logger.warning('Failed to clear $name', e, st);
    }
  }
}
