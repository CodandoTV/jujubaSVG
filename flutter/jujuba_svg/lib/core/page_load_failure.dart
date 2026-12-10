/// Why jujubaSVG could not load the SVG document into the WebView.
///
/// A document is handed to the WebView at least once before a failure is
/// reported: jujubaSVG loads a document that never reports readiness again, so
/// a transient failure usually fixes itself without the app noticing. Only a
/// document that fails every attempt is reported through
/// `JujubaSVGWidget.onPageError`.
enum PageLoadFailureReason {
  /// The bridge script could not be read, or the WebView rejected the document.
  loadFailed,

  /// The document was handed to the WebView but never reported readiness.
  timedOut,
}

/// A document that jujubaSVG could not load.
///
/// It is reported through `JujubaSVGWidget.onPageError`, so an app can show an
/// error and offer a retry instead of waiting for a page that will never be
/// ready.
final class PageLoadFailure {
  /// Creates a load failure.
  const PageLoadFailure({required this.reason, this.error});

  /// What went wrong while loading the document.
  final PageLoadFailureReason reason;

  /// The underlying error, when the failure came from a thrown error.
  ///
  /// It is `null` when the document simply never reported readiness, in which
  /// case [reason] is [PageLoadFailureReason.timedOut].
  final Object? error;
}
