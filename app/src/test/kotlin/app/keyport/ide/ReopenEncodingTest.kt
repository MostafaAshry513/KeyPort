package app.keyport.ide

import java.io.File
import java.nio.charset.Charset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * REOPEN WITH ENCODING FOR EVERY CHARSET THE APP CAN DECODE - the palette offered only UTF-8 and Windows-1252, so a
 * misdetected UTF-16/UTF-32 file (the encodings F19 already round-trips) had no manual route, and ISO-8859-1 was
 * detected but never selectable. Each new row must name a charset EncodingTools.decode really accepts, round-trip the
 * same text, and be reachable through a bindable command id.
 */
class ReopenEncodingTest {
    private val labels = listOf(
        Triple("File: Reopen with Encoding UTF-8", "UTF-8", "file.reopenUtf8"),
        Triple("File: Reopen with Encoding UTF-16LE", "UTF-16LE", "file.reopenUtf16le"),
        Triple("File: Reopen with Encoding UTF-16BE", "UTF-16BE", "file.reopenUtf16be"),
        Triple("File: Reopen with Encoding UTF-32LE", "UTF-32LE", "file.reopenUtf32le"),
        Triple("File: Reopen with Encoding UTF-32BE", "UTF-32BE", "file.reopenUtf32be"),
        Triple("File: Reopen with Encoding Windows-1252", "windows-1252", "file.reopenWin1252"),
        Triple("File: Reopen with Encoding ISO-8859-1", "ISO-8859-1", "file.reopenLatin1"),
    )

    @Test fun everyOfferedCharsetDecodesTheSameText() {
        val text = "hello world"
        for ((label, cs, _) in labels) {
            val bytes = text.toByteArray(Charset.forName(cs))
            val dec = EncodingTools.decode(bytes, cs)
            assertEquals(label + " decodes its own bytes", text, dec.text)
            assertEquals(label + " keeps the chosen charset", cs, dec.info.charset)
        }
    }

    @Test fun everyCharsetHasBothAPaletteRowAndABindableId() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        for ((label, cs, id) in labels) {
            assertTrue("palette row for $label", src.contains("Cmd(\"$label\", \"\") { reopenAs(\"$cs\") }"))
            assertTrue("bindable id $id", src.contains("\"$id\" to { reopenAs(\"$cs\") }"))
        }
    }
}
