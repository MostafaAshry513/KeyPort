package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LinkMirrorTest {
    @Test fun touchRoundTrips() {
        val (a, x, y) = LinkProtocol.decodeTouch(LinkProtocol.encodeTouch(2, 0.25f, 0.75f))
        assertEquals(2, a); assertEquals(0.25f, x, 0f); assertEquals(0.75f, y, 0f)
    }

    @Test fun keyEventRoundTrips() {
        val (a, k, m) = LinkProtocol.decodeKeyEv(LinkProtocol.encodeKeyEv(1, 66, 4096))
        assertEquals(1, a); assertEquals(66, k); assertEquals(4096, m)
    }

    @Test fun shortFramesAreRejected() {
        var threw = false
        try { LinkProtocol.decodeTouch(ByteArray(3)) } catch (_: IllegalArgumentException) { threw = true }
        assertTrue(threw)
    }

    @Test fun newFrameTypesDoNotCollide() {
        val t = listOf(LinkProtocol.T_LEVEL, LinkProtocol.T_IMAGE, LinkProtocol.T_TOUCH, LinkProtocol.T_KEYEV, LinkProtocol.T_TEXT, LinkProtocol.T_SEC, LinkProtocol.T_AUTH)
        assertEquals(t.size, t.toSet().size)
    }
}
