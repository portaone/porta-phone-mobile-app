import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart';

import 'package:webtrit_phone/utils/crashlytics_utils.dart';

final _url = Uri.parse('https://core.example.com/api/v1/user');

void main() {
  group('which builds send reports', () {
    test('a build of a brand sends them', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: false, version: '1.6.16'), isTrue);
    });

    test('the first version of a brand sends them', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: false, version: '0.0.1'), isTrue);
    });

    test('a debug build does not', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: true, version: '1.6.16'), isFalse);
    });

    test('a release build nobody gave a version does not: it is a developer\'s own', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: false, version: '0.0.0'), isFalse);
    });
  });

  group('an error nobody caught', () {
    test('a failed host lookup is the network, and is not recorded', () {
      const error = SocketException("Failed host lookup: 'core.example.com'");

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('a timeout is the network, and is not recorded', () {
      expect(CrashlyticsUtils.uncaughtErrorReport(TimeoutException('no answer')), UncaughtErrorReport.skip);
    });

    test('a failed TLS handshake is the network, and is not recorded', () {
      expect(CrashlyticsUtils.uncaughtErrorReport(const HandshakeException('reset')), UncaughtErrorReport.skip);
    });

    test('a connection the HTTP client lost is the network, and is not recorded', () {
      final error = ClientException('Connection closed before full header was received', _url);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('a session the server no longer has is expected, and is not recorded', () {
      final error = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('an unauthorized answer ends the session the same way, and is not recorded', () {
      final error = UnauthorizedException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('any other answer of the server is recorded, but the app did not crash', () {
      final error = RequestFailure(url: _url, requestId: 'request-id', statusCode: 500);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.nonFatal);
    });

    test('a typed failure of an endpoint is an answer of the server too', () {
      final error = ServerFailureException(url: _url, requestId: 'request-id', statusCode: 502);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.nonFatal);
    });

    test('a defect of the app stays fatal', () {
      final error = StateError('Cannot add new events after calling close');

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.fatal);
    });

    test('an error that is not an exception object stays fatal', () {
      expect(CrashlyticsUtils.uncaughtErrorReport('something went wrong'), UncaughtErrorReport.fatal);
    });
  });

  group('an error a feature caught and asks to record', () {
    test('a session the server no longer has is expected, and is not recorded', () {
      final error = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.isWorthRecording(error), isFalse);
    });

    test('a user the server no longer has ends the session the same way', () {
      final error = UserNotFoundException(url: _url, requestId: 'request-id', statusCode: 404);

      expect(CrashlyticsUtils.isWorthRecording(error), isFalse);
    });

    test('a network failure is not recorded', () {
      expect(CrashlyticsUtils.isWorthRecording(const SocketException('Connection refused')), isFalse);
    });

    test('a network failure is recorded when the caller asks for it', () {
      const error = SocketException('Connection refused');

      expect(CrashlyticsUtils.isWorthRecording(error, skipNetwork: false), isTrue);
    });

    test('a session rejection is not recorded even then: it is never about the network', () {
      final error = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.isWorthRecording(error, skipNetwork: false), isFalse);
    });

    test('any other answer of the server is recorded', () {
      final error = RequestFailure(url: _url, requestId: 'request-id', statusCode: 500);

      expect(CrashlyticsUtils.isWorthRecording(error), isTrue);
    });

    test('a defect of the app is recorded', () {
      expect(CrashlyticsUtils.isWorthRecording(StateError('bad state')), isTrue);
    });

    test('an error that is not an exception object is recorded', () {
      expect(CrashlyticsUtils.isWorthRecording('ICE failed'), isTrue);
    });
  });

  group('an error the framework reports while loading an image', () {
    const imageLibrary = 'image resource service';

    test('a picture the server does not have is not recorded', () {
      final error = NetworkImageLoadException(statusCode: 404, uri: Uri.parse('https://www.gravatar.com/avatar/x'));

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: imageLibrary), UncaughtErrorReport.skip);
    });

    test('a picture the network did not deliver is not recorded', () {
      const error = SocketException('Connection reset by peer');

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: imageLibrary), UncaughtErrorReport.skip);
    });

    test('a picture that cannot be decoded is recorded, but is never fatal', () {
      final error = Exception('Invalid image data');

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: imageLibrary), UncaughtErrorReport.nonFatal);
    });

    test('the same error from another part of the framework stays fatal', () {
      final error = Exception('Invalid image data');

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: 'widgets library'), UncaughtErrorReport.fatal);
    });
  });
}
