import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;

import 'package:webtrit_phone/utils/utils.dart';

void main() {
  test('the connection failing under a request is told from an answer and from a timeout', () {
    expect(isConnectionFailure(const SocketException('unreachable')), isTrue);
    expect(isConnectionFailure(http.ClientException('connection closed')), isTrue);
    expect(isConnectionFailure(const HttpException('closed before the header')), isTrue);
    expect(isConnectionFailure(const TlsException('handshake')), isTrue);

    expect(isConnectionFailure(TimeoutException('no answer')), isFalse);
    expect(isConnectionFailure(StateError('a fault of ours')), isFalse);
    expect(isConnectionFailure(const FormatException('not JSON')), isFalse);
  });
}
