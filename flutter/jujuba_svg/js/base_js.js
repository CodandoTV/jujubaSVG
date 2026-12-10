// Every command returns a JSON string tagged with the `jujuba` discriminator,
// so the host can tell a result apart from an arbitrary value a custom command
// returns: `{"jujuba":1,"ok":true,"id":"<elementId>"}` on success, and
// `{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"<elementId>"}` (or
// `"SVG_NOT_FOUND"` when the document has no root <svg>) on failure. A missing
// node is a result, never an exception, so the WebView console stays clean and
// the app can react to it.

var _jujubaRootSvg = null

var _JUJUBA_SVG_NAMESPACE = 'http://www.w3.org/2000/svg'
var _JUJUBA_ROUNDED_CLIP_ID = '__jujuba_rounded_clip'

function _getJujubaRootSvg () {
  if (_jujubaRootSvg === null) {
    _jujubaRootSvg = document.getElementsByTagName('svg')[0] || null
  }
  return _jujubaRootSvg
}

// The script is inlined in the document head, before the SVG markup is parsed.
// Capture the root reference once the document is ready, instead of looking it
// up again on every command. A command that arrives earlier resolves it lazily.
document.addEventListener('DOMContentLoaded', function () {
  _getJujubaRootSvg()
})

function _getJujubaNodeById (elementId) {
  const rootSvg = _getJujubaRootSvg()
  if (rootSvg === null) return null
  return rootSvg.getElementById(elementId)
}

function _jujubaSuccess (elementId) {
  if (elementId === undefined) return JSON.stringify({ jujuba: 1, ok: true })
  return JSON.stringify({ jujuba: 1, ok: true, id: elementId })
}

function _jujubaFailure (error, elementId) {
  if (elementId === undefined) return JSON.stringify({ jujuba: 1, ok: false, error: error })
  return JSON.stringify({ jujuba: 1, ok: false, error: error, id: elementId })
}

function updateBackgroundColor (elementId, color) {
  if (_getJujubaRootSvg() === null) return _jujubaFailure('SVG_NOT_FOUND')

  const node = _getJujubaNodeById(elementId)
  if (node === null) return _jujubaFailure('NODE_NOT_FOUND', elementId)

  node.style.fill = color
  return _jujubaSuccess(elementId)
}

function updateStrokeColor (elementId, color) {
  if (_getJujubaRootSvg() === null) return _jujubaFailure('SVG_NOT_FOUND')

  const node = _getJujubaNodeById(elementId)
  if (node === null) return _jujubaFailure('NODE_NOT_FOUND', elementId)

  node.style.stroke = color
  return _jujubaSuccess(elementId)
}

function updateStrokeWidth (elementId, widthInPx) {
  if (_getJujubaRootSvg() === null) return _jujubaFailure('SVG_NOT_FOUND')

  const node = _getJujubaNodeById(elementId)
  if (node === null) return _jujubaFailure('NODE_NOT_FOUND', elementId)

  node.style.strokeWidth = widthInPx
  return _jujubaSuccess(elementId)
}

function removeNode (elementId) {
  if (_getJujubaRootSvg() === null) return _jujubaFailure('SVG_NOT_FOUND')

  const node = _getJujubaNodeById(elementId)
  if (node === null) return _jujubaFailure('NODE_NOT_FOUND', elementId)

  node.remove()
  return _jujubaSuccess(elementId)
}

function updateRootBackgroundColor (color) {
  document.body.style.backgroundColor = color
  return _jujubaSuccess()
}

// A clipPath in objectBoundingBox units is relative to each image's own box,
// so one definition rounds every image the library adds. The id is reserved so
// it cannot collide with an id from the user's SVG.
function _ensureRoundedClipPath (rootSvg) {
  if (document.getElementById(_JUJUBA_ROUNDED_CLIP_ID) !== null) return

  const circle = document.createElementNS(_JUJUBA_SVG_NAMESPACE, 'circle')
  circle.setAttribute('cx', '.5')
  circle.setAttribute('cy', '.5')
  circle.setAttribute('r', '.5')

  const clipPath = document.createElementNS(_JUJUBA_SVG_NAMESPACE, 'clipPath')
  clipPath.setAttribute('id', _JUJUBA_ROUNDED_CLIP_ID)
  clipPath.setAttribute('clipPathUnits', 'objectBoundingBox')
  clipPath.appendChild(circle)

  const defs = document.createElementNS(_JUJUBA_SVG_NAMESPACE, 'defs')
  defs.appendChild(clipPath)

  rootSvg.appendChild(defs)
}

function addRoundedImage (elementId, imageId, url, width, height, x, y) {
  const baseJujubaSVG = _getJujubaRootSvg()
  if (baseJujubaSVG === null) return _jujubaFailure('SVG_NOT_FOUND')

  const targetElement = _getJujubaNodeById(elementId)
  if (targetElement === null) return _jujubaFailure('NODE_NOT_FOUND', elementId)

  _ensureRoundedClipPath(baseJujubaSVG)

  // An <image> only has x/y geometry, whether the target is a <circle> or not,
  // and ordinary SVG attributes live in no namespace: setAttribute is what the
  // browser's SVG properties and layout read. No reparse is needed.
  const svgimg = document.createElementNS(_JUJUBA_SVG_NAMESPACE, 'image')
  svgimg.setAttribute('x', x)
  svgimg.setAttribute('y', y)
  svgimg.setAttribute('width', width)
  svgimg.setAttribute('height', height)
  svgimg.setAttribute('clip-path', 'url(#' + _JUJUBA_ROUNDED_CLIP_ID + ')')
  svgimg.setAttribute('href', url)
  svgimg.setAttribute('id', imageId)

  targetElement.parentNode.appendChild(svgimg)

  return _jujubaSuccess(elementId)
}
