const htmlSVGMarker = '        <!-- svg here -->';
const htmlBaseJSMarker = '      //base_js_here';

const String baseHtml = '''
<!DOCTYPE html>
<html lang="en">
    <script>
      $htmlBaseJSMarker
      
      $onClickEventJS
    </script>
    <head>
        <meta name="viewport"  content="width=device-width, initial-scale=1, maximum-scale=1"/>
        <title>Panda</title>
    </head>
    <body onclick="onClickEvent(event)">
      $htmlSVGMarker
      <script>
        $jujubaReadyJS
      </script>
    </body>
</html>
''';

const onClickEventJS = '''
function onClickEvent (event) {
  const id = event.target.id

  const boundingClientRect = event.target.getBoundingClientRect()

  $jujubaFlutterChannelName.postMessage(JSON.stringify({
    id: id,
    elementX: boundingClientRect.x,
    elementY: boundingClientRect.y,
    cursorX: event.x,
    cursorY: event.y
  }));
  console.log(event.target.id)
}
''';

const jujubaFlutterChannelName = 'JujubaSVGChannel';

/// Message posted by the page through [jujubaFlutterChannelName] once
/// `base_js.js` has been evaluated and the page is ready to receive commands.
///
/// It is a bare token instead of a JSON payload so it can never be confused
/// with an element click reported from the page.
const jujubaReadyMessage = '__jujuba_ready__';

/// JavaScript snippet appended to the end of the page body to announce that
/// the page is ready to receive commands.
///
/// It runs after `base_js.js` (inlined in the document head) and after the SVG
/// markup, so both the JavaScript API and the SVG nodes are available when the
/// widget starts flushing commands.
const jujubaReadyJS = '''
$jujubaFlutterChannelName.postMessage('$jujubaReadyMessage');
''';
