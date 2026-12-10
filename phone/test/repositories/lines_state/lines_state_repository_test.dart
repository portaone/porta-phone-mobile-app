import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/lines_state/lines_state_repository.dart';

void main() {
  test('a state equal to the last one is not published again', () async {
    final repository = LinesStateRepositoryInMemoryImpl();
    final published = <LinesState>[];
    final subscription = repository.stateUpdates().listen(published.add);

    final inUse = LinesState(
      mainLines: [
        InUseLineState(callId: 'a', ringingOnly: false),
        IdleLineState(),
      ],
      guestLine: IdleLineState(),
    );
    repository.setState(inUse);
    repository.setState(
      LinesState(
        mainLines: [
          InUseLineState(callId: 'a', ringingOnly: false),
          IdleLineState(),
        ],
        guestLine: IdleLineState(),
      ),
    );
    repository.setState(LinesState(mainLines: [IdleLineState(), IdleLineState()], guestLine: IdleLineState()));
    await Future<void>.delayed(Duration.zero);

    expect(published, hasLength(2));
    expect(repository.getState().mainLines.first, isA<IdleLineState>());
    await subscription.cancel();
  });
}
