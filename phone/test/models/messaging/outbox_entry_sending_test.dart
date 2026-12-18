import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

class _Entry implements ThreadOutboxEntry {
  const _Entry({this.isFailed = false, this.failureCode});

  @override
  String get idKey => 'k1';
  @override
  final bool isFailed;
  @override
  final String? failureCode;
  @override
  int get sendAttempts => 0;
  @override
  List<OutboxAttachment> get attachments => const [];
  @override
  DateTime? get createdAt => null;
}

void main() {
  test('an entry on its way is pending, with no failure', () {
    expect(const _Entry().sendingStatus, SendingStatus.pending);
    expect(const _Entry().sendingFailure, isNull);
  });

  test('an entry the outbox gave up on is not sent, with the core refusal when there was one', () {
    const refused = _Entry(isFailed: true, failureCode: 'group_mms_toll_free');
    expect(refused.sendingStatus, SendingStatus.notSent);
    expect(refused.sendingFailure, const ServerRefusal('group_mms_toll_free'));
    expect(const _Entry(isFailed: true).sendingFailure, isNull);
  });
}
