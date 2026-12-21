import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/services.dart';

import 'cdrs_list_cubit.dart';

/// The calls of the server history that were recorded, for the Recorded
/// filter of Recents.
class RecordedRecentCdrsCubit extends CdrsListCubit {
  RecordedRecentCdrsCubit(
    super.localRepository,
    super.remoteRepository,
    super.syncStateSource,
    this.syncRunner, {
    super.pageSize,
    super.historyWalk,
  });

  final PollingTaskRunner syncRunner;

  /// Runs the app-owned CDR sync now or joins its in-flight cycle.
  Future<void> refresh() => syncRunner.runNow();

  @override
  Future<List<CdrRecord>> queryLocal({DateTime? olderThan}) =>
      localRepository.getHistory(recordedOnly: true, olderThan: olderThan, limit: pageSize);

  @override
  bool matches(CdrRecord cdr) => cdr.recordingId != null;
}
