import 'package:test/test.dart';

import 'package:signaling/signaling.dart';

void main() {
  test('decodes the event PortaSwitch sends without counters, and the counters when the SIP server reports them', () {
    final cases = <Map<String, Object?>, MessageSummaryUpdate>{
      {'event': 'message_summary_update', 'messages_waiting': true}: const MessageSummaryUpdate(messagesWaiting: true),
      {
        'event': 'message_summary_update',
        'messages_waiting': true,
        'voice_message': {'new': 2, 'old': 8, 'urgent_new': 0, 'urgent_old': 2},
      }: const MessageSummaryUpdate(
        messagesWaiting: true,
        voiceMessage: SignalingVoiceMessageSummary(newCount: 2, oldCount: 8, urgentNewCount: 0, urgentOldCount: 2),
      ),
    };

    for (final MapEntry(key: json, value: expected) in cases.entries) {
      expect(Event.fromJson(json), expected, reason: '$json');
    }
  });

  test('round-trips through toJson, as the Android hub passes it between isolates', () {
    const events = [
      MessageSummaryUpdate(messagesWaiting: false),
      MessageSummaryUpdate(
        messagesWaiting: true,
        voiceMessage: SignalingVoiceMessageSummary(newCount: 1, oldCount: 0, urgentNewCount: 0, urgentOldCount: 0),
      ),
    ];

    for (final event in events) {
      expect(Event.fromJson(event.toJson()), event);
    }
  });
}
