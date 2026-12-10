const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const test = require('node:test')
const vm = require('node:vm')

const scriptPath = path.join(__dirname, '..', '..', 'js', 'base_js.js')
const source = fs.readFileSync(scriptPath, 'utf8')

function createElement (tagName) {
  const element = {
    tagName,
    style: {},
    attributes: {},
    namespacedAttributes: [],
    children: [],
    parentNode: null,
    removed: false,
    innerHTMLWrites: 0,
    setAttribute (name, value) {
      this.attributes[name] = String(value)
    },
    setAttributeNS (namespace, name, value) {
      this.attributes[name] = String(value)
      this.namespacedAttributes.push({ namespace, name, value: String(value) })
    },
    appendChild (child) {
      child.parentNode = this
      this.children.push(child)
    },
    remove () {
      this.removed = true
    }
  }

  // A real innerHTML reassignment rebuilds every child, so let tests detect it
  // instead of silently succeeding like a plain property would.
  Object.defineProperty(element, 'innerHTML', {
    get () {
      return ''
    },
    set () {
      this.innerHTMLWrites += 1
    }
  })

  return element
}

// Builds the smallest document base_js.js needs: a body, an optional root <svg>
// that owns the `nodes` map, and the DOMContentLoaded listener registry.
function createPage ({ rootSvg = true, nodes = {} } = {}) {
  const body = createElement('body')
  const root = createElement('svg')
  // Mirror SVGSVGElement.getElementById: only descendants of the root <svg>
  // resolve, so a same-id element elsewhere in the document cannot be found.
  root.getElementById = (elementId) => {
    if (nodes[elementId]) return nodes[elementId]

    const stack = [...root.children]
    while (stack.length > 0) {
      const element = stack.pop()
      if (element.attributes.id === elementId) return element
      stack.push(...element.children)
    }
    return null
  }

  const created = []
  const listeners = {}
  const document = {
    svgLookups: 0,
    body,
    getElementsByTagName (tagName) {
      document.svgLookups += 1
      return tagName === 'svg' && rootSvg ? [root] : []
    },
    getElementById (elementId) {
      if (nodes[elementId]) return nodes[elementId]
      return created.find((element) => element.attributes.id === elementId) || null
    },
    createElementNS (namespace, tagName) {
      const element = createElement(tagName)
      created.push(element)
      return element
    },
    addEventListener (event, listener) {
      listeners[event] = listener
    }
  }

  return { document, root, body, nodes, listeners, created }
}

function loadBaseJS (page) {
  const context = {
    console: { log () {} },
    document: page.document
  }
  vm.createContext(context)
  vm.runInContext(source, context)
  return context
}

function decode (result) {
  assert.equal(typeof result, 'string', 'commands must return a JSON string')
  const payload = JSON.parse(result)
  assert.equal(payload.jujuba, 1, 'a result must carry the jujuba discriminator')
  delete payload.jujuba
  return payload
}

function circlePage () {
  const circle = createElement('circle')
  return { circle, page: createPage({ nodes: { circle_1: circle } }) }
}

function imageFrom (parent) {
  return parent.children.find((child) => child.tagName === 'image')
}

test('updateBackgroundColor applies the color and reports success', () => {
  const { circle, page } = circlePage()
  const js = loadBaseJS(page)

  assert.deepEqual(
    decode(js.updateBackgroundColor('circle_1', '#00ff00')),
    { ok: true, id: 'circle_1' }
  )
  assert.equal(circle.style.fill, '#00ff00')
})

test('updateStrokeColor and updateStrokeWidth apply the values', () => {
  const { circle, page } = circlePage()
  const js = loadBaseJS(page)

  assert.deepEqual(
    decode(js.updateStrokeColor('circle_1', '#123456')),
    { ok: true, id: 'circle_1' }
  )
  assert.deepEqual(
    decode(js.updateStrokeWidth('circle_1', 4)),
    { ok: true, id: 'circle_1' }
  )
  assert.equal(circle.style.stroke, '#123456')
  assert.equal(circle.style.strokeWidth, 4)
})

test('removeNode removes the node and reports success', () => {
  const { circle, page } = circlePage()
  const js = loadBaseJS(page)

  assert.deepEqual(decode(js.removeNode('circle_1')), { ok: true, id: 'circle_1' })
  assert.equal(circle.removed, true)
})

test('updateRootBackgroundColor reports success without an id', () => {
  const page = createPage()
  const js = loadBaseJS(page)

  assert.deepEqual(decode(js.updateRootBackgroundColor('#abcdef')), { ok: true })
  assert.equal(page.body.style.backgroundColor, '#abcdef')
})

