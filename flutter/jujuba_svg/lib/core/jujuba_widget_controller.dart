part of 'jujuba_widget.dart';

/// Owns the WebView session behind [JujubaSVGWidget].
///
/// The widget creates it, forwards configuration changes to it and disposes it.
/// Keeping the session logic here leaves the widget to build the WebView, and
/// [ChangeNotifier] reports when the page becomes ready or the document fails
/// to load.
class _JujubaSVGController extends ChangeNotifier {
  /// Creates the controller for [svgText] and starts loading the document.
  ///
  /// [onElementClick] and the other callbacks are the widget's current
  /// callbacks; [updateCallbacks] replaces them when the widget rebuilds.
  _JujubaSVGController({
    required String svgText,
    required JujubaCommander commander,
    required Function(NodeInfo) onElementClick,
    VoidCallback? onPageReady,
    void Function(CommandResult)? onCommandResult,
    void Function(PageLoadFailure)? onPageError,
  }) : _svgText = svgText,
       _commander = commander,
       _onElementClick = onElementClick,
       _onPageReady = onPageReady,
       _onCommandResult = onCommandResult,
       _onPageError = onPageError {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        jujubaFlutterChannelName,
        onMessageReceived: (message) => _processJSMessage(message.message),
      );

    unawaited(
      _webViewController.setNavigationDelegate(
        NavigationDelegate(onPageFinished: (_) => _markPageReady()),
      ),
    );

    // Subscribe before the page is loaded, so commands executed right after the
    // widget is mounted are queued instead of being dropped.
    _streamSubscription = _commander.stream.listen(_enqueueCommand);

    unawaited(_loadHtml());
  }

  /// The path of the JavaScript bridge asset, published by this package.
  static const _baseJSAssetPath = 'packages/jujuba_svg/js/base_js.js';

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

  late final WebViewController _webViewController;

  late JujubaCommander _commander;
  late String _svgText;
  late Function(NodeInfo) _onElementClick;
  VoidCallback? _onPageReady;
  void Function(CommandResult)? _onCommandResult;
  void Function(PageLoadFailure)? _onPageError;

  StreamSubscription<String>? _streamSubscription = null;

  /// Commands received from the commander that were not sent to the WebView
  /// yet, in the order they were issued.
  final List<String> _pendingCommands = <String>[];

  /// Whether the page reported that it can receive JavaScript commands.
  bool _isPageReady = false;

  /// Whether [_drainCommands] is currently sending queued commands.
  bool _isDraining = false;

  /// Whether this controller was disposed; no WebView calls happen afterwards.
  bool _isDisposed = false;

  /// Fires when the page takes too long to report readiness.
  Timer? _readinessTimer;

  /// Fires when the issued document does not report readiness in time.
  Timer? _pageWatchdog;

  /// How many times the current document was handed to the WebView.
  int _loadAttempt = 1;

  /// Whether the current document already reported its load failure.
  bool _didReportPageError = false;

  /// Incremented by every `_loadHtml` call. A load that finishes after a newer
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

  /// The controller rendering the current document.
  WebViewController get webViewController => _webViewController;

  /// Replaces the callbacks of the widget that just rebuilt.
  void updateCallbacks({
    required Function(NodeInfo) onElementClick,
    VoidCallback? onPageReady,
    void Function(CommandResult)? onCommandResult,
    void Function(PageLoadFailure)? onPageError,
  }) {
    _onElementClick = onElementClick;
    _onPageReady = onPageReady;
    _onCommandResult = onCommandResult;
    _onPageError = onPageError;
  }

  /// Moves the command subscription from the previous commander to [commander].
  void useCommander(JujubaCommander commander) {
    if (_isDisposed) return;

    _streamSubscription?.cancel();
    _commander = commander;
    _streamSubscription = commander.stream.listen(_enqueueCommand);
  }

  /// Loads [svgText] as a new document.
  ///
  /// Commands queued for the previous SVG are dropped: they address nodes the
  /// new document may not contain. The page is marked as not ready, so
  /// commands issued right after the rebuild wait for the new document instead
  /// of running against a page that is being replaced.
  void loadSvg(String svgText) {
    if (_isDisposed) return;

    _svgText = svgText;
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

    final svgText = _svgText;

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
      await _webViewController.loadHtmlString(completeHtml);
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

    notifyListeners();

    debugPrint(
      'JujubaSVG: could not load the SVG document after $_loadAttempt '
      'attempt(s): ${failure.reason.name} (${failure.error})',
    );

    try {
      _onPageError?.call(failure);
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

  /// Queues a command emitted by the commander.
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
      _readinessTimer ??= Timer(_readinessFallbackTimeout, _onReadinessTimeout);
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

    notifyListeners();

    try {
      _onPageReady?.call();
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
      final result = await _webViewController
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
      _onCommandResult?.call(commandResult);
    } catch (error) {
      debugPrint('JujubaSVG: onCommandResult threw: $error');
    }
  }

  /// Handles messages sent from the JavaScript layer.
  ///
  /// [jujubaReadyMessage] marks the page as ready. Click messages use the JSON
  /// format with keys `id`, `elementX`, `elementY`, `cursorX`, `cursorY`, are
  /// converted into a [NodeInfo] via [NodeInfo.fromJson] and invoke
  /// [JujubaSVGWidget.onElementClick].
  void _processJSMessage(String jsMessage) {
    if (jsMessage == jujubaReadyMessage) {
      _markPageReady();
      return;
    }

    try {
      final nodeInfo = NodeInfo.fromJson(jsMessage);
      _onElementClick(nodeInfo);
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;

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
