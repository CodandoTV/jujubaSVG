package com.github.codandotv.jujubasvg.core

import com.github.codandotv.jujubasvg.core.commander.CommandFailureReason
import com.github.codandotv.jujubasvg.core.commander.CommandResult
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class CommandResultReportingTest {

    @Test
    fun report_successResult_forwardsItWithTheId() {
        val forwarded = mutableListOf<CommandResult>()

        val result = CommandResultReporting(
            isActive = true,
            onCommandResult = { forwarded += it },
        ).report(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = """{"jujuba":1,"ok":true,"id":"circle_1"}""",
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
        assertEquals(listOf<CommandResult>(CommandResult.Success(id = "circle_1")), forwarded)
    }

    @Test
    fun report_failureResult_forwardsTheFailure() {
        val forwarded = mutableListOf<CommandResult>()

        CommandResultReporting(
            isActive = true,
            onCommandResult = { forwarded += it },
        ).report(
            jsCommand = "removeNode('missing')",
            rawResult = """{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"missing"}""",
        )

        assertEquals(
            listOf<CommandResult>(
                CommandResult.Failure(
                    reason = CommandFailureReason.NodeNotFound,
                    code = "NODE_NOT_FOUND",
                    id = "missing",
                )
            ),
            forwarded,
        )
    }

    @Test
    fun report_unknownFailureCode_forwardsTheUnknownReason() {
        val forwarded = mutableListOf<CommandResult>()

        CommandResultReporting(
            isActive = true,
            onCommandResult = { forwarded += it },
        ).report(
            jsCommand = "removeNode('circle_1')",
            rawResult = """{"jujuba":1,"ok":false,"error":"SOMETHING_NEW"}""",
        )

        assertEquals(
            CommandResult.Failure(
                reason = CommandFailureReason.Unknown,
                code = "SOMETHING_NEW",
                id = null,
            ),
            forwarded.single(),
        )
    }

    @Test
    fun report_jsonEncodedStringResult_unwrapsTheAndroidEncoding() {
        val forwarded = mutableListOf<CommandResult>()

        val result = CommandResultReporting(
            isActive = true,
            onCommandResult = { forwarded += it },
        ).report(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = "\"{\\\"jujuba\\\":1,\\\"ok\\\":true,\\\"id\\\":\\\"circle_1\\\"}\"",
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
        assertEquals(listOf<CommandResult>(CommandResult.Success(id = "circle_1")), forwarded)
    }

    @Test
    fun report_disposedComposable_parsesButDoesNotForward() {
        val forwarded = mutableListOf<CommandResult>()

        val result = CommandResultReporting(
            isActive = false,
            onCommandResult = { forwarded += it },
        ).report(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = """{"jujuba":1,"ok":true,"id":"circle_1"}""",
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
        assertEquals(emptyList(), forwarded)
    }

    @Test
    fun report_valueThatIsNotAResult_doesNotForward() {
        val forwarded = mutableListOf<CommandResult>()

        val result = CommandResultReporting(
            isActive = true,
            onCommandResult = { forwarded += it },
        ).report(
            jsCommand = "JSON.stringify({custom: true})",
            rawResult = """{"ok":true,"id":"phantom"}""",
        )

        assertNull(result)
        assertEquals(emptyList(), forwarded)
    }

    @Test
    fun report_nullRawResult_doesNotForward() {
        assertNull(
            CommandResultReporting(
                isActive = true,
                onCommandResult = { error("the callback must not run") },
            ).report(
                jsCommand = "removeNode('circle_1')",
                rawResult = null,
            )
        )
    }

    @Test
    fun report_noCallback_doesNotThrow() {
        val result = CommandResultReporting(
            isActive = true,
            onCommandResult = null,
        ).report(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = """{"jujuba":1,"ok":true,"id":"circle_1"}""",
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
    }
}
