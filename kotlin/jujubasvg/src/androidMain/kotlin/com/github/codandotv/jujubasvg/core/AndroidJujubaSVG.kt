package com.github.codandotv.jujubasvg.core

import androidx.annotation.RawRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalResources
import com.github.codandotv.jujubasvg.core.commander.CommandResult
import com.github.codandotv.jujubasvg.core.commander.JujubaCommander
import com.github.codandotv.jujubasvg.model.NodeInfo
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.io.InputStream

internal fun InputStream.fileTextContent(): String {
    val content = StringBuilder()

    use { inputStream ->
        inputStream.bufferedReader().use { bufferReader ->
            bufferReader.readLines().forEach { line ->
                content.append(line.plus("\n"))
            }
        }
    }

    return content.toString()
}

/**
 * Android overload of [JujubaSVG] that reads the SVG markup from [svgRawRes].
 *
 * @param svgRawRes Raw resource containing the SVG markup.
 * @param commander The command dispatcher the composable listens to.
 * @param onElementClick Invoked when an SVG element is clicked. The latest
 * lambda is always the one invoked.
 * @param modifier Modifier applied to the WebView.
 * @param backgroundColor The background color applied to the document root.
 * @param onCommandResult Invoked with the outcome of every command, with the
 * same contract as the `svgText` overload.
 */
@Suppress("LongParameterList")
@Composable
fun JujubaSVG(
    @RawRes svgRawRes: Int,
    commander: JujubaCommander,
    onElementClick: (NodeInfo) -> Unit,
    modifier: Modifier = Modifier,
    backgroundColor: Color = Color.White,
    onCommandResult: ((CommandResult) -> Unit)? = null
) {
    var svgText: String? by remember {
        mutableStateOf(null)
    }
    val resources = LocalResources.current

    if (svgText != null) {
        JujubaSVG(
            svgText = svgText!!,
            commander = commander,
            onElementClick = onElementClick,
            modifier = modifier,
            backgroundColor = backgroundColor,
            onCommandResult = onCommandResult,
        )
    }

    // Keyed on the raw resource: switching to a different SVG must read the new
    // resource and hand the new text to the composable. The previous SVG stays
    // on screen until the new one is read, so the WebView does not flash blank.
    LaunchedEffect(key1 = svgRawRes) {
        launch(Dispatchers.IO) {
            svgText = resources.openRawResource(svgRawRes).fileTextContent()
        }
    }
}
