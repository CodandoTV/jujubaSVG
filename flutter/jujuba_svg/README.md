# Welcome to the JujubaSVG library

Welcome to the jujubaSVG library! A CodandoTV library 👋

jujubaSVG is a user-friendly library for handling SVG files in Flutter applications. It enables granular manipulation of SVG elements - you can access any element by its ID to modify properties like background color, stroke, and other attributes.

📚 Check our documentation [here](https://codandotv.github.io/jujubaSVG/).

## How to use?

Let's say you want to use the library in your `my_beatiful_screen.dart`. You need to
initialize the controller, and since the commander owns a stream, hold it in a
`StatefulWidget` so it can be disposed:

```dart
class MyBeautifulScreen extends StatefulWidget {
  const MyBeautifulScreen({super.key});

  @override
  State<MyBeautifulScreen> createState() => _MyBeautifulScreenState();
}

class _MyBeautifulScreenState extends State<MyBeautifulScreen> {
  final JujubaCommander commander = JujubaCommander();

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

  @override
  void dispose() {
    commander.dispose();
    super.dispose();
  }
}
```

`JujubaSVGWidget` never disposes the commander it receives, so `dispose()` stays
the caller's responsibility. After it runs the stream closes and any later
`execute()` throws a `StateError`.

The library provides a widget called `JujubaSVGWidget`, there you can the `commander`, `svgText`, and `onElementClick`.

- `commander`: allow you to send commands to manipulate the SVG;

- `svgText`: your SVG;

- `onElementClick`: callback to intercept click events in your SVG.

- `onPageReady`: optional callback fired once the SVG can receive commands, so a
loading indicator can be replaced by the rendered SVG;

- `onPageError`: optional callback fired when the document could not be loaded
even after the automatic retry, so the app can show an error and retry instead
of waiting for a page that will never be ready.

### Sample project

More details you can check in our [sample project](https://github.com/CodandoTV/jujubaSVG/tree/main/flutter/sample).

### How to contribute?

- Fork this [repository](https://github.com/CodandoTV/jujubaSVG);

- Solve an issue, or do any improvement you want;

- Open a PR to the origin repository.

As soon the PR is reviewed and merged, your update will be available.


