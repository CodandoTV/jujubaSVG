import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:jujuba_svg/core/constants.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// A [WebViewPlatform] that records what the widget asks the WebView to do,
/// so widget tests can run without a real platform WebView.
class FakeWebViewPlatform extends WebViewPlatform {
  /// The controller created by [createPlatformWebViewController].
  FakePlatformWebViewController? controller;

  /// When greater than zero, the next [FakePlatformWebViewController]
  /// [loadHtmlString] calls throw, so a test can exercise the widget's page
  /// load failure handling.
  int failNextHtmlLoads = 0;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    return controller = FakePlatformWebViewController(this);
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) {
    return FakePlatformNavigationDelegate();
  }

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) {
    return FakePlatformWebViewWidget(params);
  }
}

/// A [PlatformWebViewController] that records the loaded HTML and every
/// JavaScript command it receives.
class FakePlatformWebViewController extends PlatformWebViewController {
  /// Creates a fake platform controller owned by [platform].
  FakePlatformWebViewController(this._platform)
      : super.implementation(const PlatformWebViewControllerCreationParams());

  final FakeWebViewPlatform _platform;

  /// The HTML documents passed to [loadHtmlString], in order.
  final List<String> loadedHtml = <String>[];

  /// The JavaScript commands that were actually executed, in order.
  final List<String> executedJavaScript = <String>[];

  /// The JavaScript channel registered by the widget.
  JavaScriptChannelParams? javaScriptChannel;

  /// The navigation delegate registered by the widget.
  FakePlatformNavigationDelegate? navigationDelegate;

  /// When true, [runJavaScriptReturningResult] waits for
  /// [releaseNextJavaScript] before recording and returning, which lets a test
  /// hold one command in flight while another one is issued.
  bool holdJavaScriptResults = false;

  final List<Completer<void>> _javascriptGates = <Completer<void>>[];

  /// When greater than zero, the next calls to [runJavaScriptReturningResult]
  /// never complete, so a test can exercise the per-command timeout.
  int hangNextJavaScriptCount = 0;

  /// When true, the next call to [runJavaScriptReturningResult] throws, so a
  /// test can exercise the widget's error handling.
  bool failNextJavaScript = false;

  /// The value returned by [runJavaScriptReturningResult].
  ///
  /// Defaults to an empty string, which is not a jujubaSVG result. Tests set it
  /// to the JSON string `base_js.js` would return for the command under test.
  Object javascriptResult = '';

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> addJavaScriptChannel(
    JavaScriptChannelParams javaScriptChannelParams,
  ) async {
    javaScriptChannel = javaScriptChannelParams;
  }

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate delegate,
  ) async {
    navigationDelegate = delegate as FakePlatformNavigationDelegate;
  }

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    if (_platform.failNextHtmlLoads > 0) {
      _platform.failNextHtmlLoads--;
      throw StateError('could not load the document');
    }

    loadedHtml.add(html);
  }

  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async {
    if (failNextJavaScript) {
      failNextJavaScript = false;
      throw StateError('could not run $javaScript');
    }

    if (hangNextJavaScriptCount > 0) {
      hangNextJavaScriptCount--;
      await Completer<void>().future;
    }

    if (holdJavaScriptResults) {
      final gate = Completer<void>();
      _javascriptGates.add(gate);
      await gate.future;
    }

    executedJavaScript.add(javaScript);
    return javascriptResult;
  }

  /// Simulates the page announcing that it is ready to receive commands, as
  /// `jujubaReadyJS` does through the JavaScript channel.
  void simulatePageReady() {
    javaScriptChannel!.onMessageReceived(
      const JavaScriptMessage(message: jujubaReadyMessage),
    );
  }

  /// Simulates a click on an SVG element, as `onClickEventJS` reports it.
  void simulateElementClick(String json) {
    javaScriptChannel!.onMessageReceived(JavaScriptMessage(message: json));
  }

  /// Simulates the WebView reporting that the page finished loading.
  void simulatePageFinished() {
    navigationDelegate!.onPageFinishedCallback?.call('about:blank');
  }

  /// Completes the oldest held [runJavaScriptReturningResult] call.
  void releaseNextJavaScript() {
    _javascriptGates.removeAt(0).complete();
  }
}

/// A [PlatformNavigationDelegate] that exposes the registered callbacks.
class FakePlatformNavigationDelegate extends PlatformNavigationDelegate {
  /// Creates a fake platform navigation delegate.
  FakePlatformNavigationDelegate()
      : super.implementation(
          const PlatformNavigationDelegateCreationParams(),
        );

  /// The callback registered through [setOnPageFinished].
  PageEventCallback? onPageFinishedCallback;

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    onPageFinishedCallback = onPageFinished;
  }
}

/// A [PlatformWebViewWidget] that renders an empty box.
class FakePlatformWebViewWidget extends PlatformWebViewWidget {
  /// Creates a fake platform WebView widget.
  FakePlatformWebViewWidget(PlatformWebViewWidgetCreationParams params)
      : super.implementation(params);

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
