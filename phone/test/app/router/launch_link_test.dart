import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/router/launch_link.dart';

const _link = 'https://app.example/autoprovision?config_token=1';

Future<void> _platformPushes(WidgetTester tester, String location) {
  return tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': location, 'state': null}),
    ),
    (_) {},
  );
}

void main() {
  testWidgets('keeps a link the platform pushes before the router exists', (tester) async {
    final launchLink = LaunchLink.install();

    await _platformPushes(tester, _link);

    expect(launchLink.take()?.uri, Uri.parse(_link));
  });

  testWidgets('gives nothing when no link was pushed', (tester) async {
    expect(LaunchLink.install().take(), isNull);
  });

  testWidgets('stops keeping links once taken', (tester) async {
    final launchLink = LaunchLink.install()..take();

    await _platformPushes(tester, _link);

    expect(launchLink.take(), isNull);
  });
}
