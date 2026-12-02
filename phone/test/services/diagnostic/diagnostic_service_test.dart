import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/services/diagnostic/diagnostic.dart';

/// A strategy that answers with what the test gave it.
class _Strategy implements DiagnosticStrategy {
  @override
  DiagnosticType get type => DiagnosticType.androidCallkeep;

  @override
  Future<Map<String, dynamic>> collectReport({bool includeAdvancedLogs = false}) async => {'isPowerSaveMode': false};
}

/// What the service handed over to be sent.
typedef _Sent = ({String description, String group, String reason, bool fatal, String comment});

void main() {
  late List<_Sent> sent;
  late List<String> shown;

  /// What the person answers the dialog with; null is "cancel".
  DiagnosticReportOptions? answer;

  setUp(() {
    sent = [];
    shown = [];
    answer = const DiagnosticReportOptions(comment: 'it will not call', includeAdvancedLogs: false);
  });

  DiagnosticService build() => DiagnosticServiceImpl(
    strategies: [_Strategy()],
    dialogLauncher: () {
      shown.add('report dialog');
      return answer;
    },
    errorLauncher: () {
      shown.add('report dialog after an error');
      return answer;
    },
    rebootLauncher: () async => shown.add('restart the phone'),
    send:
        ({
          required errorDescription,
          required comment,
          required diagnostics,
          required metadata,
          required extras,
          required errorGroup,
          required reason,
          required isFatal,
        }) async => sent.add((
          description: errorDescription,
          group: errorGroup,
          reason: reason,
          fatal: isFatal,
          comment: comment,
        )),
  );

  Future<void> request(DiagnosticService service, {String? error}) => service.request(
    DiagnosticType.androidCallkeepOnly,
    extras: error == null ? null : {'callId': 'c1', 'error': error},
  );

  test('a call the platform did not start in time is reported without asking, and not as a crash', () async {
    await request(build(), error: 'timeout');

    expect(shown, ['restart the phone']);
    expect(sent, [
      (
        description: 'Call start failed: timeout',
        group: 'AutoReport.AndroidCallKeep.timeout',
        reason: 'Automatic Report via Service',
        fatal: false,
        comment: 'Automatic report: Timeout error',
      ),
    ]);
  });

  test('a report a person chose to send after a refused call is sent at once, under the refusal', () async {
    await request(build(), error: 'maximumCallGroupsReached');

    expect(shown, ['report dialog after an error']);
    expect(sent, [
      (
        description: 'Call start failed: maximumCallGroupsReached',
        group: 'UserReport.AndroidCallKeep.maximumCallGroupsReached',
        reason: 'Manual User Report via Service',
        fatal: true,
        comment: 'it will not call',
      ),
    ]);
  });

  test('a report a person sends on their own keeps its name', () async {
    await request(build());

    expect(shown, ['report dialog']);
    expect(sent.single.description, 'User Feedback / Diagnostic Report');
    expect(sent.single.group, 'UserReport.AndroidCallKeep');
    expect(sent.single.fatal, isTrue);
  });

  test('nothing is sent when the person declines', () async {
    answer = null;

    await request(build(), error: 'internal');

    expect(shown, ['report dialog after an error']);
    expect(sent, isEmpty);
  });

  test('two different refusals are two different groups', () async {
    final service = build();

    await request(service, error: 'internal');
    await request(service, error: 'maximumCallGroupsReached');

    expect(sent.map((report) => report.group).toSet(), hasLength(2));
  });
}
