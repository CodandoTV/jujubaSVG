import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jujuba_svg/core/commander/command_result.dart';
import 'package:jujuba_svg/core/commander/jujuba_commander.dart';
import 'package:jujuba_svg/core/constants.dart';
import 'package:jujuba_svg/core/page_load_failure.dart';
import 'package:jujuba_svg/model/node_info.dart';
import 'package:jujuba_svg/util/asset_helper.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
  /// The path of the JavaScript bridge asset, published by this package.
  static const _baseJSAssetPath = 'packages/jujuba_svg/js/base_js.js';

  late final WebViewController _controller;

  StreamSubscription<String>? _streamSubscription = null;

  /// Commands received from [JujubaCommander] that were not sent to the WebView
  /// yet, in the order they were issued.
  final List<String> _pendingCommands = <String>[];

  /// Whether the page reported that it can receive JavaScript commands.
  bool _isPageReady = false;

  /// Whether [_drainCommands] is currently sending queued commands.
  bool _isDraining = false;

  /// Whether this state was disposed; no WebView calls happen afterwards.
  bool _isDisposed = false;

  /// Maximum number of commands kept while the page is not ready. When the
  /// limit is exceeded, the oldest command is dropped.
  static const _maxPendingCommands = 100;

  /// How long to wait for the page's readiness handshake after the first
  /// command is queued before running the queue anyway.
  static const _readinessFallbackTimeout = Duration(seconds: 10);

  /// How long a single command may take before it is logged as timed out and
  /// the next queued command runs.
  static const _commandTimeout = Duration(seconds: 10);

  /// How long the document has to report readiness before it is loaded again.
  static const _pageReadyTimeout = Duration(seconds: 10);

  /// How many times a document is handed to the WebView before the load
  /// failure is reported through [JujubaSVGWidget.onPageError].
  static const _maxPageLoadAttempts = 2;

  /// Fires when the page takes too long to report readiness.
  Timer? _readinessTimer;

  /// Fires when the issued document does not report readiness in time.
  Timer? _pageWatchdog;

  /// How many times the current document was handed to the WebView.
  int _loadAttempt = 1;

  /// Whether the current document already reported its load failure.
  bool _didReportPageError = false;

  /// Incremented by every [_loadHtml] call. A load that finishes after a newer
  /// one started compares its own generation with this field and drops its
  /// document instead of overwriting the newer one.
  int _loadGeneration = 0;

  /// Generation of the document the WebView was last handed.
  ///
  /// Readiness is only accepted while this matches [_loadGeneration], so a
  /// signal from a document that is being replaced cannot mark the new one
  /// ready. Zero means nothing was issued yet: the first load has no replaced
  /// document a signal could be misrouted to.
  int _issuedGeneration = 0;

  _JujubaWebViewState();

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        jujubaFlutterChannelName,
        onMessageReceived: (message) => {_processJSMessage(message.message)},
      );

    unawaited(
      _controller.setNavigationDelegate(
        NavigationDelegate(onPageFinished: (_) => _markPageReady()),
      ),
    );

    // Subscribe before the page is loaded, so commands executed right after the
    // widget is mounted are queued instead of being dropped.
    _streamSubscription = widget.commander.stream.listen(_enqueueCommand);

    unawaited(_loadHtml());
  }

  /// Applies the changes a parent rebuild brings to this widget.
  ///
  /// A different [JujubaSVGWidget.commander] moves the command subscription to
  /// the new commander, so the widget stops listening to the old one. A
  /// different [JujubaSVGWidget.svgText] reloads the document.
  @override
  void didUpdateWidget(JujubaSVGWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.commander != widget.commander) {
      _streamSubscription?.cancel();
      _streamSubscription = widget.commander.stream.listen(_enqueueCommand);
    }

    if (oldWidget.svgText != widget.svgText) {
      _reloadSvg();
    }
  }

  /// Loads a new document after [JujubaSVGWidget.svgText] changed.
  ///
  /// Commands queued for the previous SVG are dropped: they address nodes the
  /// new document may not contain. The page is marked as not ready, so
  /// commands issued right after the rebuild wait for the new document instead
  /// of running against a page that is being replaced.
  void _reloadSvg() {
    _isPageReady = false;
    _readinessTimer?.cancel();
    _readinessTimer = null;
    _pageWatchdog?.cancel();
    _pageWatchdog = null;
    _didReportPageError = false;

    if (_pendingCommands.isNotEmpty) {
      debugPrint(
        'JujubaSVG: dropping ${_pendingCommands.length} command(s) that were '
        'queued for the previous SVG.',
      );
      _pendingCommands.clear();
    }

    unawaited(_loadHtml());
  }

  /// Starts loading the current document as a new generation.
  ///
  /// Every call replaces the document the WebView was handed before and resets
  /// the load attempts, so a reload of a different SVG gets its own retry.
  Future<void> _loadHtml() async {
    final generation = ++_loadGeneration;
    _loadAttempt = 1;
    _didReportPageError = false;
    await _issueDocument(generation);
  }

  /// Reads the bridge script and hands the document to the WebView.
  ///
  /// The document is retried once ([_maxPageLoadAttempts]) when the bridge
  /// script cannot be read, when the WebView rejects it, or when it never
  /// reports readiness ([_pageWatchdog]). When the last attempt also fails,
  /// [JujubaSVGWidget.onPageError] reports the [PageLoadFailure] instead of
  /// leaving the app waiting for a page that will never be ready.
  Future<void> _issueDocument(int generation) async {
    if (_isDisposed || generation != _loadGeneration) return;

    final svgText = widget.svgText;

    // Armed before the document is handed over, so a load that never calls back
    // is still noticed. Readiness cancels it.
    _pageWatchdog?.cancel();
    _pageWatchdog = Timer(_pageReadyTimeout, () => _onPageWatchdog(generation));

    try {
      final baseJS = await AssetHelper.loadAssetContent(_baseJSAssetPath);
      if (_isDisposed || generation != _loadGeneration) return;

      final completeHtml = baseHtml
          .replaceFirst(htmlBaseJSMarker, baseJS)
          .replaceFirst(htmlSVGMarker, svgText);

      // Record the generation before the document is handed over: readiness
      // signals start arriving from this point on, and from here they belong to
      // this document rather than the one it replaces.
      _issuedGeneration = generation;
      await _controller.loadHtmlString(completeHtml);
    } catch (error) {
      if (_isDisposed || generation != _loadGeneration) return;
      unawaited(_retryOrReportError(error, generation));
    }
  }

  /// Loads the same document again after a failed attempt, or reports the
  /// failure once the attempts are exhausted.
  ///
  /// The retry keeps the generation and the queued commands: the document is
  /// the same one, so a command issued for the previous attempt still targets
  /// nodes the retried document contains.
  Future<void> _retryOrReportError(Object error, int generation) async {
    if (_isDisposed || generation != _loadGeneration) return;

    if (_loadAttempt < _maxPageLoadAttempts) {
      _loadAttempt++;
      debugPrint(
        'JujubaSVG: loading the SVG document again (attempt $_loadAttempt of '
        '$_maxPageLoadAttempts): $error',
      );
      await _issueDocument(generation);
      return;
    }

    _reportPageError(error);
  }

  /// Reports the load failure to [JujubaSVGWidget.onPageError], at most once
  /// per document.
  void _reportPageError(Object error) {
    if (_isDisposed || _didReportPageError) return;

    _didReportPageError = true;
    _pageWatchdog?.cancel();
    _pageWatchdog = null;
    final failure = PageLoadFailure(
      reason: error is TimeoutException
          ? PageLoadFailureReason.timedOut
          : PageLoadFailureReason.loadFailed,
      error: error,
    );

    debugPrint(
      'JujubaSVG: could not load the SVG document after $_loadAttempt '
      'attempt(s): ${failure.reason.name} (${failure.error})',
    );

    try {
      widget.onPageError?.call(failure);
    } catch (callbackError) {
      debugPrint('JujubaSVG: onPageError threw: $callbackError');
    }
  }

  /// Loads the document again when it never reported readiness.
  void _onPageWatchdog(int generation) {
    if (_isDisposed || _isPageReady || generation != _loadGeneration) return;

    final timeout = TimeoutException(
      'The SVG document did not report readiness within '
      '${_pageReadyTimeout.inSeconds}s.',
    );
    debugPrint(
      'JujubaSVG: no readiness after ${_pageReadyTimeout.inSeconds}s '
      '(attempt $_loadAttempt of $_maxPageLoadAttempts).',
    );

    unawaited(_retryOrReportError(timeout, generation));
  }

  /// Queues a command emitted by the [JujubaCommander].
  ///
  /// Commands are only sent to the WebView once the page is ready, so commands
  /// issued while the page is still loading are not lost. The queue is bounded
  /// and falls back to running after [_readinessFallbackTimeout], so a page
  /// that never reports readiness cannot withhold commands forever.
  void _enqueueCommand(String jsCommand) {
    if (_isDisposed) return;

    if (_pendingCommands.length >= _maxPendingCommands) {
      _pendingCommands.removeAt(0);
      debugPrint(
        'JujubaSVG: dropping the oldest queued command because more than '
        '$_maxPendingCommands commands are waiting for the page to be ready.',
      );
    }

    _pendingCommands.add(jsCommand);

    if (_isPageReady) {
      unawaited(_drainCommands());
    } else {
      _readinessTimer ??= Timer(
        _readinessFallbackTimeout,
        _onReadinessTimeout,
      );
    }
  }

  /// Sends every queued command to the WebView, one at a time, in issue order.
  ///
  /// Commands that arrive while the queue is being drained are appended to the
  /// same queue, so they never overtake the ones that were already waiting.
  /// The loop also stops when the page stops being ready, so a drain that was
  /// already running cannot push commands into a document being reloaded.
  Future<void> _drainCommands() async {
    if (_isDraining) return;

    _isDraining = true;
    try {
      while (_pendingCommands.isNotEmpty && !_isDisposed && _isPageReady) {
        await _runJavascript(_pendingCommands.removeAt(0));
      }
    } finally {
      _isDraining = false;
    }
  }

  /// Marks the page as ready to receive commands and flushes the queue.
  ///
  /// The page announces its readiness by posting [jujubaReadyMessage] through
  /// the JavaScript channel; [NavigationDelegate.onPageFinished] is used as a
  /// fallback. Both are idempotent, so [JujubaSVGWidget.onPageReady] is called
  /// once.
  ///
  /// A signal that arrives while a newer document is still being assembled
  /// belongs to the document being replaced and is ignored: accepting it would
  /// mark the new page ready and run the commands queued for the new SVG
  /// against the old document. [force] is only used by the fallback timeout,
  /// where the alternative is never running the queue; it is ignored once the
  /// document was reported as failed, because running commands against it
  /// cannot succeed and a real readiness signal would contradict the error.
  void _markPageReady({bool force = false}) {
    if (_isDisposed) return;

    if (force && _didReportPageError) return;

    // A signal from a document that has been replaced belongs to the old page,
    // which is still the issued one while the new document is assembled. On
    // the first load nothing has been issued yet, so there is no old document
    // a signal could be misrouted to and it is accepted.
    final replacesIssuedDocument =
        _issuedGeneration != 0 && _issuedGeneration != _loadGeneration;
    if (!force && replacesIssuedDocument) return;

    if (_isPageReady) return;

    _isPageReady = true;
    _readinessTimer?.cancel();
    _readinessTimer = null;
    _pageWatchdog?.cancel();
    _pageWatchdog = null;

    try {
      widget.onPageReady?.call();
    } catch (error) {
      debugPrint('JujubaSVG: onPageReady threw: $error');
    }

    unawaited(_drainCommands());
  }

  /// Runs the queued commands when the page never reports readiness.
  void _onReadinessTimeout() {
    if (_isPageReady || _isDisposed) return;

    debugPrint(
      'JujubaSVG: the page did not report readiness within '
      '${_readinessFallbackTimeout.inSeconds}s; running queued commands anyway.',
    );
    _markPageReady(force: true);
  }

  /// Runs the provided JavaScript command inside the WebView.
  ///
  /// The command's structured result is logged and forwarded through
  /// [JujubaSVGWidget.onCommandResult]. A command that throws or times out is
  /// logged and does not block the commands behind it.
  Future<void> _runJavascript(String jsCommand) async {
    try {
      final result = await _controller
          .runJavaScriptReturningResult(jsCommand)
          .timeout(_commandTimeout);
      _reportCommandResult(CommandResult.fromJavaScriptResult(result), result);
    } catch (error) {
      debugPrint('JujubaSVG: could not run "$jsCommand": $error');
    }
  }

  /// Logs a command result and forwards it to
  /// [JujubaSVGWidget.onCommandResult].
  ///
  /// [rawResult] only feeds the log line of a value that is not a jujubaSVG
  /// result, so a `CustomCommand` return value stays visible while it is not
  /// mistaken for a jujubaSVG outcome.
  void _reportCommandResult(CommandResult? commandResult, Object? rawResult) {
    if (commandResult == null) {
      debugPrint(rawResult.toString());
      return;
    }

    switch (commandResult) {
      case CommandFailed():
        final errorCode = commandResult.code ?? 'UNKNOWN';
        final id = commandResult.id;
        debugPrint(
          'JujubaSVG: command failed: $errorCode${id == null ? '' : ' (id: $id)'}',
        );
      case CommandSucceeded():
        debugPrint('JujubaSVG: command succeeded: ${commandResult.id}');
    }

    if (_isDisposed) return;

    try {
      widget.onCommandResult?.call(commandResult);
    } catch (error) {
      debugPrint('JujubaSVG: onCommandResult threw: $error');
    }
  }

  /// Handles messages sent from the JavaScript layer.
  ///
  /// [jujubaReadyMessage] is forwarded to [_markPageReady]. Click messages use
  /// the JSON format with keys `id`, `elementX`, `elementY`, `cursorX`,
  /// `cursorY`, are converted into a [NodeInfo] via [NodeInfo.fromJson] and
  /// invoke [onElementClick].
  void _processJSMessage(String jsMessage) {
    if (jsMessage == jujubaReadyMessage) {
      _markPageReady();
      return;
    }

    try {
      final nodeInfo = NodeInfo.fromJson(jsMessage);
      widget.onElementClick(nodeInfo);
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(
      controller: _controller,
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _readinessTimer?.cancel();
    _readinessTimer = null;
    _pageWatchdog?.cancel();
    _pageWatchdog = null;

    _streamSubscription?.cancel();

    if (_pendingCommands.isNotEmpty) {
      debugPrint(
        'JujubaSVG: dropping ${_pendingCommands.length} command(s) that were '
        'not delivered before the widget was disposed.',
      );
      _pendingCommands.clear();
    }

    super.dispose();
  }
}
