package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/** Screen frames cross a socket: a corrupt length must never become a huge allocation. */
class LinkAuditTest {
    private fun screen(title: String) = LinkProtocol.Screen(80, 24, 3, 2, title, listOf("first", "second"))

    @Test fun longTitleRoundTrips() {
        val d = LinkProtocol.decodeScreen(LinkProtocol.encodeScreen(screen("t".repeat(400))))
        assertEquals("t".repeat(400), d.title)
        assertEquals(80, d.cols); assertEquals(24, d.rows); assertEquals(3, d.cursorCol); assertEquals(2, d.cursorRow)
        assertEquals(listOf("first", "second"), d.lines)
    }

    @Test fun corruptTitleLengthRejected() {
        val raw = LinkProtocol.encodeScreen(screen("x"))
        raw[8] = 0x40.toByte(); raw[9] = 0x00.toByte()   // title length 16384 with a handful of bytes left
        try { LinkProtocol.decodeScreen(raw); fail() } catch (_: IllegalArgumentException) {}
    }

    @Test fun corruptBodyLengthRejected() {
        val raw = LinkProtocol.encodeScreen(screen("x"))
        raw[11] = 0x40.toByte()   // body length becomes 0x40......, far past the message end
        try { LinkProtocol.decodeScreen(raw); fail() } catch (_: IllegalArgumentException) {}
    }
}
