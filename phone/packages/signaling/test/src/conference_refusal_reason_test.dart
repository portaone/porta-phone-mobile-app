import 'package:test/test.dart';

import 'package:signaling/src/conference_refusal_reason.dart';

void main() {
  test('prefixed reasons keep their family, the diagnostic stays in the raw string', () {
    expect(
      ConferenceRefusalReason.fromReason('room_create_failed: {:error, :timeout}'),
      ConferenceRefusalReason.roomCreateFailed,
    );
    expect(
      ConferenceRefusalReason.fromReason(
        'attach_failed: the AudioBridge plugin could not be attached [458: No such plugin]',
      ),
      ConferenceRefusalReason.attachFailed,
    );
  });

  test('unrecognised and empty reasons map to unknown', () {
    expect(ConferenceRefusalReason.fromReason('something_new'), ConferenceRefusalReason.unknown);
    expect(ConferenceRefusalReason.fromReason('room_create_failed_v2'), ConferenceRefusalReason.unknown);
    expect(ConferenceRefusalReason.fromReason(''), ConferenceRefusalReason.unknown);
  });
}
