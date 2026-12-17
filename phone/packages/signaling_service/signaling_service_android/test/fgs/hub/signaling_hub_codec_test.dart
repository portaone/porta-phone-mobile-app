import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';

import 'package:signaling_service_android/src/fgs/hub/signaling_hub_codec.dart';

final _kHandshake = StateHandshake(
  keepaliveInterval: const Duration(seconds: 30),
  timestamp: 1705322000000,
  registration: const Registration(status: RegistrationStatus.registered),
  lines: const [],
  presenceInfos: const [],
  dialogInfos: const [],
  guestLine: null,
);

T _roundtrip<T extends SignalingModuleEvent>(T event) {
  final encoded = encodeHubEvent(event);
  expect(encoded, isNotNull);
  final decoded = decodeHubEvent(encoded);
  expect(decoded, isA<T>());
  return decoded as T;
}

void main() {
  test('stateless events encode to their tag and decode back', () {
    final cases = <SignalingModuleEvent, String>{
      SignalingConnecting(): 'connecting',
      SignalingConnected(): 'connected',
      SignalingDisconnecting(): 'disconnecting',
    };

    for (final MapEntry(key: event, value: tag) in cases.entries) {
      expect(encodeHubEvent(event), equals([tag]));
      expect(decodeHubEvent(encodeHubEvent(event)).runtimeType, event.runtimeType);
    }
  });

  test('SignalingConnectionFailed encodes the error as a string and keeps isRepeated and the delay', () {
    final event = SignalingConnectionFailed(
      error: Exception('socket timeout'),
      isRepeated: false,
      recommendedReconnectDelay: const Duration(seconds: 3),
    );
    final encoded = encodeHubEvent(event);
    expect(encoded[0], 'connection_failed');
    expect(encoded[1], event.error.toString());
    expect(encoded[2], false);
    expect(encoded[3], 3000);

    for (final isRepeated in [false, true]) {
      const delay = Duration(seconds: 5);
      final decoded = _roundtrip(
        SignalingConnectionFailed(
          error: Exception('TLS error'),
          isRepeated: isRepeated,
          recommendedReconnectDelay: delay,
        ),
      );
      expect(decoded.isRepeated, isRepeated);
      expect(decoded.recommendedReconnectDelay, delay);
      // The original type information is lost.
      expect(decoded.error, isA<String>());
    }
  });

  group('SignalingHubCodec -- SignalingDisconnected', () {
    test('encodes knownCode as enum name, not index, and keeps every value', () {
      final encoded = encodeHubEvent(
        SignalingDisconnected(
          code: 1000,
          reason: null,
          knownCode: SignalingDisconnectCode.normalClosure,
          recommendedReconnectDelay: const Duration(seconds: 3),
        ),
      );
      expect(encoded[3], 'normalClosure');

      for (final knownCode in SignalingDisconnectCode.values) {
        final decoded = _roundtrip(
          SignalingDisconnected(
            code: 1000,
            reason: null,
            knownCode: knownCode,
            recommendedReconnectDelay: const Duration(seconds: 3),
          ),
        );
        expect(decoded.knownCode, knownCode);
      }
    });

    test('roundtrip keeps code, reason and the delay, null and zero included', () {
      final cases = [
        SignalingDisconnected(
          code: 1000,
          reason: 'normal close',
          knownCode: SignalingDisconnectCode.normalClosure,
          recommendedReconnectDelay: const Duration(seconds: 3),
        ),
        SignalingDisconnected(
          code: 1002,
          reason: null,
          knownCode: SignalingDisconnectCode.protocolError,
          recommendedReconnectDelay: null,
        ),
        SignalingDisconnected(
          code: null,
          reason: null,
          knownCode: SignalingDisconnectCode.unmappedCode,
          recommendedReconnectDelay: const Duration(seconds: 3),
        ),
        // Code 4441.
        SignalingDisconnected(
          code: SignalingDisconnectCode.controllerForceAttachClose.code,
          reason: null,
          knownCode: SignalingDisconnectCode.controllerForceAttachClose,
          recommendedReconnectDelay: Duration.zero,
        ),
      ];

      for (final event in cases) {
        final decoded = _roundtrip(event);
        expect(decoded.code, event.code);
        expect(decoded.reason, event.reason);
        expect(decoded.recommendedReconnectDelay, event.recommendedReconnectDelay, reason: '${event.code}');
      }
    });
  });

  group('SignalingHubCodec -- SignalingHandshakeReceived', () {
    test('roundtrip keeps keepaliveInterval, timestamp and registration status, and no conference', () {
      final decoded = _roundtrip(SignalingHandshakeReceived(handshake: _kHandshake));
      expect(decoded.handshake.keepaliveInterval, _kHandshake.keepaliveInterval);
      expect(decoded.handshake.timestamp, _kHandshake.timestamp);
      expect(decoded.handshake.registration.status, RegistrationStatus.registered);
      expect(decoded.handshake.conference, isNull);
    });

    test('roundtrip preserves the guest line', () {
      final handshake = StateHandshake(
        keepaliveInterval: const Duration(seconds: 30),
        timestamp: 1,
        registration: const Registration(status: RegistrationStatus.registered),
        lines: const [],
        presenceInfos: const [],
        dialogInfos: const [],
        guestLine: Line(
          callId: 'guest',
          callLogs: const [CallEventLog(timestamp: 5, callEvent: AcceptedEvent(line: null, callId: 'guest'))],
        ),
      );
      final decoded = decodeHubEvent(encodeHubEvent(SignalingHandshakeReceived(handshake: handshake)));
      final guest = (decoded as SignalingHandshakeReceived).handshake.guestLine;
      expect(guest?.callId, 'guest');
      expect((guest!.callLogs.single as CallEventLog).callEvent, isA<AcceptedEvent>());
    });

    test('roundtrip keeps the client\'s requests in a call\'s log', () {
      final handshake = StateHandshake(
        keepaliveInterval: const Duration(seconds: 30),
        timestamp: 1,
        registration: const Registration(status: RegistrationStatus.registered),
        lines: [
          Line(
            callId: 'a',
            callLogs: [
              CallRequestLog(
                timestamp: 7,
                callRequest: UpdateRequest(
                  transaction: 't',
                  line: 0,
                  callId: 'a',
                  jsep: const {'type': 'answer', 'sdp': 'v=0'},
                ),
              ),
              const CallEventLog(
                timestamp: 6,
                callEvent: UpdatingCallEvent(
                  line: 0,
                  callId: 'a',
                  caller: '1',
                  callee: '2',
                  jsep: {'type': 'offer', 'sdp': 'v=0'},
                ),
              ),
            ],
          ),
        ],
        presenceInfos: const [],
        dialogInfos: const [],
        guestLine: null,
      );
      final decoded = decodeHubEvent(encodeHubEvent(SignalingHandshakeReceived(handshake: handshake)));
      final logs = (decoded as SignalingHandshakeReceived).handshake.lines.single!.callLogs;
      // The answer is what tells an update the client answered from one it still owes.
      expect(logs, hasLength(2));
      final answer = (logs.first as CallRequestLog).callRequest as UpdateRequest;
      expect(answer.jsep['type'], 'answer');
      expect(answer.callId, 'a');
      expect(logs.first.timestamp, 7);
    });

    test('roundtrip preserves a running conference', () {
      const conference = ConferenceInfo(
        room: 4242,
        participants: [
          ConferenceParticipant(line: 0, callId: 'abc'),
          ConferenceParticipant(line: 1, callId: 'def', muted: true),
        ],
      );
      final handshake = StateHandshake(
        keepaliveInterval: _kHandshake.keepaliveInterval,
        timestamp: _kHandshake.timestamp,
        registration: _kHandshake.registration,
        lines: _kHandshake.lines,
        presenceInfos: _kHandshake.presenceInfos,
        dialogInfos: _kHandshake.dialogInfos,
        guestLine: null,
        conference: conference,
      );
      final event = SignalingHandshakeReceived(handshake: handshake);
      final encoded = encodeHubEvent(event);
      final decoded = decodeHubEvent(encoded) as SignalingHandshakeReceived;
      expect(decoded.handshake.conference, equals(conference));
    });
  });

  test('isSubAck and isExecuteResult tell the tags apart', () {
    expect(encodeSubAck(), equals(['sub_ack']));

    final cases = <List<Object?>, (bool, bool)>{
      ['sub_ack']: (true, false),
      ['execute_result', 'id', null]: (false, true),
      ['connecting']: (false, false),
      []: (false, false),
    };

    for (final MapEntry(key: message, value: (subAck, executeResult)) in cases.entries) {
      expect(isSubAck(message), subAck, reason: '$message');
      expect(isExecuteResult(message), executeResult, reason: '$message');
    }
  });

  group('SignalingHubCodec -- execute result', () {
    test('encodes and decodes the correlation id with no error or with the message of an unknown one', () {
      final encoded = encodeExecuteResult('corr-1', null);
      expect(encoded, ['execute_result', 'corr-1', null]);
      final result = decodeExecuteResult(encoded);
      expect(result.correlationId, 'corr-1');
      expect(result.error, isNull);

      final failed = encodeExecuteResult('corr-2', Exception('boom'));
      expect(failed[0], 'execute_result');
      expect(failed[1], 'corr-2');
      expect(failed[2], isA<Map>());
      expect((failed[2] as Map)['type'], 'message');
      expect((failed[2] as Map)['reason'], contains('boom'));
      final failedResult = decodeExecuteResult(failed);
      expect(failedResult.correlationId, 'corr-2');
      expect(failedResult.error, isA<Exception>());
      expect(failedResult.error.toString(), contains('boom'));
    });

    test('decodeExecuteResult reconstructs all Webtrit signaling exceptions', () {
      final errors = <SignalingException>[
        const SignalingErrorException(1, 503, 'busy'),
        const SignalingDisconnectedException(2),
        const SignalingUnknownMessageException(3, {'kind': 'unknown', 'tx': 'a1'}),
        const SignalingUnknownResponseException(4, {'result': 'unknown', 'tx': 'a2'}),
        const SignalingTransactionTimeoutException(5, 'tx-timeout'),
        SignalingBadStateException(6, StateError('invalid state')),
        const SignalingKeepaliveTimeoutException(7, 'tx-keepalive'),
        const SignalingTransactionTerminateByDisconnectException(9, 'tx-disconnect', 1001, 'closed'),
      ];

      for (final error in errors) {
        final encoded = encodeExecuteResult('corr-${error.runtimeType}', error);
        final decoded = decodeExecuteResult(encoded);
        expect(decoded.error, isA<SignalingException>());

        final reconstructed = decoded.error! as SignalingException;
        expect(reconstructed.runtimeType, error.runtimeType);
        expect(reconstructed.id, error.id);

        switch (error) {
          case SignalingErrorException source:
            final target = reconstructed as SignalingErrorException;
            expect(target.code, source.code);
            expect(target.reason, source.reason);
          case SignalingUnknownMessageException source:
            final target = reconstructed as SignalingUnknownMessageException;
            expect(target.message, source.message);
          case SignalingUnknownResponseException source:
            final target = reconstructed as SignalingUnknownResponseException;
            expect(target.response, source.response);
          case SignalingKeepaliveTimeoutException source:
            final target = reconstructed as SignalingKeepaliveTimeoutException;
            expect(target.transactionId, source.transactionId);
          case SignalingTransactionTimeoutException source:
            final target = reconstructed as SignalingTransactionTimeoutException;
            expect(target.transactionId, source.transactionId);
          case SignalingBadStateException source:
            final target = reconstructed as SignalingBadStateException;
            expect(target.error.message, source.error.message);
          case SignalingTransactionTerminateByDisconnectException source:
            final target = reconstructed as SignalingTransactionTerminateByDisconnectException;
            expect(target.transactionId, source.transactionId);
            expect(target.closeCode, source.closeCode);
            expect(target.closeReason, source.closeReason);
          case SignalingDisconnectedException():
            expect(reconstructed, isA<SignalingDisconnectedException>());
          case SignalingException():
            fail('Unhandled signaling exception type: ${error.runtimeType}');
        }
      }
    });
  });

  group('SignalingHubCodec -- edge cases', () {
    test('decodeHubEvent returns null for a message it cannot read', () {
      final cases = <String, List<Object?>>{
        'malformed handshake payload': [
          'handshake_received',
          <String, dynamic>{'bad': 'data'},
        ],
        'empty list': [],
        'unknown tag': ['unknown_tag', 'data'],
        'malformed connection_failed payload': ['connection_failed'],
      };

      for (final MapEntry(key: name, value: message) in cases.entries) {
        expect(decodeHubEvent(message), isNull, reason: name);
      }
    });

    test('decodeHubEvent maps unknown knownCode name to unmappedCode', () {
      final msg = ['disconnected', null, null, 'nonExistentCode', null];
      final decoded = decodeHubEvent(msg) as SignalingDisconnected?;
      expect(decoded, isNotNull);
      expect(decoded!.knownCode, SignalingDisconnectCode.unmappedCode);
    });
  });
}
