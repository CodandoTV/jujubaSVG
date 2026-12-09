package com.github.codandotv.jujubasvg.core

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import co.touchlab.kermit.Logger
import com.github.codandotv.jujubasvg.core.bridge.OnClickedJSMessageHandler
import com.github.codandotv.jujubasvg.core.commander.Command
import com.github.codandotv.jujubasvg.core.commander.CommandResult
import com.github.codandotv.jujubasvg.core.commander.JujubaCommander
import com.github.codandotv.jujubasvg.core.ext.fileTextContent
import com.github.codandotv.jujubasvg.core.ext.fileTextLines
import com.github.codandotv.jujubasvg.model.NodeInfo
import com.github.codandotv.jujubasvg.resources.Res
import com.multiplatform.webview.jsbridge.WebViewJsBridge
import com.multiplatform.webview.web.WebView
import com.multiplatform.webview.web.rememberWebViewStateWithHTMLData
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Suppress("LongMethod", "LongParameterList")
@Composable
fun JujubaSVG(
    svgText: String,
    commander: JujubaCommander,
    onElementClick: (NodeInfo) -> Unit,
    modifier: Modifier = Modifier,
    backgroundColor: Color = Color.White,
    onCommandResult: ((CommandResult) -> Unit)? = null
) {
    var htmlCode by remember {
        mutableStateOf<String?>(null)
    }

    // Whether the WebView is still part of the composition. A JavaScript result
    // may arrive after the composable is disposed, and the callback must not
    // run then.
    var isActive by remember { mutableStateOf(true) }

    // The handler is remembered once, so it must read the lambda through a
    // state that every recomposition updates; otherwise a callback capturing
    // state would keep reporting the values from the first composition.
    val currentOnElementClick = rememberUpdatedState(onElementClick)

    // Same for the command result callback: it is remembered once by the
    // WebView callback, so it reads the latest lambda from a state.
    val currentOnCommandResult = rememberUpdatedState(onCommandResult)

    val jsMessageHandler = remember {
        OnClickedJSMessageHandler(
            onElementClick = currentOnElementClick
        )
    }

    // The template and the bridge script do not depend on the SVG: read them
    // once per widget lifetime, so switching the SVG only rebuilds the
    // document from them.
    var templateLines by remember { mutableStateOf<List<String>?>(null) }
    var jsCode by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        withContext(Dispatchers.Default) {
            templateLines = Res.readBytes("files/jujuba.html").fileTextLines()
            jsCode = Res.readBytes("files/base_js.js").fileTextContent()
        }
    }

    // Keyed on svgText: a new SVG rebuilds the document. The reload is not done
    // here: it relies on rememberWebViewStateWithHTMLData reassigning
    // state.content, which compose-webview-multiplatform reloads inside WebView
    // through `snapshotFlow { state.content }`, and on the library re-injecting
    // the JS bridge once the loading state is Finished. A dependency bump that
    // drops either step would silently stop the reload: commonTest has no
    // Compose UI harness to exercise these effect keys.
    LaunchedEffect(svgText, templateLines, jsCode) {
        val lines = templateLines ?: return@LaunchedEffect
        val script = jsCode ?: return@LaunchedEffect

        htmlCode = withContext(Dispatchers.Default) {
            JujubaHtml.build(
                svgText = svgText,
                templateLines = lines,
                jsCode = script,
            )
        }
    }

    if (htmlCode != null) {
        val webViewState = rememberWebViewStateWithHTMLData(
            data = htmlCode!!
        )

        val jsBridge = remember {
            WebViewJsBridge()
                .apply {
                    register(jsMessageHandler)
                }
        }

        WebView(
            state = webViewState,
            modifier = modifier,
            webViewJsBridge = jsBridge,
        )


        // Keyed on the commander and the background color: a caller that hands
        // over a different commander must move the subscription instead of
        // keeping the previous one, and a new background color must be applied
        // to the root again.
        LaunchedEffect(webViewState.isLoading, commander, backgroundColor) {
            if(webViewState.isLoading.not()) {
                commander.execute(
                    Command.UpdateRootBackgroundColor(color = backgroundColor)
                )
                commander.command.collect {jsCommand ->
                    jsBridge.webView?.evaluateJavaScript(jsCommand) { rawResult ->
                        val commandResult = CommandResult.parse(rawResult)

                        when (commandResult) {
                            is CommandResult.Failure -> Logger.e {
                                "JujubaSVG: $jsCommand failed: " +
                                    "${commandResult.code} ${commandResult.id}"
                            }

                            is CommandResult.Success -> Logger.d {
                                "JujubaSVG: $jsCommand -> ${commandResult.id}"
                            }

                            null -> Logger.d {
                                "JujubaSVG: $jsCommand -> result: $rawResult"
                            }
                        }

                        if (commandResult != null && isActive) {
                            currentOnCommandResult.value?.invoke(commandResult)
                        }
                    }
                }
            }
        }

        DisposableEffect(Unit) {
            onDispose {
                isActive = false
                jsBridge.unregister(jsMessageHandler)
            }
        }
    }
}
