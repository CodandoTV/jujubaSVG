package com.github.codandotv.jujubasvg.core.commander

import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * The outcome of a command executed by jujubaSVG inside the WebView.
 *
 * Commands never throw inside the WebView: the JavaScript layer returns a JSON
 * result and jujubaSVG parses it into one of the subclasses. A command that
 * targets an id that is not in the document completes with [Failure] and
 * [CommandFailureReason.NodeNotFound] instead of failing silently.
 *
 * A result is tagged with the `jujuba` discriminator
 * (`{"jujuba":1,"ok":true,...}`), and the parser ignores any payload without
 * it, so the return value of a [Command.CustomCommand] is never reported as a
 * command result.
 */
public sealed class CommandResult {

    /**
     * A command that jujubaSVG applied to the document.
     *
     * @param id The target element id for node commands, or `null` for the
     * root background color.
     */
    public data class Success(
        val id: String? = null,
    ) : CommandResult()

    /**
     * A command that jujubaSVG rejected.
     *
     * @param reason The normalized reason for the failure.
     * @param code The error code reported by the JavaScript layer, for example
     * `NODE_NOT_FOUND`. It is kept verbatim, so a newer jujubaSVG error can
     * still be inspected when [reason] is [CommandFailureReason.Unknown].
     * @param id The target element id, when the command has one.
     */
    public data class Failure(
        val reason: CommandFailureReason,
        val code: String? = null,
        val id: String? = null,
    ) : CommandResult()

    internal companion object {

        private const val DISCRIMINATOR = "jujuba"
        private const val DISCRIMINATOR_VALUE = 1
        private const val NODE_NOT_FOUND = "NODE_NOT_FOUND"
        private const val SVG_NOT_FOUND = "SVG_NOT_FOUND"

        private val json = Json

        /**
         * Parses the raw result reported by the WebView.
         *
         * Android reports a JavaScript string as a JSON-encoded string, while
         * iOS reports the text itself, so at most one JSON-string layer is
         * unwrapped before the payload is read. Returns `null` when [rawResult]
         * is not a jujubaSVG result, including the return value of a
         * [Command.CustomCommand] that happens to look like one: a result must
         * carry the `jujuba` discriminator.
         */
        internal fun parse(rawResult: String?): CommandResult? {
            val text = rawResult?.trim().orEmpty()
            return runCatching { decodePayload(text)?.toCommandResult() }.getOrNull()
        }

        private fun decodePayload(text: String): JsonObject? {
            val unwrapped = if (text.startsWith("\"")) {
                json.decodeFromString(String.serializer(), text)
            } else {
                text
            }
            return json.parseToJsonElement(unwrapped).jsonObject
        }

        private fun JsonObject.hasJujubaDiscriminator(): Boolean {
            val discriminator = this[DISCRIMINATOR] as? JsonPrimitive ?: return false
            return discriminator.isString.not() && discriminator.intOrNull == DISCRIMINATOR_VALUE
        }

        private fun JsonObject.toCommandResult(): CommandResult? {
            if (hasJujubaDiscriminator().not()) return null

            val ok = this["ok"]?.jsonPrimitive?.booleanOrNull
            val id = this["id"]?.jsonPrimitive?.contentOrNull
            val code = this["error"]?.jsonPrimitive?.contentOrNull
            return when (ok) {
                true -> CommandResult.Success(id)
                false -> CommandResult.Failure(code.toFailureReason(), code, id)
                null -> null
            }
        }

        private fun String?.toFailureReason(): CommandFailureReason = when (this) {
            NODE_NOT_FOUND -> CommandFailureReason.NodeNotFound
            SVG_NOT_FOUND -> CommandFailureReason.SvgNotFound
            else -> CommandFailureReason.Unknown
        }
    }
}

/**
 * Why jujubaSVG rejected a command.
 */
public enum class CommandFailureReason {
    /** No element with the command's id exists in the document. */
    NodeNotFound,

    /** The document has no root `<svg>` element. */
    SvgNotFound,

    /** The JavaScript layer reported an error this version does not know. */
    Unknown,
}
