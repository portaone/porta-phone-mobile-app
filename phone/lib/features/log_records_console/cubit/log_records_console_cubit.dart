import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../utils/utils.dart';

part 'log_records_console_state.dart';

class LogRecordsConsoleCubit extends Cubit<LogRecordsConsoleState> {
  LogRecordsConsoleCubit({
    required this.logRecordsRepository,
    required this.packageInfo,
    required this.appInfo,
    required this.dateFormat,
    required this.exportFilenamePrefix,
    this.logFiles,
  }) : super(const LogRecordsConsoleStateInitial());

  final LogRecordsRepository logRecordsRepository;
  final PackageInfo packageInfo;
  final AppInfo appInfo;
  final DateFormat dateFormat;
  final String exportFilenamePrefix;

  /// The app's log files; null where there are none (web), and the export then
  /// holds only the records.
  final LogFiles? logFiles;

  /// The records are read and shared while the screen may be left, which
  /// closes this cubit. What comes back then has nowhere to go.
  @override
  void emit(LogRecordsConsoleState state) {
    if (isClosed) return;
    super.emit(state);
  }

  void load() async {
    emit(const LogRecordsConsoleStateLoading());
    try {
      final logRecords = await logRecordsRepository.getLogRecords();
      emit(LogRecordsConsoleStateSuccess(logRecords));
    } catch (error) {
      emit(LogRecordsConsoleStateFailure(error));
    }
  }

  void clear() async {
    emit(const LogRecordsConsoleStateLoading());
    logRecordsRepository.clear();
    emit(const LogRecordsConsoleStateSuccess([]));
  }

  Future<void> share() async {
    final state = this.state as LogRecordsConsoleStateSuccess;

    emit(state.copyWith(isSharing: true));
    try {
      final time = DateTime.now();
      final name = '$exportFilenamePrefix(${dateFormat.format(time)}).log';
      await shareLogRecords(
        state.logRecords,
        name: name,
        attachments: [
          for (final file in await logFiles?.attachments() ?? const <({String path, String label})>[])
            (path: file.path, name: '${file.label}_$name'),
        ],
      );
    } finally {
      emit(state.copyWith(isSharing: false));
    }
  }
}
