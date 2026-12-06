import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujuba_svg/core/commander/command.dart';
import 'package:jujuba_svg/core/commander/jujuba_commander.dart';
import 'package:jujuba_svg/core/constants.dart';
import 'package:jujuba_svg/core/jujuba_widget.dart';
import 'package:jujuba_svg/model/node_info.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_webview_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const svgText =
      '<svg id="root"><circle id="circle_1" cx="10" cy="10" r="5" /></svg>';

  late FakeWebViewPlatform platform;

  setUp(() {
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;

    // rootBundle caches futures per key, and a future keeps the zone it was
    // created in. Reusing a cached asset future from an earlier test's
    // fake-async zone would make its continuation run outside the fake clock,
    // so each test loads the asset in its own zone.
    rootBundle.clear();
  });

  Future<void> pumpSvgWidget(
    WidgetTester tester,
    JujubaCommander commander, {
    void Function(NodeInfo)? onElementClick,
    VoidCallback? onPageReady,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JujubaSVGWidget(
          svgText: svgText,
          commander: commander,
          onElementClick: onElementClick ?? (_) {},
          onPageReady: onPageReady,
        ),
      ),
    );
  }

  testWidgets(
    'delivers a command executed before the first frame once the page is ready',
    (tester) async {
      final commander = JujubaCommander();
      await pumpSvgWidget(tester, commander);

      commander
          .execute(UpdateBackgroundColor(id: 'circle_1', colorHex: '#00FF00'));
      await tester.pump();

      final controller = platform.controller!;
      expect(
        controller.executedJavaScript,
        isEmpty,
        reason: 'commands must wait for the page to be ready',
      );

      controller.simulatePageReady();
      await tester.pump();

      expect(controller.executedJavaScript, [
        "updateBackgroundColor('circle_1','#00FF00');",
      ]);
    },
  );

  testWidgets('flushes queued commands in the order they were issued', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    commander
        .execute(UpdateBackgroundColor(id: 'circle_1', colorHex: '#FFFFFF'));
    commander.execute(UpdateStrokeWidth(id: 'circle_1', widthInPx: 4));
    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();

    final controller = platform.controller!;
    expect(controller.executedJavaScript, isEmpty);

    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, [
      "updateBackgroundColor('circle_1','#FFFFFF');",
      "updateStrokeWidth('circle_1',4);",
      "removeNode('circle_1');",
    ]);
  });

  testWidgets(
      'flushes the queue when the page reports that it finished loading', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();

    final controller = platform.controller!;
    expect(controller.executedJavaScript, isEmpty);

    controller.simulatePageFinished();
    await tester.pump();

    expect(controller.executedJavaScript, ["removeNode('circle_1');"]);

    // Both readiness signals are idempotent: the handshake arriving after the
    // page-finished fallback must not replay the queue.
    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, ["removeNode('circle_1');"]);
  });

  testWidgets('keeps issue order when a command arrives while one is running', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    final controller = platform.controller!;
    controller.holdJavaScriptResults = true;
    controller.simulatePageReady();
    await tester.pump();

    commander.execute(RemoveNode(id: 'first'));
    await tester.pump();
    commander.execute(RemoveNode(id: 'second'));
    await tester.pump();

    expect(
      controller.executedJavaScript,
      isEmpty,
      reason: 'the first command is still running',
    );

    controller.releaseNextJavaScript();
    await tester.pump();

    expect(controller.executedJavaScript, ["removeNode('first');"]);

    controller.releaseNextJavaScript();
    await tester.pump();

    expect(controller.executedJavaScript, [
      "removeNode('first');",
      "removeNode('second');",
    ]);
  });

  testWidgets('reports element clicks without confusing them with readiness', (
    tester,
  ) async {
    final clicked = <NodeInfo>[];
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander, onElementClick: clicked.add);

    final controller = platform.controller!;
    controller.simulatePageReady();
    await tester.pump();

    expect(clicked, isEmpty, reason: 'the ready token is not a click');

    controller.simulateElementClick(
      '{"id":"circle_1","elementX":1.0,"elementY":2.0,'
      '"cursorX":3.0,"cursorY":4.0}',
    );
    await tester.pump();

    expect(clicked.single.id, 'circle_1');
    expect(clicked.single.elementPosition.x, 1.0);
    expect(clicked.single.cursorPosition?.y, 4.0);
  });

  testWidgets('reports the page as ready exactly once', (tester) async {
    var readyCalls = 0;
    await pumpSvgWidget(
      tester,
      JujubaCommander(),
      onPageReady: () => readyCalls++,
    );

    final controller = platform.controller!;
    expect(readyCalls, 0, reason: 'the page is not ready before it loads');

    controller.simulatePageReady();
    await tester.pump();
    expect(readyCalls, 1);

    // The page-finished fallback and a repeated handshake must not fire again.
    controller.simulatePageFinished();
    controller.simulatePageReady();
    await tester.pump();
    expect(readyCalls, 1);
  });

  testWidgets('loads the SVG and the readiness handshake into the WebView', (
    tester,
  ) async {
    await pumpSvgWidget(tester, JujubaCommander());
    for (var attempt = 0; attempt < 20; attempt++) {
      if (platform.controller!.loadedHtml.isNotEmpty) break;
      await tester.pump();
    }

    final html = platform.controller!.loadedHtml.single;
    expect(html, contains('id="circle_1"'));
    expect(html, contains(jujubaReadyMessage));
    expect(html, isNot(contains(htmlSVGMarker)));
    expect(html, isNot(contains(htmlBaseJSMarker)));
  });

  testWidgets('drops queued commands when the widget is disposed', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    platform.controller!.simulatePageReady();
    await tester.pump();

    expect(platform.controller!.executedJavaScript, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drops the oldest queued command when the queue is full', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    // One command more than the widget keeps while the page is not ready.
    for (var index = 0; index <= 100; index++) {
      commander.execute(RemoveNode(id: 'node_$index'));
    }
    await tester.pump();

    final controller = platform.controller!;
    expect(controller.executedJavaScript, isEmpty);

    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, hasLength(100));
    expect(controller.executedJavaScript.first, "removeNode('node_1');");
    expect(controller.executedJavaScript.last, "removeNode('node_100');");
  });

  testWidgets('runs queued commands when the page never reports readiness', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();

    final controller = platform.controller!;
    expect(controller.executedJavaScript, isEmpty);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(controller.executedJavaScript, ["removeNode('circle_1');"]);
  });

  testWidgets('keeps running queued commands after one fails', (tester) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    commander.execute(RemoveNode(id: 'failing'));
    commander.execute(RemoveNode(id: 'after'));
    await tester.pump();

    final controller = platform.controller!;
    controller.failNextJavaScript = true;
    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, ["removeNode('after');"]);
  });

  testWidgets('times out a stuck command and runs the next one', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);

    final controller = platform.controller!;
    controller.hangNextJavaScriptCount = 1;
    controller.simulatePageReady();
    await tester.pump();

    commander.execute(RemoveNode(id: 'stuck'));
    await tester.pump();
    commander.execute(RemoveNode(id: 'after'));
    await tester.pump();

    expect(controller.executedJavaScript, isEmpty);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(controller.executedJavaScript, ["removeNode('after');"]);
  });
}
