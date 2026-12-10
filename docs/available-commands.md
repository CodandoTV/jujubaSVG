# Available Commands 📐

jujubaSVG already provides some commands. This page we will demonstrate how to use them in Kotlin and Dart (Flutter).

!!!tip "Support added — Kotlin v1.3.0+ (KMP from v1.4.0) / Flutter v1.1.0+"

## Command results

Every command returns a structured result, and jujubaSVG reports it to your app through `onCommandResult`. A command for an id that is not in the SVG no longer fails inside the WebView: it completes with a failure that names the reason.

```kotlin
// KOTLIN
JujubaSVG(
    svgText = svgText,
    commander = jujubaCommander,
    onElementClick = { },
    onCommandResult = { result ->
        when (result) {
            is CommandResult.Success -> {
                // The command was applied to result.id.
            }
            is CommandResult.Failure -> when (result.reason) {
                CommandFailureReason.NodeNotFound -> {
                    // No element with result.id exists in the SVG.
                }
                CommandFailureReason.SvgNotFound -> {
                    // The document has no root <svg> element.
                }
                CommandFailureReason.Unknown -> {
                    // A newer error; the raw value is in result.code.
                }
            }
        }
    },
)
```

```dart
// DART
JujubaSVGWidget(
  svgText: svgText,
  commander: commander,
  onElementClick: (nodeInfo) {},
  onCommandResult: (result) {
    if (result is CommandFailed) {
      // result.reason is nodeNotFound, svgNotFound or unknown.
    } else if (result is CommandSucceeded) {
      // The command was applied to result.id.
    }
  },
);
```

The failure reasons are `nodeNotFound` (there is no element with that id), `svgNotFound` (the document has no root `<svg>`) and `unknown` (a newer error code, still available verbatim in `code`).

!!! note "CustomCommand results are not reported"
    A `CustomCommand` runs verbatim, and its return value is not a jujubaSVG result, so `onCommandResult` does not report it. Every jujubaSVG result carries a `jujuba` discriminator (`{"jujuba":1,"ok":true,...}`), and a payload without it is ignored, so a custom value cannot be mistaken for a command result.

The root `<svg>` is resolved once when the document loads and reused by every command, so documents with nested `<svg>` elements keep working without a lookup per command.

## Custom command

If you need to specify a custom command that is not provided by jujubaSVG, you can use `CustomCommand`.

!!! warning "The code runs verbatim"
    `CustomCommand` sends `jsCode` to the WebView as-is: jujubaSVG does not escape, validate or wrap it. Every value interpolated into the string becomes part of the script, so a value that comes from an API, a CMS or user input can execute arbitrary JavaScript. Escape interpolated values as JavaScript string literals: `jsonEncode` in Dart, or `JsonPrimitive` in Kotlin after adding `org.jetbrains.kotlinx:kotlinx-serialization-json` (1.11.0+) to your own dependencies, because jujubaSVG bundles it internally and does not put it on your compile classpath. Alternatively, prefer one of the typed commands below.

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.CustomCommand(
        jsCode = "yourJSCode"
    )
)
```

```dart
// DART
commander.execute(
    CustomCommand(
        jsCode: 'yourJSCode'
    ),
);
```

## Update background color

Update the background color of a node. For example:

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.UpdateBackgroundColor(
        id = nodeInfo.id,
        color = getRainbowColor()
    )
)
```

```dart
// DART
commander.execute(
    UpdateBackgroundColor(
        id: nodeInfo.id, 
        colorHex: getRainbowColorInHex()
    ),
);
```

## Update stroke color

Update the stroke color of a node.

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.UpdateStrokeColor(
        id = nodeInfo.id,
        color = getRainbowColor()
    )
)
```

```dart
// DART
commander.execute(
    UpdateStrokeColor(
        id: nodeInfo.id, 
        colorHex: getRainbowColorInHex(),
    ),
);
```

## Update stroke width

Update the stroke width of a node.

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.UpdateStrokeWidth(
        id = nodeInfo.id,
        widthInPx = 20
    )
)
```

```dart
// DART
commander.execute(
    UpdateStrokeWidth(
        id: nodeInfo.id, 
        widthInPx: 20,
    ),
);
```

## Remove a node

Remove a node.

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.RemoveNode(
        id = nodeInfo.id
    )
)
```

```dart
// DART
commander.execute(
    RemoveNode(
        id: nodeInfo.id,
    )
);
```

## Update root background color

Update the root background color.

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.UpdateRootBackgroundColor(
        color = Color.White
    )
)
```

```dart
// DART
commander.execute(
    UpdateRootBackgroundColor(
        colorInHex: '#FFFFFF',
    ),
);
```

## Add Rounded Image

Add a rounded image into the same parent of the elementId.

```kotlin
// KOTLIN
jujubaCommander.execute(
    Command.AddRoundedImage(
        elementId = nodeInfo.id,
        imageId = "imageId",
        imageUrl = "https://i.imgur.com/LQIsf.jpeg",
        widthInPx = 56,
        heightInPx = 56,
        coordinate = NodeCoordinate(0f, 120f)
    )
)
```

```dart
// DART
commander.execute(
    AddRoundedImage(
        elementId: nodeInfo.id,
        imageId: 'imageId',
        imageUrl: 'https://i.imgur.com/LQIsf.jpeg',
        widthInPx: 56,
        heightInPx: 56,
        coordinate: NodeCoordinate(
            x: 0.0,
            y: 120.0,
        ),
    ),
);
```
