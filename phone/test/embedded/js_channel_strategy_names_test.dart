import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:webtrit_phone/widgets/webview/frame_messages/window_message_forwarder.dart';
import 'package:webtrit_phone/widgets/webview/web_view_container.dart';

class MockWebViewController extends Mock implements WebViewController {}

// A channel that was renamed keeps its former names, so that pages written with them keep
// reaching it; these pin down that a page gets through under either name.
void main() {
  late MockWebViewController controller;
  late Map<String, void Function(JavaScriptMessage)> registered;

  setUp(() {
    controller = MockWebViewController();
    registered = {};
    when(() => controller.addJavaScriptChannel(any(), onMessageReceived: any(named: 'onMessageReceived')))
        .thenAnswer((i) async {
          registered[i.positionalArguments.first as String] =
              i.namedArguments[#onMessageReceived] as void Function(JavaScriptMessage);
        });
  });

  JSChannelStrategy strategy(List<String> received) => JSChannelStrategy(
    name: 'AppLoginChannel',
    formerNames: const ['WebtritLoginChannel'],
    onEvent: (_, e) => received.add(e.event),
  );

  String signup() => jsonEncode({'event': 'signup', 'data': <String, Object>{}});

  test('a channel is registered under its name and each former name', () {
    strategy([]).attachForTesting(controller);

    expect(registered.keys, ['AppLoginChannel', 'WebtritLoginChannel']);
  });

  test('a page reaches the channel under its name and under a former one', () {
    final received = <String>[];
    strategy(received).attachForTesting(controller);

    registered['AppLoginChannel']!(JavaScriptMessage(message: signup()));
    registered['WebtritLoginChannel']!(JavaScriptMessage(message: signup()));

    expect(received, ['signup', 'signup']);
  });

  test('a channel without former names has only its own', () {
    JSChannelStrategy(name: 'AppPageReloadChannel', onEvent: (_, _) {}).attachForTesting(controller);

    expect(registered.keys, ['AppPageReloadChannel']);
  });

  test('a page posting to its own window is forwarded under every name', () {
    final script = windowMessageForwarderScript(strategy([]).names);

    expect(script, contains('["AppLoginChannel","WebtritLoginChannel"]'));
  });
}
