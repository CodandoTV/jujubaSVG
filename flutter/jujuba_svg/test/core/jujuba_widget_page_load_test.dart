import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujuba_svg/core/commander/command.dart';
import 'package:jujuba_svg/core/commander/jujuba_commander.dart';
import 'package:jujuba_svg/core/jujuba_widget.dart';
import 'package:jujuba_svg/core/page_load_failure.dart';
import 'package:jujuba_svg/model/node_info.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_webview_platform.dart';

/// Covers what happens while the SVG document is being loaded: the widget has
/// to recover from a WebView that never reports readiness, and it has to report
/// the failure when even the retry fails.
///
/// The bridge script is served by a mock `flutter/assets` handler in [setUp], so
/// each test controls the asset read instead of depending on the engine bundle.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const svgText =
      '<svg id="root"><circle id="circle_1" cx="10" cy="10" r="5" /></svg>';

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late FakeWebViewPlatform platform;

  /// Serves the bridge script the widget inlines into the HTML document.
  void serveBridgeScript() {
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      return ByteData.sublistView(
        Uint8List.fromList(utf8.encode('// bridge')),
      );
    });
    addTearDown(
      () => messenger.setMockMessageHandler('flutter/assets', null),
    );
  }

  setUp(() {
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;

    // rootBundle caches futures per key, and a future keeps the zone it was
    // created in. Reusing a cached asset future from an earlier test's
    // fake-async zone would make its continuation run outside the fake clock,
    // so each test loads the asset in its own zone.
    rootBundle.clear();
    serveBridgeScript();
  });

  Future<void> pumpSvgWidget(
    WidgetTester tester,
    JujubaCommander commander, {
    String svg = svgText,
    VoidCallback? onPageReady,
    void Function(PageLoadFailure)? onPageError,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JujubaSVGWidget(
          svgText: svg,
          commander: commander,
          onElementClick: (NodeInfo _) {},
          onPageReady: onPageReady,
          onPageError: onPageError,
        ),
      ),
    );
  }

  /// Pumps frames until the WebView received [count] documents, so a test can
  /// wait for the asynchronous asset load that builds the HTML.
  Future<void> pumpUntilHtmlLoaded(WidgetTester tester, int count) async {
    for (var attempt = 0; attempt < 20; attempt++) {
      if (platform.controller!.loadedHtml.length >= count) return;
      await tester.pump();
    }
  }

  /// Pumps a handful of frames, so an asynchronous retry can finish the asset
  /// read it starts.
  Future<void> pumpFrames(WidgetTester tester, [int count = 10]) async {
    for (var attempt = 0; attempt < count; attempt++) {
      await tester.pump();
    }
  }

  testWidgets('loads the document again when it never reports readiness', (
    tester,
  ) async {
    final failures = <PageLoadFailure>[];
    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageError: failures.add,
    );
    await pumpUntilHtmlLoaded(tester, 1);

    await tester.pump(const Duration(seconds: 10));
    await pumpUntilHtmlLoaded(tester, 2);

    expect(platform.controller!.loadedHtml, hasLength(2));
    expect(failures, isEmpty, reason: 'the retry is still in flight');

    await tester.pump(const Duration(seconds: 10));
    await pumpFrames(tester);

    expect(failures, hasLength(1));
    expect(failures.single.reason, PageLoadFailureReason.timedOut);
    expect(failures.single.error, isA<TimeoutException>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('reports readiness when the retried document loads', (
    tester,
  ) async {
    var readyCalls = 0;
    final failures = <PageLoadFailure>[];
    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageReady: () => readyCalls++,
      onPageError: failures.add,
    );
    await pumpUntilHtmlLoaded(tester, 1);

    await tester.pump(const Duration(seconds: 10));
    await pumpUntilHtmlLoaded(tester, 2);

    platform.controller!.simulatePageReady();
    await tester.pump();

    expect(readyCalls, 1);
    expect(failures, isEmpty);
  });

  testWidgets('reports a load failure once both loads fail', (tester) async {
    var readyCalls = 0;
    final failures = <PageLoadFailure>[];
    platform.failNextHtmlLoads = 2;

    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageReady: () => readyCalls++,
      onPageError: failures.add,
    );
    await pumpFrames(tester);

    expect(platform.controller!.loadedHtml, isEmpty);
    expect(readyCalls, 0);
    expect(failures, hasLength(1));
    expect(failures.single.reason, PageLoadFailureReason.loadFailed);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recovers when the first load fails and the retry works', (
    tester,
  ) async {
    final failures = <PageLoadFailure>[];
    platform.failNextHtmlLoads = 1;

    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageError: failures.add,
    );
    await pumpUntilHtmlLoaded(tester, 1);

    expect(platform.controller!.loadedHtml, hasLength(1));
    expect(failures, isEmpty);
  });

  testWidgets('reports a load failure when the bridge asset cannot be read', (
    tester,
  ) async {
    // A missing handler response is how the asset bundle reports an asset
    // that does not exist.
    messenger.setMockMessageHandler('flutter/assets', (message) async => null);

    final failures = <PageLoadFailure>[];
    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageError: failures.add,
    );
    await pumpFrames(tester);

    expect(platform.controller!.loadedHtml, isEmpty);
    expect(failures, hasLength(1));
    expect(failures.single.reason, PageLoadFailureReason.loadFailed);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not report a failure when the page is ready in time', (
    tester,
  ) async {
    final failures = <PageLoadFailure>[];
    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageError: failures.add,
    );
    await pumpUntilHtmlLoaded(tester, 1);

    platform.controller!.simulatePageReady();
    await tester.pump();
    await tester.pump(const Duration(seconds: 30));

    expect(failures, isEmpty);
    expect(platform.controller!.loadedHtml, hasLength(1));
  });

  testWidgets('cancels the page watchdog when the widget is disposed', (
    tester,
  ) async {
    final failures = <PageLoadFailure>[];
    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageError: failures.add,
    );
    await pumpUntilHtmlLoaded(tester, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));

    expect(failures, isEmpty);
    expect(platform.controller!.loadedHtml, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('runs a queued command once across the readiness retry', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);
    await pumpUntilHtmlLoaded(tester, 1);

    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();

    // The command fallback and the page watchdog both expire at 10s: whichever
    // runs first, the retry must not execute the command a second time.
    await tester.pump(const Duration(seconds: 10));
    await pumpFrames(tester);

    expect(platform.controller!.executedJavaScript, [
      'removeNode("circle_1");',
    ]);
  });

  testWidgets('does not report readiness after the document failed', (
    tester,
  ) async {
    var readyCalls = 0;
    final failures = <PageLoadFailure>[];
    final commander = JujubaCommander();
    platform.failNextHtmlLoads = 2;

    await pumpSvgWidget(
      tester,
      commander,
      onPageReady: () => readyCalls++,
      onPageError: failures.add,
    );
    await pumpFrames(tester);

    expect(failures, hasLength(1));

    // A command queued for the failed document arms the command fallback
    // timeout, which must not turn the reported failure into a readiness
    // signal nor run commands against a page that was never loaded.
    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await pumpFrames(tester);

    expect(readyCalls, 0);
    expect(platform.controller!.executedJavaScript, isEmpty);
    expect(failures, hasLength(1));
  });
}
