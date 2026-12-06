package app.keyport.ide

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The "Change line ending" command (MainActivity.setEol) rewrites the buffer to the chosen ending AND records that
 * ending in the document's EncodingInfo. Save then hands that same buffer to EncodingTools.encode, which re-applies the
 * ending - so the text carries the ending twice and CRLF is written as CR CR LF. A file saved that way opens with a
 * blank line between every line in any other editor, and the F19 gate row cannot see it: that row opens a CRLF file and
 * saves it without ever running the command, so its buffer is LF when it saves.
 *
 * What these pin: the bytes a save writes depend on the ending recorded in EncodingInfo, never on whether the text
 * already happens to contain it. Converting and then saving must equal saving text that already had that ending.
 */
class EncodingEolTest {
    private fun info(e: LineEnding) = EncodingInfo("UTF-8", false, e, false, false, true)

    /** setEol: convert the buffer to [e] and record [e] on the document. */
    private fun afterCommand(text: String, e: LineEnding): ByteArray =
        EncodingTools.encode(EncodingTools.convertLineEnding(text, e), info(e))

    @Test fun crlfCommandThenSaveWritesOneCrLfPerLine() {
        assertArrayEquals(
            byteArrayOf(0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A),
            afterCommand("a\nb\n", LineEnding.CRLF)
        )
    }

    @Test fun lfCommandThenSaveWritesBareLf() {
        assertArrayEquals(byteArrayOf(0x61, 0x0A, 0x62, 0x0A), afterCommand("a\r\nb\r\n", LineEnding.LF))
    }

    @Test fun crCommandThenSaveWritesOneCrPerLine() {
        assertArrayEquals(byteArrayOf(0x61, 0x0D, 0x62, 0x0D), afterCommand("a\nb\n", LineEnding.CR))
    }

    @Test fun convertingThenSavingEqualsSavingThatEndingDirectly() {
        for (e in LineEnding.values()) {
            for (text in listOf("a\nb\n", "a\r\nb\r\n", "a\rb\r", "a\r\nb\nc\r", "no newline")) {
                assertArrayEquals(
                    "ending $e, buffer ${text.replace("\r", "\\r").replace("\n", "\\n")}",
                    EncodingTools.encode(text, info(e)),
                    afterCommand(text, e)
                )
            }
        }
    }

    @Test fun mixedBufferGetsOneEndingPerLine() {
        val out = String(afterCommand("a\r\nb\nc\r", LineEnding.CRLF), Charsets.UTF_8)
        assertEquals("a\r\nb\r\nc\r\n", out)
    }

    @Test fun crlfTextSavedIntoAnLfFileLosesTheCarriageReturns() {
        assertArrayEquals(byteArrayOf(0x61, 0x0A, 0x62), EncodingTools.encode("a\r\nb", info(LineEnding.LF)))
    }

    /** The reason encode exists: a plain LF buffer saved into a CRLF file still gets CRLF. */
    @Test fun lfBufferWithCrlfInfoStillWritesCrlf() {
        assertArrayEquals(byteArrayOf(0x61, 0x0D, 0x0A, 0x62), EncodingTools.encode("a\nb", info(LineEnding.CRLF)))
    }

    /** A fix must not be satisfiable by stripping carriage returns: an opened CRLF file must save back byte for byte. */
    @Test fun crlfFileRoundTripsByteForByte() {
        val bytes = "a\r\nb\r\n".toByteArray()
        val d = EncodingTools.decode(bytes)
        assertEquals(LineEnding.CRLF, d.info.lineEnding)
        assertArrayEquals(bytes, EncodingTools.encode(d.text, d.info))
    }

    @Test fun crFileRoundTripsByteForByte() {
        val bytes = "a\rb\r".toByteArray()
        val d = EncodingTools.decode(bytes)
        assertEquals(LineEnding.CR, d.info.lineEnding)
        assertArrayEquals(bytes, EncodingTools.encode(d.text, d.info))
    }
}
