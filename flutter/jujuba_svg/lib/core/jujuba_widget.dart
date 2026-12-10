import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jujuba_svg/core/commander/command_result.dart';
import 'package:jujuba_svg/core/commander/jujuba_commander.dart';
import 'package:jujuba_svg/core/constants.dart';
import 'package:jujuba_svg/core/page_load_failure.dart';
import 'package:jujuba_svg/model/node_info.dart';
import 'package:jujuba_svg/util/asset_helper.dart';
import 'package:webview_flutter/webview_flutter.dart';

part 'jujuba_widget_controller.dart';

/// A widget that renders and interacts with SVG content inside a [WebView].
///
/// The [JujubaSVGWidget] provides two-way communication between Flutter and
/// the JavaScript layer responsible for manipulating the SVG.
/// It allows:
/// 1. **Sending commands** to modify the SVG dynamically using [JujubaCommander].
/// 2. **Receiving user interactions**, such as clicks on SVG elements,
///    which are reported via [onElementClick].
///
/// This widget is especially useful for applications that render dynamic,
/// interactive, or data-driven SVGs (e.g., editors, charts, or design tools).
///
/// ---
///
/// ### Example
/// ```dart
/// final commander = JujubaCommander();
///
/// JujubaSVGWidget(
///   svgText: '<svg><circle id="circle1" cx="10" cy="10" r="5" fill="red" /></svg>',
///   commander: commander,
///   onElementClick: (node) {
///     print('Clicked node: ${node.id} at (${node.elementPosition.x}, ${node.elementPosition.y})');
///   },
/// );
///
/// // Later, update the SVG node color dynamically
/// commander.execute(UpdateBackgroundColor(
///   id: 'circle1',
///   colorHex: '#00FF00',
/// ));
/// ```
///
/// ---
///
/// ### How it works
/// - Loads an HTML document containing the provided [svgText].
/// - Sets up a JavaScript channel ([jujubaFlutterChannelName]) to receive messages from the SVG.
/// - Forwards Dart-to-JavaScript commands via the [JujubaCommander].
/// - **Queues** the commands issued before the page is ready and runs them in
///   the order they were issued, once the page reports it is ready.
/// - Reports readiness through [onPageReady], so a loading indicator can be
///   shown until the SVG is actually rendered.
/// - Loads the document again when it never reports readiness, and reports
///   [onPageError] once the attempts are exhausted, so a failed WebView load
///   never leaves the app waiting forever.
/// - When an SVG element is clicked, the WebView sends a message back,
///   which is parsed into a [NodeInfo] and passed to [onElementClick].
/// - **Reacts to rebuilds**: a new [svgText] reloads the document with the new
///   markup, and a new [commander] moves the command subscription to it.
///
/// ---
///
/// ### Parameters
/// - [svgText]: The raw SVG markup to render inside the WebView. When the
///   parent rebuilds the widget with a different value, the WebView loads a new
///   document built from it.
/// - [commander]: The [JujubaCommander] responsible for dispatching commands
///   as JavaScript calls. The widget does not own it: it only cancels its own
///   subscription when disposed or when a rebuild hands it a different
///   commander, and never calls [JujubaCommander.dispose]. The caller creates
///   the commander and disposes it when it is no longer needed.
/// - [onElementClick]: Callback invoked when an SVG element is clicked.
///   Receives a [NodeInfo] describing the clicked node. The latest callback
///   passed to a rebuild is the one that gets invoked.
/// - [onPageReady]: Optional callback invoked once the page can receive
///   commands, so a loading indicator can be replaced by the rendered SVG.
/// - [onCommandResult]: Optional callback invoked with the outcome of every
///   command jujubaSVG executes, so a missing id is observable instead of
///   failing inside the WebView.
/// - [onPageError]: Optional callback invoked when the document could not be
///   loaded even after the automatic retry, so the app can show an error and
///   offer a retry instead of waiting for a page that will never be ready.
///
/// ---
///
/// ### Requirements
/// - JavaScript must be enabled in the WebView.
class JujubaSVGWidget extends StatefulWidget {
  /// The raw SVG markup that will be rendered inside the WebView.
  ///
  /// Changing it reloads the document; the commands queued for the previous
  /// SVG are dropped, because they address nodes the new one may not contain.
  final String svgText;

