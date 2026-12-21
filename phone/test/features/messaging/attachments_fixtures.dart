import 'package:api/api.dart' as api;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// The attachments of stored messages under [root], with a core that gives
/// no link unless [links] says otherwise.
AttachmentsRepository attachmentsRepositoryAt(
  String root, {
  Future<Map<String, AttachmentLink>> Function(List<String> ids)? links,
  http.Client? httpClient,
}) {
  return AttachmentsRepository.withLinks(root, links ?? (_) async => const {}, httpClient: httpClient);
}

/// The attachments of unsent messages over [db], their files under
/// [filesPath]. Its core answers every request with a server fault: a test
/// that uploads overrides the upload.
AttachmentsOutboxRepository attachmentsOutboxRepositoryAt(
  AppDatabase db,
  String filesPath,
  AttachmentsRepository attachments,
) {
  return AttachmentsOutboxRepository(
    appDatabase: db,
    apiClient: unreachableCore(),
    token: 'token',
    filesPath: filesPath,
    attachmentsRepository: attachments,
  );
}

/// The attachments of unsent messages for a test whose messages carry no
/// files: its folders are never read or written.
AttachmentsOutboxRepository attachmentsOutboxRepositoryWithoutFiles(AppDatabase db) {
  const nowhere = '/nonexistent';
  return attachmentsOutboxRepositoryAt(db, nowhere, attachmentsRepositoryAt(nowhere));
}

/// An API client whose core answers 500 to everything.
api.WebtritApiClient unreachableCore() {
  return api.WebtritApiClient.inner(
    Uri.parse('http://core.test'),
    '',
    httpClient: MockClient((_) async => http.Response('', 500)),
  );
}
