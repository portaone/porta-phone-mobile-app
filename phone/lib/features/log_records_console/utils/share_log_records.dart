import 'dart:io';

import 'package:path/path.dart' show join;
import 'package:share_plus/share_plus.dart';

import 'package:webtrit_phone/utils/utils.dart';

/// Shares [logRecords] as the file [name], with [attachments] beside it. The caller
/// passes only files that exist: [LogFiles.attachments] lists them so.
Future<ShareResult> shareLogRecords(
  List<String> logRecords, {
  required String name,
  List<({String path, String name})> attachments = const [],
}) async {
  final temporaryPath = await getTemporaryPath();
  final logRecordsPath = join(temporaryPath, name);
  final logRecordsFile = File(logRecordsPath);

  final logRecordsSink = logRecordsFile.openWrite();
  for (final logRecord in logRecords) {
    logRecordsSink.writeln(logRecord);
  }
  await logRecordsSink.close();

  final files = <XFile>[XFile(logRecordsPath, mimeType: 'text/plain', name: name)];

  for (final attachment in attachments) {
    files.add(XFile(attachment.path, mimeType: 'text/plain', name: attachment.name));
  }

  try {
    return await SharePlus.instance.share(ShareParams(files: files));
  } finally {
    if (await logRecordsFile.exists()) {
      await logRecordsFile.delete();
    }
  }
}
