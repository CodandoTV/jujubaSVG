package com.github.codandotv.jujubasvg.core

/**
 * Assembles the HTML document the WebView renders.
 *
 * It lives outside the composable so the substitution can be tested without a
 * WebView: the document is a pure function of the SVG markup and the bridge
 * script.
 */
internal object JujubaHtml {

    /**
     * Builds the document from the packaged [templateLines]:
     * the SVG marker is replaced by [svgText] and the JS marker by [jsCode],
     * followed by the click handler the page needs to report a clicked node.
     *
     * Lines are concatenated without separators, matching the template layout
     * where every marker sits on its own line.
     */
    fun build(
        svgText: String,
        templateLines: List<String>,
        jsCode: String,
    ): String {
        val html = StringBuilder()

        templateLines.forEach { line ->
            when (line) {
                Const.SVG_CODE_SIGN -> html.append(svgText)

                Const.JS_CODE_SIGN -> html.append(jsCode).append(Const.JS_CLICK_EVENT)

                else -> html.append(line)
            }
        }

        return html.toString()
    }
}
