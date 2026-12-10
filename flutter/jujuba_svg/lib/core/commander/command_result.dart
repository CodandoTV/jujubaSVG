import 'dart:convert';

/// The outcome of a command executed by jujubaSVG inside the WebView.
///
/// Commands never throw inside the WebView: the JavaScript layer returns a
/// JSON result and jujubaSVG parses it into one of the subclasses. A command
/// that targets an id that is not in the document completes with
/// [CommandFailed] and [CommandFailureReason.nodeNotFound] instead of failing
/// silently.
///
/// A result is tagged with the `jujuba` discriminator
/// (`{"jujuba":1,"ok":true,...}`), and the parser ignores any payload without
/// it, so the return value of a `CustomCommand` is never reported as a result.
sealed class CommandResult {
  /// Creates a command result.
  const CommandResult();

  /// Parses the raw value returned by
  /// `WebViewController.runJavaScriptReturningResult`.
  ///
  /// The platform encodings differ: Android returns the JSON string quoted and
  /// escaped (`"{\"jujuba\":1,\"ok\":true}"`), WebKit returns the string
  /// itself (`{"jujuba":1,"ok":true}`), and a bridged object may arrive as a
  /// [Map]. This method unwraps at most one JSON-string layer, requires the
  /// `jujuba` discriminator, and returns `null` for a value that is not a
  /// jujubaSVG result, such as the return value of a `CustomCommand`.
  static CommandResult? fromJavaScriptResult(Object? result) {
    final payload = _decodePayload(result);
    if (payload is! Map) return null;
    if (payload['jujuba'] != 1) return null;

    final ok = payload['ok'];
    if (ok is! bool) return null;

    final rawId = payload['id'];
    final id = rawId is String ? rawId : null;
    if (ok) return CommandSucceeded(id: id);

    final rawCode = payload['error'];
    final code = rawCode is String ? rawCode : null;
    return CommandFailed(reason: _failureReason(code), code: code, id: id);
  }

  /// Decodes a JavaScript value that may have been JSON-encoded twice.
  ///
  /// Android wraps a JavaScript string in another JSON string, so a result may
  /// need two decodes: one for the bridge encoding and one for the payload.
  /// Anything that does not decode is not a jujubaSVG result.
  static Object? _decodePayload(Object? result) {
    var value = result;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (value is! String) return value;
      try {
        value = jsonDecode(value.trim());
      } on FormatException {
        return null;
      }
    }
    return value;
  }

  /// Maps the JavaScript error code to a [CommandFailureReason].
  static CommandFailureReason _failureReason(String? code) => switch (code) {
    'NODE_NOT_FOUND' => CommandFailureReason.nodeNotFound,
    'SVG_NOT_FOUND' => CommandFailureReason.svgNotFound,
    _ => CommandFailureReason.unknown,
  };
}

/// A command that jujubaSVG applied to the document.
final class CommandSucceeded extends CommandResult {
  /// Creates a successful result.
  ///
  /// [id] is the target element id for node commands and `null` for the root
  /// background color.
  const CommandSucceeded({this.id});

  /// The id of the element the command targeted, when it has one.
  final String? id;
}

/// A command that jujubaSVG rejected.
final class CommandFailed extends CommandResult {
  /// Creates a failure result.
  const CommandFailed({required this.reason, this.code, this.id});

  /// The normalized reason for the failure.
  final CommandFailureReason reason;

  /// The error code reported by the JavaScript layer, for example
  /// `NODE_NOT_FOUND`.
  ///
  /// It is kept verbatim, so a newer jujubaSVG error can still be inspected
  /// when [reason] is [CommandFailureReason.unknown].
  final String? code;

  /// The id of the element the command targeted, when it has one.
  final String? id;
}

/// Why jujubaSVG rejected a command.
enum CommandFailureReason {
  /// No element with the command's id exists in the document.
  nodeNotFound,

  /// The document has no root `<svg>` element.
  svgNotFound,

  /// The JavaScript layer reported an error this version does not know.
  unknown,
}
