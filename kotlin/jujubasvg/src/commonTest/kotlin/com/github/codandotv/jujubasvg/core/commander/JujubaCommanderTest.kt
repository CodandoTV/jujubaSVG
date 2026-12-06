package com.github.codandotv.jujubasvg.core.commander

import androidx.compose.ui.graphics.Color
import com.github.codandotv.jujubasvg.model.NodeCoordinate
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.yield
import kotlin.test.Test
import kotlin.test.assertEquals

class JujubaCommanderTest {

    @Test
    fun updateBackgroundColor_emitsCorrectJS() = runTest {
        assertEquals(
            """updateBackgroundColor("n1","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = "n1", color = Color.White)),
        )
    }

    @Test
    fun updateStrokeColor_emitsCorrectJS() = runTest {
        assertEquals(
            """updateStrokeColor("n2","#000000ff");""",
            capture(Command.UpdateStrokeColor(id = "n2", color = Color.Black)),
        )
    }

    @Test
    fun updateStrokeWidth_emitsCorrectJS() = runTest {
        assertEquals(
            """updateStrokeWidth("n3",5);""",
            capture(Command.UpdateStrokeWidth(id = "n3", widthInPx = 5)),
        )
    }

    @Test
    fun removeNode_emitsCorrectJS() = runTest {
        assertEquals(
            """removeNode("n4");""",
            capture(Command.RemoveNode(id = "n4")),
        )
    }

    @Test
    fun updateRootBackgroundColor_emitsCorrectJS() = runTest {
        assertEquals(
            """updateRootBackgroundColor("#ffffffff");""",
            capture(Command.UpdateRootBackgroundColor(color = Color.White)),
        )
    }

    @Test
    fun customCommand_emitsRawJS() = runTest {
        val jsCode = "console.log('hello world');"

        assertEquals(jsCode, capture(Command.CustomCommand(jsCode = jsCode)))
    }

    @Test
    fun addRoundedImage_emitsNumbersUnquoted() = runTest {
        assertEquals(
            """addRoundedImage("container","img1","https://example.com/image.png",100,200,10.5,20.75);""",
            capture(
                Command.AddRoundedImage(
                    elementId = "container",
                    imageId = "img1",
                    imageUrl = "https://example.com/image.png",
                    widthInPx = 100,
                    heightInPx = 200,
                    coordinate = NodeCoordinate(x = 10.5f, y = 20.75f),
                )
            ),
        )
    }

    @Test
    fun execute_multipleCommands_concatenatesWithNewlines() = runTest {
        assertEquals(
            "removeNode(\"n1\");\nremoveNode(\"n2\");",
            capture(Command.RemoveNode(id = "n1"), Command.RemoveNode(id = "n2")),
        )
    }

    @Test
    fun updateBackgroundColor_singleQuote_staysInsideTheLiteral() = runTest {
        assertEquals(
            """updateBackgroundColor("d'oeste","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = "d'oeste", color = Color.White)),
        )
    }

    @Test
    fun updateBackgroundColor_backslash_isEscaped() = runTest {
        assertEquals(
            """updateBackgroundColor("a\\b","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = """a\b""", color = Color.White)),
        )
    }

    @Test
    fun updateBackgroundColor_newline_isEscaped() = runTest {
        assertEquals(
            """updateBackgroundColor("line\nbreak","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = "line\nbreak", color = Color.White)),
        )
    }

    @Test
    fun updateBackgroundColor_lineSeparators_areEscaped() = runTest {
        assertEquals(
            """updateBackgroundColor("a\u2028b\u2029c","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = "a\u2028b\u2029c", color = Color.White)),
        )
    }

    @Test
    fun updateBackgroundColor_doubleQuote_isEscaped() = runTest {
        assertEquals(
            """updateBackgroundColor("he said \"hi\"","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = "he said \"hi\"", color = Color.White)),
        )
    }

    @Test
    fun updateBackgroundColor_scriptTag_staysInsideTheLiteral() = runTest {
        assertEquals(
            """updateBackgroundColor("</script>","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = "</script>", color = Color.White)),
        )
    }

    @Test
    fun updateBackgroundColor_injectedPayload_isDataNotCode() = runTest {
        assertEquals(
            """updateBackgroundColor("x');alert(1);//","#ffffffff");""",
            capture(Command.UpdateBackgroundColor(id = """x');alert(1);//""", color = Color.White)),
        )
    }

    @Test
    fun addRoundedImage_imageUrlWithQuote_staysInsideTheLiteral() = runTest {
        assertEquals(
            """addRoundedImage("container","img1","https://example.com/it's.png",10,20,0.0,0.0);""",
            capture(
                Command.AddRoundedImage(
                    elementId = "container",
                    imageId = "img1",
                    imageUrl = "https://example.com/it's.png",
                    widthInPx = 10,
                    heightInPx = 20,
                    coordinate = NodeCoordinate(x = 0f, y = 0f),
                )
            ),
        )
    }

    /**
     * Executes the given commands and returns the JavaScript the commander emitted.
     */
    private suspend fun TestScope.capture(vararg commands: Command): String {
        val commander = JujubaCommander()
        val emitted = mutableListOf<String>()
        val job = backgroundScope.launch {
            commander.command.collect { emitted.add(it) }
        }
        yield()

        commander.execute(*commands)
        yield()

        job.cancel()
        return emitted.single()
    }
}
