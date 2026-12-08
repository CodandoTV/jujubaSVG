package com.github.codandotv.jujubasvg.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

class JujubaHtmlTest {

    private val templateLines = listOf(
        "<html>",
        "    <script>",
        Const.JS_CODE_SIGN,
        "    </script>",
        "    <body>",
        Const.SVG_CODE_SIGN,
        "    </body>",
        "</html>",
    )

    @Test
    fun build_replacesTheSvgMarkerWithTheProvidedSvg() {
        val html = build(svgText = "<svg id=\"root\"><circle id=\"c1\" /></svg>")

        assertTrue(html.contains("<svg id=\"root\"><circle id=\"c1\" /></svg>"))
        assertFalse(html.contains(Const.SVG_CODE_SIGN))
        assertTrue(html.contains("<html>"), "the template body must be kept")
        assertTrue(html.contains("    </body>"), "the template body must be kept")
    }

    @Test
    fun build_appendsTheBridgeScriptAndTheClickHandlerAtTheJsMarker() {
        val jsCode = "function bridge() { return true; }"

        val html = build(jsCode = jsCode)

        assertTrue(html.contains(jsCode))
        assertTrue(html.contains("function onClickEvent"), "the click handler must be included")
        assertFalse(html.contains(Const.JS_CODE_SIGN))
        assertTrue(
            html.indexOf(jsCode) < html.indexOf("function onClickEvent"),
            "the bridge script must come before the click handler",
        )
    }

    @Test
    fun build_producesADifferentDocumentForADifferentSvg() {
        val first = build(svgText = "<svg id=\"root\"><circle id=\"c1\" /></svg>")
        val second = build(svgText = "<svg id=\"root\"><rect id=\"r1\" /></svg>")

        assertNotEquals(first, second)
        assertTrue(second.contains("<rect id=\"r1\" />"))
        assertFalse(second.contains("<circle id=\"c1\" />"))
    }

    @Test
    fun build_keepsMarkerLikeTextInsideTheSvgAsContent() {
        val svgText = "<svg>\n${Const.SVG_CODE_SIGN}\n<circle id=\"c1\" />\n</svg>"

        val html = build(svgText = svgText)

        assertTrue(html.contains(svgText), "the SVG must be inserted verbatim")
        assertEquals(
            1,
            html.split("<circle id=\"c1\" />").size - 1,
            "marker-like text inside the SVG must not be substituted again",
        )
    }

    private fun build(
        svgText: String = "<svg id=\"root\" />",
        jsCode: String = "function bridge() {}",
    ): String = JujubaHtml.build(
        svgText = svgText,
        templateLines = templateLines,
        jsCode = jsCode,
    )
}
