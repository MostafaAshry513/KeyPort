package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class EncodingAuditTest {
    @Test fun undefined1252BytesRoundTripUnchanged() {
        val bytes = byteArrayOf('a'.code.toByte(), 0x81.toByte(), 0x8D.toByte(), 0x8F.toByte(), 0x90.toByte(), 0x9D.toByte(), 0xE9.toByte(), '\n'.code.toByte())
        val d = EncodingTools.decode(bytes)
        assertFalse(d.text.contains('\uFFFD'))
        assertArrayEquals(bytes, EncodingTools.encode(d.text, d.info))
    }

    @Test fun ordinary1252FileStillUses1252() {
        val bytes = byteArrayOf(0x93.toByte(), 'x'.code.toByte(), 0x94.toByte(), '\n'.code.toByte())
        val d = EncodingTools.decode(bytes)
        assertEquals("windows-1252", d.info.charset)
        assertEquals("\u201Cx\u201D\n", d.text)
    }

    @Test fun largeFileCutDoesNotSplitAMultibyteCharacter() {
        val n = LargeOpen.VIEW_BYTES
        val bytes = ByteArray(n + 10)
        bytes[0] = 'a'.code.toByte()
        val ar = "\u0645".toByteArray(Charsets.UTF_8)   // 2 bytes
        var i = 1
        while (i + 1 < bytes.size) { bytes[i] = ar[0]; bytes[i + 1] = ar[1]; i += 2 }
        val p = LargeOpen.prepare(bytes, LargeFileStrategy.LIGHT_MAX_BYTES + 1)!!
        assertEquals("UTF-8", p.enc.charset)
        assertFalse(p.text.contains('\uFFFD'))
        assertTrue(p.truncated)
    }

    @Test fun utf8SafeEndBacksUpOverAPartialCharacter() {
        val b = "ab\u0645".toByteArray(Charsets.UTF_8)   // a b D9 85
        assertEquals(2, EncodingTools.utf8SafeEnd(b, 3))
        assertEquals(4, EncodingTools.utf8SafeEnd(b, 4))
        assertEquals(2, EncodingTools.utf8SafeEnd(b, 2))
    }
}
