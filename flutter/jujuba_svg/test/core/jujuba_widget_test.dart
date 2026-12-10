import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujuba_svg/core/commander/command.dart';
import 'package:jujuba_svg/core/commander/command_result.dart';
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
    String svg = svgText,
    void Function(NodeInfo)? onElementClick,
    VoidCallback? onPageReady,
    void Function(CommandResult)? onCommandResult,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JujubaSVGWidget(
          svgText: svg,
          commander: commander,
          onElementClick: onElementClick ?? (_) {},
          onPageReady: onPageReady,
          onCommandResult: onCommandResult,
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
        'updateBackgroundColor("circle_1","#00FF00");',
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
      'updateBackgroundColor("circle_1","#FFFFFF");',
      'updateStrokeWidth("circle_1",4);',
      'removeNode("circle_1");',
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

    expect(controller.executedJavaScript, ['removeNode("circle_1");']);

    // Both readiness signals are idempotent: the handshake arriving after the
    // page-finished fallback must not replay the queue.
    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, ['removeNode("circle_1");']);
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

    expect(controller.executedJavaScript, ['removeNode("first");']);

    controller.releaseNextJavaScript();
    await tester.pump();

    expect(controller.executedJavaScript, [
      'removeNode("first");',
      'removeNode("second");',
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

  testWidgets('loads the new SVG when svgText changes', (tester) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);
    await pumpUntilHtmlLoaded(tester, 1);

    const otherSvg = '<svg id="root"><rect id="square_1" /></svg>';
    await pumpSvgWidget(tester, commander, svg: otherSvg);
    await pumpUntilHtmlLoaded(tester, 2);

    final loaded = platform.controller!.loadedHtml;
    expect(loaded, hasLength(2));
    expect(loaded.first, contains('id="circle_1"'));
    expect(loaded.last, contains('id="square_1"'));
    expect(
      loaded.last,
      isNot(contains('id="circle_1"')),
      reason: 'the new document must not keep the previous SVG',
    );
  });

  testWidgets('does not reload the document when svgText is unchanged', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);
    await pumpUntilHtmlLoaded(tester, 1);

    await pumpSvgWidget(tester, commander);
    await tester.pump();

    expect(platform.controller!.loadedHtml, hasLength(1));
  });

  testWidgets(
      'drops commands queued for the previous SVG and waits for the new page', (
    tester,
  ) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander);
    await pumpUntilHtmlLoaded(tester, 1);

    commander.execute(RemoveNode(id: 'from_old_svg'));
    await tester.pump();

    await pumpSvgWidget(
      tester,
      commander,
      svg: '<svg id="root"><rect id="square_1" /></svg>',
    );
    await pumpUntilHtmlLoaded(tester, 2);

    final controller = platform.controller!;
    commander.execute(RemoveNode(id: 'from_new_svg'));
    await tester.pump();

    expect(
      controller.executedJavaScript,
      isEmpty,
      reason: 'the reloaded document must report readiness first',
    );

    controller.simulatePageReady();
    await tester.pump();

    expect(
      controller.executedJavaScript,
      ['removeNode("from_new_svg");'],
      reason: 'the command queued for the previous SVG must be dropped',
    );
  });

  testWidgets(
    'ignores readiness from the replaced document before the new one is issued',
    (tester) async {
      var readyCalls = 0;
      final commander = JujubaCommander();

      // Holds the asset read of the new document, so the test controls the
      // exact window in which the previous document is still the issued one.
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Completer<void>? heldAssetRead;
      var holdNextAssetRead = false;
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        if (holdNextAssetRead) {
          holdNextAssetRead = false;
          heldAssetRead = Completer<void>();
          await heldAssetRead!.future;
        }
        return ByteData.sublistView(
          Uint8List.fromList(utf8.encode('// base_js.js')),
        );
      });
      addTearDown(
        () => messenger.setMockMessageHandler('flutter/assets', null),
      );

      await pumpSvgWidget(tester, commander, onPageReady: () => readyCalls++);
      await pumpUntilHtmlLoaded(tester, 1);

      rootBundle.clear();
      holdNextAssetRead = true;
      await pumpSvgWidget(
        tester,
        commander,
        svg: '<svg id="root"><rect id="square_1" /></svg>',
        onPageReady: () => readyCalls++,
      );

      final controller = platform.controller!;
      expect(
        controller.loadedHtml,
        hasLength(1),
        reason: 'the new document is still being assembled',
      );

      // The page that is being replaced finishes loading while the new
      // document has not been handed to the WebView yet.
      controller.simulatePageFinished();
      await tester.pump();

      expect(
        readyCalls,
        0,
        reason: 'the replaced document must not mark the new page ready',
      );

      commander.execute(RemoveNode(id: 'from_new_svg'));
      await tester.pump();

      expect(
        controller.executedJavaScript,
        isEmpty,
        reason: 'commands for the new SVG must wait for the new document',
      );

      heldAssetRead!.complete();
      await pumpUntilHtmlLoaded(tester, 2);
      controller.simulatePageReady();
      await tester.pump();

      expect(readyCalls, 1);
      expect(controller.executedJavaScript, ['removeNode("from_new_svg");']);
    },
  );

  testWidgets('reports readiness for every loaded document', (tester) async {
    var readyCalls = 0;
    final commander = JujubaCommander();
    await pumpSvgWidget(
      tester,
      commander,
      onPageReady: () => readyCalls++,
    );
    await pumpUntilHtmlLoaded(tester, 1);

    platform.controller!.simulatePageReady();
    await tester.pump();
    expect(readyCalls, 1);

    await pumpSvgWidget(
      tester,
      commander,
      svg: '<svg id="root"><rect id="square_1" /></svg>',
      onPageReady: () => readyCalls++,
    );
    await pumpUntilHtmlLoaded(tester, 2);

    platform.controller!.simulatePageReady();
    await tester.pump();

    expect(readyCalls, 2);
  });

  testWidgets('moves the command subscription to a new commander', (
    tester,
  ) async {
    final firstCommander = JujubaCommander();
    final secondCommander = JujubaCommander();
    await pumpSvgWidget(tester, firstCommander);
    await pumpUntilHtmlLoaded(tester, 1);

    platform.controller!.simulatePageReady();
    await tester.pump();

    await pumpSvgWidget(tester, secondCommander);
    await tester.pump();

    firstCommander.execute(RemoveNode(id: 'old_commander'));
    await tester.pump();

    expect(
      platform.controller!.executedJavaScript,
      isEmpty,
      reason: 'the previous commander must no longer reach the WebView',
    );

    secondCommander.execute(RemoveNode(id: 'new_commander'));
    await tester.pump();

    expect(platform.controller!.executedJavaScript, [
      'removeNode("new_commander");',
    ]);
  });

  testWidgets('invokes the latest onElementClick after a rebuild', (
    tester,
  ) async {
    final firstClicks = <NodeInfo>[];
    final secondClicks = <NodeInfo>[];
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander, onElementClick: firstClicks.add);
    await pumpUntilHtmlLoaded(tester, 1);

    platform.controller!.simulatePageReady();
    await tester.pump();

    await pumpSvgWidget(tester, commander, onElementClick: secondClicks.add);
    await tester.pump();

    platform.controller!.simulateElementClick(
      '{"id":"square_1","elementX":1.0,"elementY":2.0,'
      '"cursorX":3.0,"cursorY":4.0}',
    );
    await tester.pump();

    expect(firstClicks, isEmpty);
    expect(secondClicks.single.id, 'square_1');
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
    expect(controller.executedJavaScript.first, 'removeNode("node_1");');
    expect(controller.executedJavaScript.last, 'removeNode("node_100");');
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

    expect(controller.executedJavaScript, ['removeNode("circle_1");']);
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

    expect(controller.executedJavaScript, ['removeNode("after");']);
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

    expect(controller.executedJavaScript, ['removeNode("after");']);
  });

  testWidgets('reports a successful command result to onCommandResult', (
    tester,
  ) async {
    final results = <CommandResult>[];
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander, onCommandResult: results.add);
    await pumpUntilHtmlLoaded(tester, 1);

    final controller = platform.controller!;
    controller.javascriptResult = '{"jujuba":1,"ok":true,"id":"circle_1"}';
    commander
        .execute(UpdateBackgroundColor(id: 'circle_1', colorHex: '#00FF00'));
    await tester.pump();

    controller.simulatePageReady();
    await tester.pump();

    final succeeded = results.single;
    expect(succeeded, isA<CommandSucceeded>());
    expect((succeeded as CommandSucceeded).id, 'circle_1');
  });

  testWidgets('reports a missing id as a structured failure', (tester) async {
    final results = <CommandResult>[];
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander, onCommandResult: results.add);
    await pumpUntilHtmlLoaded(tester, 1);

    final controller = platform.controller!;
    controller.javascriptResult =
        '{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"missing"}';
    commander.execute(UpdateStrokeColor(id: 'missing', colorHex: '#FFFFFF'));
    await tester.pump();

    controller.simulatePageReady();
    await tester.pump();

    final failed = results.single as CommandFailed;
    expect(failed.reason, CommandFailureReason.nodeNotFound);
    expect(failed.code, 'NODE_NOT_FOUND');
    expect(failed.id, 'missing');
    expect(tester.takeException(), isNull);
  });

  testWidgets('unwraps the JSON encoding Android adds to a string result', (
    tester,
  ) async {
    final results = <CommandResult>[];
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander, onCommandResult: results.add);
    await pumpUntilHtmlLoaded(tester, 1);

    final controller = platform.controller!;
    controller.javascriptResult = jsonEncode(
      '{"jujuba":1,"ok":true,"id":"circle_1"}',
    );
    commander.execute(RemoveNode(id: 'circle_1'));
    await tester.pump();

    controller.simulatePageReady();
    await tester.pump();

    expect((results.single as CommandSucceeded).id, 'circle_1');
  });

  testWidgets('keeps draining when onCommandResult throws', (tester) async {
    final commander = JujubaCommander();
    await pumpSvgWidget(
      tester,
      commander,
      onCommandResult: (_) => throw StateError('callback failed'),
    );
    await pumpUntilHtmlLoaded(tester, 1);

    final controller = platform.controller!;
    controller.javascriptResult = '{"jujuba":1,"ok":true,"id":"ignored"}';
    commander.execute(RemoveNode(id: 'first'));
    commander.execute(RemoveNode(id: 'second'));
    await tester.pump();

    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, [
      'removeNode("first");',
      'removeNode("second");',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not report a CustomCommand return value as a result', (
    tester,
  ) async {
    final results = <CommandResult>[];
    final commander = JujubaCommander();
    await pumpSvgWidget(tester, commander, onCommandResult: results.add);
    await pumpUntilHtmlLoaded(tester, 1);

    final controller = platform.controller!;
    controller.javascriptResult = '{"ok":true,"id":"phantom"}';
    commander.execute(
      CustomCommand(jsCode: 'JSON.stringify({ok: true, id: "phantom"});'),
    );
    await tester.pump();

    controller.simulatePageReady();
    await tester.pump();

    expect(controller.executedJavaScript, [
      'JSON.stringify({ok: true, id: "phantom"});',
    ]);
    expect(results, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