test('every result carries the jujuba discriminator', () => {
  const { page } = circlePage()
  const js = loadBaseJS(page)

  const succeeded = JSON.parse(js.updateBackgroundColor('circle_1', '#00ff00'))
  const failed = JSON.parse(js.updateBackgroundColor('missing', '#00ff00'))

  assert.equal(succeeded.jujuba, 1)
  assert.equal(failed.jujuba, 1)
  assert.equal(failed.error, 'NODE_NOT_FOUND')
})

test('a missing id returns a structured failure instead of throwing', () => {
  const page = createPage()
  const js = loadBaseJS(page)

  let result
  assert.doesNotThrow(() => {
    result = js.updateBackgroundColor('missing', '#ffffff')
  })
  assert.deepEqual(decode(result), {
    ok: false,
    error: 'NODE_NOT_FOUND',
    id: 'missing'
  })
})

const missingIdCommands = [
  ['updateStrokeColor', ['missing', '#ffffff']],
  ['updateStrokeWidth', ['missing', 2]],
  ['removeNode', ['missing']],
  ['addRoundedImage', ['missing', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2]]
]

for (const [command, args] of missingIdCommands) {
  test(`${command} reports NODE_NOT_FOUND for a missing id`, () => {
    const page = createPage()
    const js = loadBaseJS(page)

    let result
    assert.doesNotThrow(() => {
      result = js[command](...args)
    })
    assert.deepEqual(decode(result), {
      ok: false,
      error: 'NODE_NOT_FOUND',
      id: 'missing'
    })
  })
}

const rootMissingCommands = [
  ['updateBackgroundColor', ['circle_1', '#ffffff']],
  ['updateStrokeColor', ['circle_1', '#ffffff']],
  ['updateStrokeWidth', ['circle_1', 2]],
  ['removeNode', ['circle_1']],
  ['addRoundedImage', ['container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2]]
]

for (const [command, args] of rootMissingCommands) {
  test(`${command} reports SVG_NOT_FOUND when the document has no root svg`, () => {
    const page = createPage({ rootSvg: false })
    const js = loadBaseJS(page)

    let result
    assert.doesNotThrow(() => {
      result = js[command](...args)
    })
    assert.deepEqual(decode(result), {
      ok: false,
      error: 'SVG_NOT_FOUND'
    })
  })
}

test('addRoundedImage appends the image next to the target element', () => {
  const parent = createElement('g')
  const target = createElement('circle')
  parent.appendChild(target)

  const page = createPage({ nodes: { container: target } })
  const js = loadBaseJS(page)

  assert.deepEqual(
    decode(js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)),
    { ok: true, id: 'container' }
  )
  assert.equal(parent.children.length, 2)
  assert.equal(parent.children[1].tagName, 'image')
  assert.equal(parent.children[1].attributes.id, 'image_1')
})

test('addRoundedImage does not touch the root when the target is missing', () => {
  const page = createPage()
  const js = loadBaseJS(page)

  assert.deepEqual(
    decode(js.addRoundedImage('missing', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)),
    { ok: false, error: 'NODE_NOT_FOUND', id: 'missing' }
  )
  assert.equal(page.root.children.length, 0)
})

test('addRoundedImage writes geometry, href and clip-path as plain attributes', () => {
  const parent = createElement('g')
  parent.appendChild(createElement('rect'))
  const page = createPage({ nodes: { container: parent.children[0] } })
  const js = loadBaseJS(page)

  decode(js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2))

  const image = imageFrom(parent)
  assert.ok(image, 'the image must be appended next to the target')
  assert.deepEqual(image.attributes, {
    x: '1',
    y: '2',
    width: '10',
    height: '20',
    'clip-path': 'url(#__jujuba_rounded_clip)',
    href: 'https://example.com/i.png',
    id: 'image_1'
  })
  assert.deepEqual(image.namespacedAttributes, [])
})

test('addRoundedImage never sets an attribute in a namespace', () => {
  const parent = createElement('g')
  parent.appendChild(createElement('circle'))
  const page = createPage({ nodes: { container: parent.children[0] } })
  const js = loadBaseJS(page)

  js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)

  for (const element of page.created) {
    assert.deepEqual(element.namespacedAttributes, [], `${element.tagName} must not use setAttributeNS`)
  }
})

test('addRoundedImage places a circle target with x/y instead of cx/cy', () => {
  const parent = createElement('g')
  parent.appendChild(createElement('circle'))
  const page = createPage({ nodes: { container: parent.children[0] } })
  const js = loadBaseJS(page)

  js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)

  const image = imageFrom(parent)
  assert.equal(image.attributes.x, '1')
  assert.equal(image.attributes.y, '2')
  assert.equal(image.attributes.cx, undefined)
  assert.equal(image.attributes.cy, undefined)
})

