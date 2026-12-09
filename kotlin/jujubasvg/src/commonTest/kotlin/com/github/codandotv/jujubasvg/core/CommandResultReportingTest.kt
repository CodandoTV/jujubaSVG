package com.github.codandotv.jujubasvg.core

import com.github.codandotv.jujubasvg.core.commander.CommandFailureReason
import com.github.codandotv.jujubasvg.core.commander.CommandResult
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class CommandResultReportingTest {

    @Test
    fun reportCommandResult_successResult_forwardsItWithTheId() {
        val forwarded = mutableListOf<CommandResult>()

        val result = reportCommandResult(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = """{"jujuba":1,"ok":true,"id":"circle_1"}""",
            isActive = true,
            onCommandResult = { forwarded += it },
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
        assertEquals(listOf<CommandResult>(CommandResult.Success(id = "circle_1")), forwarded)
    }

    @Test
    fun reportCommandResult_failureResult_forwardsTheFailure() {
        val forwarded = mutableListOf<CommandResult>()

        reportCommandResult(
            jsCommand = "removeNode('missing')",
            rawResult = """{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"missing"}""",
            isActive = true,
            onCommandResult = { forwarded += it },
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
    fun reportCommandResult_unknownFailureCode_forwardsTheUnknownReason() {
        val forwarded = mutableListOf<CommandResult>()

        reportCommandResult(
            jsCommand = "removeNode('circle_1')",
            rawResult = """{"jujuba":1,"ok":false,"error":"SOMETHING_NEW"}""",
            isActive = true,
            onCommandResult = { forwarded += it },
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
    fun reportCommandResult_jsonEncodedStringResult_unwrapsTheAndroidEncoding() {
        val forwarded = mutableListOf<CommandResult>()

        val result = reportCommandResult(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = "\"{\\\"jujuba\\\":1,\\\"ok\\\":true,\\\"id\\\":\\\"circle_1\\\"}\"",
            isActive = true,
            onCommandResult = { forwarded += it },
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
        assertEquals(listOf<CommandResult>(CommandResult.Success(id = "circle_1")), forwarded)
    }

    @Test
    fun reportCommandResult_disposedComposable_parsesButDoesNotForward() {
        val forwarded = mutableListOf<CommandResult>()

        val result = reportCommandResult(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = """{"jujuba":1,"ok":true,"id":"circle_1"}""",
            isActive = false,
            onCommandResult = { forwarded += it },
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
        assertEquals(emptyList(), forwarded)
    }

    @Test
    fun reportCommandResult_valueThatIsNotAResult_doesNotForward() {
        val forwarded = mutableListOf<CommandResult>()

        val result = reportCommandResult(
            jsCommand = "JSON.stringify({custom: true})",
            rawResult = """{"ok":true,"id":"phantom"}""",
            isActive = true,
            onCommandResult = { forwarded += it },
        )

        assertNull(result)
        assertEquals(emptyList(), forwarded)
    }

    @Test
    fun reportCommandResult_nullRawResult_doesNotForward() {
        assertNull(
            reportCommandResult(
                jsCommand = "removeNode('circle_1')",
                rawResult = null,
                isActive = true,
                onCommandResult = { error("the callback must not run") },
            )
        )
    }

    @Test
    fun reportCommandResult_noCallback_doesNotThrow() {
        val result = reportCommandResult(
            jsCommand = "updateBackgroundColor('circle_1', '#00ff00')",
            rawResult = """{"jujuba":1,"ok":true,"id":"circle_1"}""",
            isActive = true,
            onCommandResult = null,
        )

        assertEquals(CommandResult.Success(id = "circle_1"), result)
    }
}
