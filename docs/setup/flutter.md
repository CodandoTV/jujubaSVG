# Flutter

## Minimum Requirements

- Dart ^3.9.0+
- Flutter 3.35.0+

## 1. Add the Dependency

You need to add jujuba_svg library in your `pubspec.yaml`:

```yaml
dependencies:
  jujuba_svg: ^1.1.1
```

For Android, make sure your application has internet permission. This is required to run javascript commands.

```xml
<uses-permission android:name="android.permission.INTERNET" />
```

## 2. Define your Commander

Let's say you want to use the library in your `my_beatiful_screen.dart`. You need to initialize the controller, so hold it in a `StatefulWidget`: the commander owns a stream and has to be disposed when the screen goes away (step 4).

```dart
class MyBeautifulScreen extends StatefulWidget {
  const MyBeautifulScreen({super.key});

  @override
  State<MyBeautifulScreen> createState() => _MyBeautifulScreenState();
}

class _MyBeautifulScreenState extends State<MyBeautifulScreen> {
  final JujubaCommander commander = JujubaCommander();

  //...
}
```

## 3. Declare the Widget to render the SVG

The library provides a widget called `JujubaSVGWidget`, there you can the `commander`, `svgText`, and `onElementClick`.

- `commander`: allow you to send commands to manipulate the SVG;

- `svgText`: your SVG;

- `onElementClick`: callback to intercept click events in your SVG.

```dart
class _MyBeautifulScreenState extends State<MyBeautifulScreen> {
  //...

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: JujubaSVGWidget(
        commander: commander,
        svgText: svgText,
        onElementClick: (nodeInfo) {},
      ),
    );
  }
}
```

Don't forget:

- `svgText` should contain all content of your SVG file.

### Loading and errors

The WebView needs a moment before the SVG is rendered. Use `onPageReady` to
replace a loading indicator once the SVG can receive commands, and `onPageError`
to react when it cannot be loaded:

```dart
JujubaSVGWidget(
  key: ValueKey(_renderAttempt),
  commander: commander,
  svgText: svgText,
  onElementClick: (nodeInfo) {},
  onPageReady: () => setState(() => _isLoading = false),
  onPageError: (failure) => setState(() {
    _isLoading = false;
    _renderFailure = failure;
  }),
);
```

jujubaSVG loads the document again when it never reports readiness, so a cold
start that fails once usually recovers without the app noticing. When the retry
also fails, `onPageError` receives a `PageLoadFailure` whose `reason` is
`loadFailed` (the bridge script or the WebView rejected the document) or
`timedOut` (the document never reported readiness), plus the underlying `error`.

To retry, remount the widget with a new `Key`: that recreates the WebView
controller as well as the document, which is what recovers a stuck WebView.

```dart
void _retryRender() {
  setState(() {
    _renderFailure = null;
    _isLoading = true;
    _renderAttempt++; // passed to JujubaSVGWidget(key: ValueKey(_renderAttempt))
  });
}
```

## 4. Dispose the Commander

The commander owns the stream it exposes, so dispose it from `State.dispose`:

```dart
@override
void dispose() {
  commander.dispose();
  super.dispose();
}
```

After `dispose()` the stream closes and any later call to `execute()` throws a `StateError`; calling `dispose()` more than once is harmless.

`JujubaSVGWidget` never disposes the commander it receives — it only cancels its own subscription — so the lifetime of the commander stays in your hands.