test('addRoundedImage keeps existing nodes and their listeners intact', () => {
  const parent = createElement('g')
  const target = createElement('circle')
  const existing = createElement('path')
  parent.appendChild(target)
  parent.appendChild(existing)

  const page = createPage({ nodes: { container: target } })
  const js = loadBaseJS(page)

  js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)

  assert.equal(page.root.innerHTMLWrites, 0, 'the root must not be re-serialized')
  assert.equal(parent.children[1], existing, 'a node added by a custom command must keep its identity')
  assert.equal(parent.children.length, 3)
})

test('addRoundedImage creates one prefixed clip path and reuses it', () => {
  const parent = createElement('g')
  parent.appendChild(createElement('rect'))
  const page = createPage({ nodes: { container: parent.children[0] } })
  const js = loadBaseJS(page)

  js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)
  js.addRoundedImage('container', 'image_2', 'https://example.com/j.png', 10, 20, 3, 4)

  const defs = page.root.children.filter((child) => child.tagName === 'defs')
  assert.equal(defs.length, 1, 'the clip path must be created once')

  const clipPath = defs[0].children[0]
  assert.equal(clipPath.tagName, 'clipPath')
  assert.equal(clipPath.attributes.id, '__jujuba_rounded_clip')
  assert.equal(clipPath.attributes.clipPathUnits, 'objectBoundingBox')

  const circle = clipPath.children[0]
  assert.equal(circle.tagName, 'circle')
  assert.deepEqual(circle.attributes, { cx: '.5', cy: '.5', r: '.5' })

  const images = parent.children.filter((child) => child.tagName === 'image')
  assert.equal(images.length, 2)
  for (const image of images) {
    assert.equal(image.attributes['clip-path'], 'url(#__jujuba_rounded_clip)')
  }
})

test('addRoundedImage does not reuse a user element id', () => {
  const parent = createElement('g')
  const target = createElement('rect')
  parent.appendChild(target)

  const userShape = createElement('clipPath')
  userShape.attributes.id = 'roundedShape'

  const page = createPage({ nodes: { container: target, roundedShape: userShape } })
  page.root.appendChild(userShape)

  const js = loadBaseJS(page)
  js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)

  assert.equal(userShape.parentNode, page.root)
  assert.equal(userShape.attributes.id, 'roundedShape')
  assert.equal(imageFrom(parent).attributes['clip-path'], 'url(#__jujuba_rounded_clip)')

  const clipIds = page.created
    .filter((element) => element.tagName === 'clipPath')
    .map((element) => element.attributes.id)
  assert.deepEqual(clipIds, ['__jujuba_rounded_clip'])
})

test('addRoundedImage ignores a reserved id outside the root svg', () => {
  const parent = createElement('g')
  const target = createElement('rect')
  parent.appendChild(target)

  const page = createPage({ nodes: { container: target } })
  // A same-id element that lives in the document but outside the root <svg>.
  const foreignShape = page.document.createElementNS(
    'http://www.w3.org/2000/svg',
    'clipPath'
  )
  foreignShape.attributes.id = '__jujuba_rounded_clip'
  page.body.appendChild(foreignShape)

  const js = loadBaseJS(page)
  js.addRoundedImage('container', 'image_1', 'https://example.com/i.png', 10, 20, 1, 2)

  const defs = page.root.children.filter((child) => child.tagName === 'defs')
  assert.equal(defs.length, 1, 'the clip path must be created inside the root svg')
  assert.equal(defs[0].children[0].attributes.id, '__jujuba_rounded_clip')
  assert.equal(foreignShape.parentNode, page.body)
})

test('the root svg is captured once at load, not looked up per command', () => {
  const { page } = circlePage()
  const js = loadBaseJS(page)

  assert.equal(page.document.svgLookups, 0, 'the script runs before the document is ready')

  page.listeners.DOMContentLoaded()
  assert.equal(page.document.svgLookups, 1)

  js.updateBackgroundColor('circle_1', '#00ff00')
  js.updateStrokeWidth('circle_1', 3)
  js.removeNode('circle_1')

  assert.equal(page.document.svgLookups, 1, 'commands must reuse the cached root')
})

test('a command that arrives before DOMContentLoaded resolves the root lazily', () => {
  const { page } = circlePage()
  const js = loadBaseJS(page)

  js.updateBackgroundColor('circle_1', '#00ff00')
  assert.equal(page.document.svgLookups, 1)

  page.listeners.DOMContentLoaded()
  assert.equal(page.document.svgLookups, 1, 'the captured root must not be looked up again')
})

test('the cached root finds nodes inside nested svg elements', () => {
  const nestedRect = createElement('rect')
  const page = createPage({ nodes: { nested_rect: nestedRect } })
  const js = loadBaseJS(page)
  page.listeners.DOMContentLoaded()

  assert.equal(js._getJujubaRootSvg(), page.root)
  assert.deepEqual(
    decode(js.updateBackgroundColor('nested_rect', '#000000')),
    { ok: true, id: 'nested_rect' }
  )
  assert.equal(nestedRect.style.fill, '#000000')
})
