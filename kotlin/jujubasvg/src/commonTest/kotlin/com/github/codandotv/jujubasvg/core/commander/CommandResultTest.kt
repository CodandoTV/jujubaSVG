package com.github.codandotv.jujubasvg.core.commander

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class CommandResultTest {

    @Test
    fun parse_plainSuccess_returnsSuccessWithId() {
        assertEquals(
            CommandResult.Success(id = "circle_1"),
            CommandResult.parse("""{"jujuba":1,"ok":true,"id":"circle_1"}"""),
        )
    }

    @Test
    fun parse_jsonEncodedStringResult_unwrapsTheAndroidEncoding() {
        val androidResult = "\"{\\\"jujuba\\\":1,\\\"ok\\\":true,\\\"id\\\":\\\"circle_1\\\"}\""

        assertEquals(
            CommandResult.Success(id = "circle_1"),
            CommandResult.parse(androidResult),
        )
    }

    @Test
    fun parse_successWithoutId_returnsSuccessWithNullId() {
        assertEquals(
            CommandResult.Success(id = null),
            CommandResult.parse("""{"jujuba":1,"ok":true}"""),
        )
    }

    @Test
    fun parse_nodeNotFound_returnsFailureWithReasonCodeAndId() {
        assertEquals(
            CommandResult.Failure(
                reason = CommandFailureReason.NodeNotFound,
                code = "NODE_NOT_FOUND",
                id = "missing",
            ),
            CommandResult.parse("""{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"missing"}"""),
        )
    }

    @Test
    fun parse_svgNotFound_returnsFailureWithoutId() {
        assertEquals(
            CommandResult.Failure(
                reason = CommandFailureReason.SvgNotFound,
                code = "SVG_NOT_FOUND",
                id = null,
            ),
            CommandResult.parse("""{"jujuba":1,"ok":false,"error":"SVG_NOT_FOUND"}"""),
        )
    }

    @Test
    fun parse_unknownErrorCode_keepsTheCode() {
        assertEquals(
            CommandResult.Failure(
                reason = CommandFailureReason.Unknown,
                code = "SOMETHING_NEW",
                id = "circle_1",
            ),
            CommandResult.parse("""{"jujuba":1,"ok":false,"error":"SOMETHING_NEW","id":"circle_1"}"""),
        )
    }

    @Test
    fun parse_customCommandValue_returnsNull() {
        assertNull(CommandResult.parse("42"))
        assertNull(CommandResult.parse("not json"))
        assertNull(CommandResult.parse(""))
        assertNull(CommandResult.parse(null))
    }

    @Test
    fun parse_payloadWithoutOk_returnsNull() {
        assertNull(CommandResult.parse("""{"jujuba":1,"id":"circle_1"}"""))
    }

    @Test
    fun parse_payloadWithoutDiscriminator_returnsNull() {
        assertNull(CommandResult.parse("""{"ok":true,"id":"circle_1"}"""))
        assertNull(CommandResult.parse("""{"ok":false,"error":"NODE_NOT_FOUND"}"""))
    }

    @Test
    fun parse_payloadWithAnotherDiscriminator_returnsNull() {
        assertNull(CommandResult.parse("""{"jujuba":2,"ok":true,"id":"circle_1"}"""))
        assertNull(CommandResult.parse("""{"jujuba":"1","ok":true,"id":"circle_1"}"""))
    }

    @Test
    fun parse_jsonStringThatIsNotAnObject_returnsNull() {
        assertNull(CommandResult.parse("\"hello\""))
    }
}
