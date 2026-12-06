package com.github.codandotv.jujubasvg.core.bridge

import androidx.compose.runtime.mutableStateOf
import com.github.codandotv.jujubasvg.model.NodeInfo
import com.multiplatform.webview.jsbridge.JsMessage
import kotlin.test.Test
import kotlin.test.assertEquals

class OnClickedJSMessageHandlerTest {

    @Test
    fun methodName_returnsTheClickEventName() {
        assertEquals(METHOD_NAME, handler().methodName())
    }

    @Test
    fun handle_forwardsTheClickedNodeToTheCallback() {
        val received = mutableListOf<NodeInfo>()
        val callback: (NodeInfo) -> Unit = { received.add(it) }
        val handler = OnClickedJSMessageHandler(onElementClick = mutableStateOf(callback))

        handler.handle(clickMessage(id = "circle_1"), navigator = null) {}

        assertEquals(1, received.size)
        assertEquals("circle_1", received.single().id)
        assertEquals(1f, received.single().elementPosition.x)
        assertEquals(4f, received.single().cursorPosition.y)
    }

    @Test
    fun handle_invokesTheLatestCallbackAfterTheStateChanges() {
        val received = mutableListOf<String>()
        val currentOnElementClick = mutableStateOf<(NodeInfo) -> Unit>(
            { received.add("first:${it.id}") }
        )
        val handler = OnClickedJSMessageHandler(onElementClick = currentOnElementClick)

        handler.handle(clickMessage(id = "before"), navigator = null) {}

        // What rememberUpdatedState does on the next recomposition.
        currentOnElementClick.value = { received.add("second:${it.id}") }

        handler.handle(clickMessage(id = "after"), navigator = null) {}

        assertEquals(
            listOf("first:before", "second:after"),
            received,
            "the handler must not keep the callback from the first composition",
        )
    }

    @Test
    fun handle_ignoresAMalformedMessageWithoutThrowing() {
        var calls = 0
        val callback: (NodeInfo) -> Unit = { calls++ }
        val handler = OnClickedJSMessageHandler(onElementClick = mutableStateOf(callback))

        handler.handle(
            JsMessage(callbackId = 1, methodName = METHOD_NAME, params = "{"),
            navigator = null,
        ) {}

        assertEquals(0, calls)
    }

    private fun handler(): OnClickedJSMessageHandler {
        val callback: (NodeInfo) -> Unit = {}
        return OnClickedJSMessageHandler(onElementClick = mutableStateOf(callback))
    }

    private fun clickMessage(id: String): JsMessage = JsMessage(
        callbackId = 1,
        methodName = METHOD_NAME,
        params = """{"id":"$id","elementX":1.0,"elementY":2.0,"cursorX":3.0,"cursorY":4.0}""",
    )

    private companion object {
        const val METHOD_NAME = "onElementClicked"
    }
}
