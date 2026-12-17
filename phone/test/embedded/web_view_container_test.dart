import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:webtrit_phone/widgets/webview/web_view_container.dart';

class MockCanLaunch extends Mock {
  Future<bool> call(Uri uri);
}

class MockLaunch extends Mock {
  Future<bool> call(Uri uri, {LaunchMode mode});
}

void main() {
  late MockCanLaunch mockCanLaunch;
  late MockLaunch mockLaunch;
  late NavigationRequestHandler handler;

  setUpAll(() {
    registerFallbackValue(Uri());
    registerFallbackValue(LaunchMode.platformDefault);
  });

  setUp(() {
    mockCanLaunch = MockCanLaunch();
    mockLaunch = MockLaunch();
    handler = NavigationRequestHandler(canLaunchUrlFn: mockCanLaunch.call, launchUrlFn: mockLaunch.call);
  });

  test('navigate to internal http URL', () async {
    final result = await handler.handle(const NavigationRequest(url: 'https://example.com', isMainFrame: true));

    expect(result, NavigationDecision.navigate);
  });

  test('prevent navigation for tel: and for an external URL param that is missing or invalid', () async {
    for (final url in ['tel:+380979826361', 'app://openinexternalbrowser', 'app://openinexternalbrowser?url=:::::']) {
      final result = await handler.handle(NavigationRequest(url: url, isMainFrame: true));

      expect(result, NavigationDecision.prevent, reason: url);
    }
  });

  test('an external URL is launched only where it can be, and the page never navigates to it (by design)', () async {
    final targetUri = Uri.parse('https://webtrit.com');
    const request = NavigationRequest(url: 'app://openinexternalbrowser?url=https://webtrit.com', isMainFrame: true);

    when(() => mockCanLaunch(targetUri)).thenAnswer((_) async => false);
    expect(await handler.handle(request), NavigationDecision.prevent, reason: 'canLaunchUrl returns false');
    verifyNever(() => mockLaunch(any(), mode: any(named: 'mode')));

    for (final launched in [false, true]) {
      when(() => mockCanLaunch(targetUri)).thenAnswer((_) async => true);
      when(() => mockLaunch(targetUri, mode: LaunchMode.externalApplication)).thenAnswer((_) async => launched);

      expect(await handler.handle(request), NavigationDecision.prevent, reason: 'launchUrl returns $launched');
      verify(() => mockLaunch(targetUri, mode: LaunchMode.externalApplication)).called(1);
    }
  });
}
