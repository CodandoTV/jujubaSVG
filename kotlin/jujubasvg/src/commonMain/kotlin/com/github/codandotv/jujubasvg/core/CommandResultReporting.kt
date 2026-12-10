package com.github.codandotv.jujubasvg.core

import co.touchlab.kermit.Logger
import com.github.codandotv.jujubasvg.core.commander.CommandResult

/**
 * Reports the raw JavaScript result of a command while the WebView is still
 * part of the composition.
 *
 * The composable remembers its JavaScript callback once and reads the callback
 * and the disposal flag from state, which no test can exercise without a
 * Compose UI harness. This class is that seam: it takes the values the reads
 * produce, so the "parse, log, forward if still active" wiring is covered by
 * commonTest.
 *
 * Create one instance per result, inside the JavaScript callback, so both
 * values are read when the result arrives instead of when the callback was
 * remembered.
 *
 * @param isActive Whether the WebView is still in the composition. A result
 * that arrives after the composable is disposed is logged, but not forwarded.
 * @param onCommandResult The latest callback handed to the composable, or
 * `null` when the caller does not observe results.
 */
internal class CommandResultReporting(
    private val isActive: Boolean,
    private val onCommandResult: ((CommandResult) -> Unit)?,
) {

    /**
     * Parses [rawResult], logs it, and forwards it to [onCommandResult] when
     * the WebView is still active.
     *
     * @param jsCommand The JavaScript command that produced [rawResult].
     * @param rawResult The value reported by the WebView, or `null` when it has
     * none.
     * @return The parsed result, or `null` when [rawResult] is not a jujubaSVG
     * result.
     */
    fun report(
        jsCommand: String,
        rawResult: String?,
    ): CommandResult? {
        val commandResult = CommandResult.parse(rawResult)

        when (commandResult) {
            // A rejected command is recoverable: the id may be the only thing
            // that is wrong, and the app already receives the result through
            // onCommandResult, so it is logged at warning level instead of
            // error.
            is CommandResult.Failure -> Logger.w {
                buildString {
                    append("JujubaSVG: $jsCommand failed")
                    commandResult.code?.let { append(": $it") }
                    commandResult.id?.let { append(" (id: $it)") }
                }
            }

            is CommandResult.Success -> Logger.d {
                "JujubaSVG: $jsCommand -> ${commandResult.id}"
            }

            null -> Logger.d {
                "JujubaSVG: $jsCommand -> result: $rawResult"
            }
        }

        if (commandResult != null && isActive) {
            onCommandResult?.invoke(commandResult)
        }

        return commandResult
    }
}
