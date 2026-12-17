import 'dart:io';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

/// The recordings of calls kept on the phone after their first play, as a
/// manageable [CacheSection]; a cleared recording is fetched again when it is
/// next played.
class CallRecordingsCacheSection implements CacheSection {
  CallRecordingsCacheSection(String basePath) : _directory = Directory(basePath);

  final Directory _directory;

  @override
  String get id => 'callRecordings';

  @override
  String get titleL10n => 'callRecordings_Cache_title';

  @override
  String get descriptionL10n => 'callRecordings_Cache_description';

  @override
  Future<CacheUsage> usage() async => CacheUsage.bytes(await directorySizeBytes(_directory));

  @override
  Future<void> clear() => deleteDirectoryRecursively(_directory);
}
