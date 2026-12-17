import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/session_status/bloc/session_status_cubit.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  group('SessionStatusState issue aggregation', () {
    const warning = SessionIssue(id: SessionIssueId.limitedStandaloneCallMode, severity: SessionIssueSeverity.warning);
    const critical = SessionIssue(
      id: SessionIssueId.limitedStandaloneCallMode,
      severity: SessionIssueSeverity.critical,
    );
    const info = SessionIssue(id: SessionIssueId.limitedStandaloneCallMode, severity: SessionIssueSeverity.info);

    test('topIssue is the most severe issue, none without issues', () {
      for (final (issues, top) in <(List<SessionIssue>, SessionIssue?)>[
        ([], null),
        ([warning], warning),
        ([info, warning, critical], critical),
        ([info, warning], warning),
      ]) {
        final state = SessionStatusState(issues: issues);
        expect(state.hasIssues, issues.isNotEmpty, reason: '$issues');
        expect(state.topIssue, top, reason: '$issues');
      }
    });
  });
}
