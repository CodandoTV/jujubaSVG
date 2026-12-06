package com.github.codandotv.jujubasvg.core.commander

import com.github.codandotv.jujubasvg.core.ext.toHex
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.serialization.json.JsonPrimitive

class JujubaCommander {

    private val _command = Channel<String>(Channel.UNLIMITED)
    val command: Flow<String> = _command.receiveAsFlow()

    suspend fun execute(vararg command: Command) {
        val commandJS = command.map {
            convertToJSCode(it)
        }.reduce { acc, s -> acc.plus("\n").plus(s) }

        _command.send(commandJS)
    }

    /**
     * Converts a command into a JavaScript call whose arguments are all literals,
     * so a value containing a quote, a backslash or a newline stays inside its
     * string instead of breaking the command, and numbers are emitted as numbers.
     */
    private fun convertToJSCode(command: Command): String {
        return when (command) {
            is Command.UpdateBackgroundColor ->
                jsCall("updateBackgroundColor", jsString(command.id), jsString(command.color.toHex()))

            is Command.UpdateStrokeColor ->
                jsCall("updateStrokeColor", jsString(command.id), jsString(command.color.toHex()))

            is Command.UpdateStrokeWidth ->
                jsCall("updateStrokeWidth", jsString(command.id), jsNumber(command.widthInPx))

            is Command.RemoveNode ->
                jsCall("removeNode", jsString(command.id))

            is Command.UpdateRootBackgroundColor ->
                jsCall("updateRootBackgroundColor", jsString(command.color.toHex()))

            is Command.AddRoundedImage ->
                jsCall(
                    "addRoundedImage",
                    jsString(command.elementId),
                    jsString(command.imageId),
                    jsString(command.imageUrl),
                    jsNumber(command.widthInPx),
                    jsNumber(command.heightInPx),
                    jsNumber(command.coordinate.x),
                    jsNumber(command.coordinate.y),
                )

            is Command.CustomCommand -> command.jsCode
        }
    }

    /**
     * Builds a JavaScript call from arguments that are already JavaScript literals.
     */
    private fun jsCall(function: String, vararg arguments: String): String =
        arguments.joinToString(prefix = "$function(", separator = ",", postfix = ");")

    /**
     * Encodes a string as a JavaScript literal.
     *
     * The value is JSON-encoded, and valid JSON is also valid JavaScript: quotes,
     * backslashes and control characters stay inside the literal, so the value
     * can never terminate the string or turn into code. JSON leaves U+2028 and
     * U+2029 raw, so both line separators are escaped here as well: a raw one
     * inside a string literal is a `SyntaxError` on engines older than the
     * ES2019 JSON-superset grammar.
     */
    private fun jsString(value: String): String =
        JsonPrimitive(value).toString()
            .replace("\u2028", "\\u2028")
            .replace("\u2029", "\\u2029")

    /**
     * Renders a number as a JavaScript numeric literal.
     *
     * The JSON encoder rejects non-finite values; the plain string form is a
     * valid JavaScript number, including `NaN` and `Infinity`, so a bad
     * coordinate cannot make [execute] throw.
     */
    private fun jsNumber(value: Number): String = value.toString()
}