  /// The command dispatcher used to send JavaScript commands to manipulate the SVG.
  final JujubaCommander commander;

  /// Callback triggered when an SVG element is clicked,
  /// providing a [NodeInfo] object that contains the element’s ID and coordinates.
  final Function(NodeInfo) onElementClick;

  /// Called once the page is ready to receive commands.
  ///
  /// Use it to replace a loading indicator with the rendered SVG. It is invoked
  /// at most once per loaded document — either when the page reports readiness
  /// or when the fallback triggers — so a new [svgText] reports readiness again
  /// for the document it loads. It is never invoked after the widget is
  /// disposed.
  final VoidCallback? onPageReady;

  /// Called after jujubaSVG executes a command, with the outcome reported by
  /// the JavaScript layer.
  ///
  /// The callback receives a [CommandSucceeded] when the command was applied
  /// and a [CommandFailed] when it was rejected — for example
  /// [CommandFailureReason.nodeNotFound] for an id that is not in the SVG.
  /// Results are reported in the order the commands were executed.
  ///
  /// The return value of a `CustomCommand` is not a jujubaSVG result, so it is
  /// not reported here. A callback that throws is logged and does not stop the
  /// queued commands behind it.
  final void Function(CommandResult)? onCommandResult;

  /// Called when the SVG document could not be loaded into the WebView.
  ///
  /// jujubaSVG hands the document to the WebView more than once before giving
  /// up: a document that never reports readiness is loaded again, so a
  /// transient cold-start failure usually recovers on its own. Only when the
  /// last attempt fails does this callback run, at most once per document, so
  /// the app can show an error and retry instead of waiting forever.
  ///
  /// Remounting the widget with a new [Key] after a failure is the full retry:
  /// it recreates the WebView controller as well as the document.
  ///
  /// It is never invoked after the widget is disposed, and a callback that
  /// throws is logged without affecting the widget.
  final void Function(PageLoadFailure)? onPageError;

  /// Creates a [JujubaSVGWidget].
  const JujubaSVGWidget({
    super.key,
    required this.svgText,
    required this.commander,
    required this.onElementClick,
    this.onPageReady,
    this.onCommandResult,
    this.onPageError,
  });

  @override
  State<StatefulWidget> createState() => _JujubaWebViewState();
}

class _JujubaWebViewState extends State<JujubaSVGWidget> {
  late final _JujubaSVGController _controller;

  @override
  void initState() {
    super.initState();

    _controller = _JujubaSVGController(
      svgText: widget.svgText,
      commander: widget.commander,
      onElementClick: widget.onElementClick,
      onPageReady: widget.onPageReady,
      onCommandResult: widget.onCommandResult,
      onPageError: widget.onPageError,
    );
  }

  /// Applies the changes a parent rebuild brings to this widget.
  ///
  /// The latest callbacks replace the previous ones, a different
  /// [JujubaSVGWidget.commander] moves the command subscription, and a
  /// different [JujubaSVGWidget.svgText] reloads the document.
  @override
  void didUpdateWidget(JujubaSVGWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    _controller.updateCallbacks(
      onElementClick: widget.onElementClick,
      onPageReady: widget.onPageReady,
      onCommandResult: widget.onCommandResult,
      onPageError: widget.onPageError,
    );

    if (oldWidget.commander != widget.commander) {
      _controller.useCommander(widget.commander);
    }

    if (oldWidget.svgText != widget.svgText) {
      _controller.loadSvg(widget.svgText);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) =>
          WebViewWidget(controller: _controller.webViewController),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
