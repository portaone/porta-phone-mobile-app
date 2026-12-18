import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:provider/provider.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/call_to_actions/screen/call_to_actions_web_screen.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../mocks/fake_app_lifecycle.dart';

import '../../helpers/stack_router.dart';

/// A web view that writes down every JavaScript mode it is set to.
class _WebView extends PlatformWebViewController {
  _WebView(super.params, this.javaScriptModes) : super.implementation();

  final List<JavaScriptMode> javaScriptModes;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async => javaScriptModes.add(javaScriptMode);

  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}

  @override
  Future<void> enableZoom(bool enabled) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async {}
}

class _NavigationDelegate extends PlatformNavigationDelegate {
  _NavigationDelegate(super.params) : super.implementation();

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {}

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async {}

  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async {}
}

class _WebViewWidget extends PlatformWebViewWidget {
  _WebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _WebViewPlatform extends WebViewPlatform {
  final javaScriptModes = <JavaScriptMode>[];

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _WebView(params, javaScriptModes);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      _NavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) =>
      _WebViewWidget(params);
}

/// The page runs its scripts only while the app is used: they are switched off
/// when the app is put away and on again when it is back in front.
void main() {
  late FakeAppLifecycle lifecycle;
  late _WebViewPlatform webView;
  WebViewPlatform? platformBefore;

  setUp(() {
    lifecycle = FakeAppLifecycle();
    platformBefore = WebViewPlatform.instance;
    webView = _WebViewPlatform();
    WebViewPlatform.instance = webView;
  });

  tearDown(() {
    if (platformBefore != null) WebViewPlatform.instance = platformBefore!;
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      Provider<AppLifecycle>.value(
        value: lifecycle,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: withRootStackRouter(CallToActionsWebScreen(initialUrl: Uri.parse('https://example.com/actions'))),
        ),
      ),
    );
    await tester.pump();
    webView.javaScriptModes.clear();
  }

  testWidgets('scripts are switched off when the app is put away and on again when it is back', (tester) async {
    await mount(tester);

    lifecycle.current = AppLifecycleState.paused;
    expect(webView.javaScriptModes, [JavaScriptMode.disabled]);

    lifecycle.current = AppLifecycleState.resumed;
    expect(webView.javaScriptModes, [JavaScriptMode.disabled, JavaScriptMode.unrestricted]);
  });

  testWidgets('inactive, hidden and detached leave the scripts as they are', (tester) async {
    await mount(tester);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.detached]) {
      lifecycle.current = state;
    }

    expect(webView.javaScriptModes, isEmpty);
  });
}
