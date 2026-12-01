package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class EncodingFallbackTest {
    private val cp1252 = EncodingInfo("windows-1252", false, LineEnding.LF, false, false, true)

    @Test fun mappableTextKeepsTheOriginalCharset() {
        val (b, i) = EncodingTools.encodeOrUtf8("caf\u00e9", cp1252)
        assertSame(cp1252, i)
        assertEquals(listOf(0x63, 0x61, 0x66, 0xE9), b.map { it.toInt() and 0xFF })
    }

    @Test fun arabicInACp1252FileFallsBackToUtf8InsteadOfFailing() {
        val text = "x = '\u0645\u0631\u062d\u0628\u0627'"
        var threw = false
        try { EncodingTools.encode(text, cp1252) } catch (_: java.nio.charset.CharacterCodingException) { threw = true }
        assertTrue("plain encode still rejects (so the fallback is what saves it)", threw)
        val (b, i) = EncodingTools.encodeOrUtf8(text, cp1252)
        assertEquals("UTF-8", i.charset)
        assertEquals(text, String(b, Charsets.UTF_8))
    }

    @Test fun fallbackKeepsLineEndingAndDropsBomOfOldCharset() {
        val crlf = EncodingInfo("windows-1252", false, LineEnding.CRLF, false, false, true)
        val (b, i) = EncodingTools.encodeOrUtf8("a\n\u0645", crlf)
        assertEquals(LineEnding.CRLF, i.lineEnding)
        assertEquals("a\r\n\u0645", String(b, Charsets.UTF_8))
    }
}
