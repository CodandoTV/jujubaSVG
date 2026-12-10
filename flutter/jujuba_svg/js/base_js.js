// Every command returns a JSON string tagged with the `jujuba` discriminator,
// so the host can tell a result apart from an arbitrary value a custom command
// returns: `{"jujuba":1,"ok":true,"id":"<elementId>"}` on success, and
// `{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"<elementId>"}` (or
// `"SVG_NOT_FOUND"` when the document has no root <svg>) on failure. A missing
// node is a result, never an exception, so the WebView console stays clean and
// the app can react to it.

var _jujubaRootSvg = null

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

function addRoundedImage (elementId, imageId, url, width, height, x, y) {
  const baseJujubaSVG = _getJujubaRootSvg()
  if (baseJujubaSVG === null) return _jujubaFailure('SVG_NOT_FOUND')

  const targetElement = _getJujubaNodeById(elementId)
  if (targetElement === null) return _jujubaFailure('NODE_NOT_FOUND', elementId)

  if (document.getElementById('roundedShape')) {
    console.log('shape already created')
  } else {
    const circle = document.createElementNS('http://www.w3.org/2000/svg', 'circle')
    circle.setAttributeNS('http://www.w3.org/2000/svg', 'cx', '.5')
    circle.setAttributeNS('http://www.w3.org/2000/svg', 'cy', '.5')
    circle.setAttributeNS('http://www.w3.org/2000/svg', 'r', '.5')

    const clipPath = document.createElementNS('http://www.w3.org/2000/svg', 'clipPath')
    clipPath.setAttributeNS('http://www.w3.org/2000/svg', 'id', 'roundedShape')
    clipPath.setAttributeNS('http://www.w3.org/2000/svg', 'clipPathUnits', 'objectBoundingBox')
    clipPath.appendChild(circle)

    const defs = document.createElementNS('http://www.w3.org/2000/svg', 'defs')
    defs.appendChild(clipPath)

    baseJujubaSVG.appendChild(defs)
  };

  const svgimg = document.createElementNS('http://www.w3.org/2000/svg', 'image')
  if (targetElement.tagName === 'circle') {
    svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'cx', x)
    svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'cy', y)
  } else {
    svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'x', x)
    svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'y', y)
  }
  svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'width', width)
  svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'height', height)
  svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'clip-path', 'url(#roundedShape)')
  svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'href', url)
  svgimg.setAttributeNS('http://www.w3.org/2000/svg', 'id', imageId)

  const parentNode = targetElement.parentNode
  parentNode.appendChild(svgimg)

  baseJujubaSVG.innerHTML = baseJujubaSVG.innerHTML
  return _jujubaSuccess(elementId)
}
