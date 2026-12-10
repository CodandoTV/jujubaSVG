## 2.1.0

- Report command results and fix SVG reactivity, argument escaping and AddRoundedImage attributes
- Commands sent for an id that does not exist now return a structured result instead of throwing a `TypeError` inside the WebView; the new optional `JujubaSVGWidget.onCommandResult` reports `CommandSucceeded` and `CommandFailed` (with `nodeNotFound`/`svgNotFound`) to the app
- The root `<svg>` is captured once when the document loads instead of being looked up on every command, and it keeps resolving nodes inside nested `<svg>` elements
- Queue commands issued while the SVG page is still loading, so commands executed right after the widget is mounted are no longer dropped and no longer fail with `updateBackgroundColor is not defined`
- Raise the minimum Dart SDK to 3.9 and Flutter to 3.35, required by `webview_flutter_platform_interface` 2.15
- Add an optional `onPageReady` callback to `JujubaSVGWidget`, invoked once the page can receive commands, so apps can show a loading indicator instead of a blank WebView
- Add `JujubaCommander.dispose()`, which closes the command stream; calling `execute()` afterwards throws a `StateError`, and the example and docs show where to call it
- Emit every `JujubaCommander` argument as a JavaScript literal: ids and URLs containing quotes, backslashes or newlines no longer produce invalid JavaScript or allow code injection, `AddRoundedImage` numbers are sent unquoted, and `CustomCommand` is documented as running verbatim
- `JujubaSVGWidget` now reacts to rebuilds: a different `svgText` reloads the document, a different `commander` moves the command subscription instead of leaving it on the previous one, and `onPageReady` fires once per loaded document, so a loading indicator can follow an SVG switch; commands queued for the replaced SVG are dropped
- A document that never reports readiness, or that the WebView rejects, is loaded again once; when the retry also fails, the new optional `JujubaSVGWidget.onPageError` reports a `PageLoadFailure` (`loadFailed` or `timedOut`), so an app can show an error and retry instead of being stuck on a loading indicator after a cold start
- `AddRoundedImage` now writes standard SVG attributes without a namespace, always places the image with `x`/`y` (including `circle` targets), creates its rounded clip path once under a reserved `__jujuba_rounded_clip` id (the previous undocumented `roundedShape` id is no longer created), and no longer re-serializes the whole SVG through `innerHTML`, so listeners and references added by a `CustomCommand` survive

## 2.0.1

- Add example/README.md for pub.dev Example tab

## 2.0.0

- Adding support for cursor coordinates and rename the element coordinates to improve dev experience

## 1.1.1

- Solve memory leaks.

## 1.1.0

- Support for custom commands.

## 1.0.4

- Remove CodandoTV logo (not supported).

## 1.0.3

- Update README adding CodandoTV logo.

## 1.0.2

- API documentation
- Extract common javascript code to be an asset instead of an internal string

## 1.0.1

- Update README.md + documentation

## 1.0.0

- Stable version milestone

