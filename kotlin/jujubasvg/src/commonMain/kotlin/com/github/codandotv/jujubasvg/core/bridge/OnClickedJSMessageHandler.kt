package com.github.codandotv.jujubasvg.core.bridge

import androidx.compose.runtime.State
import com.github.codandotv.jujubasvg.model.NodeCoordinate
import com.github.codandotv.jujubasvg.model.NodeInfo
import com.multiplatform.webview.jsbridge.IJsMessageHandler
import com.multiplatform.webview.jsbridge.JsMessage
import com.multiplatform.webview.web.WebViewNavigator
import kotlinx.serialization.json.Json

/**
 * Forwards a clicked node to [onElementClick].
 *
 * The callback is read from a [State] rather than captured once, so the handler
 * can stay registered for the lifetime of the WebView while the composable
 * swaps the lambda on every recomposition: a callback that captures state
 * always sees the latest values.
 */
internal class OnClickedJSMessageHandler(
    private val onElementClick: State<(NodeInfo) -> Unit>
) : IJsMessageHandler {
    override fun methodName(): String {
        return METHOD_NAME
    }

    override fun handle(
        message: JsMessage,
        navigator: WebViewNavigator?,
        callback: (String) -> Unit
    ) {
        runCatching {
            val nodeClicked = Json.decodeFromString<NodeClicked>(
                message.params
            )
            onElementClick.value(
                NodeInfo(
                    id = nodeClicked.id,
                    elementPosition = NodeCoordinate(
                        x = nodeClicked.elementX,
                        y = nodeClicked.elementY
                    ),
                    cursorPosition = NodeCoordinate(
                        x = nodeClicked.cursorX,
                        y = nodeClicked.cursorY,
                    )
                )
            )
        }
    }

    internal companion object {
        const val METHOD_NAME = "onElementClicked"
    }
}
