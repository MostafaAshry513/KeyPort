package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE POSITION A READER COPIES OUT OF A LOG: `42:10`.
 *
 * The go-to field was digits only, so that position became line 4210 - a line that does not exist, from a position that
 * did. These tests pin the grammar (at most one colon, digits only), the meaning (line 1-based, column optional) and the
 * refusals (no line number at all).
 */
class GotoInputTest {
    @Test fun theFilterKeepsDigitsAndOneColon() {
        assertEquals("12:5", GotoInput.filter("12:5"))
        assertEquals("123", GotoInput.filter("1a2 3\u0664"))
        // A second colon is dropped rather than moving the column.
        assertEquals("12:5", GotoInput.filter("12:5:7"))
        assertEquals(":5", GotoInput.filter("a:5"))
        assertEquals("", GotoInput.filter("abc"))
    }

    @Test fun aLineOnItsOwnStillWorks() {
        assertEquals(42 to null, GotoInput.parse("42"))
        // Whitespace and letters never reach the parse, but a paste can carry them.
        assertEquals(42 to null, GotoInput.parse(" 42 "))
    }

    @Test fun aColumnIsOptionalAndParsedAfterTheColon() {
        assertEquals(42 to 10, GotoInput.parse("42:10"))
        assertEquals(7 to 1, GotoInput.parse("7:1"))
        // A colon with nothing after it is a line with no column, not an error.
        assertEquals(12 to null, GotoInput.parse("12:"))
    }

    @Test fun aPositionWithNoLineIsRefused() {
        assertNull(GotoInput.parse(""))
        assertNull(GotoInput.parse(":"))
        assertNull(GotoInput.parse("0"))
        assertNull(GotoInput.parse("0:5"))
        assertNull(GotoInput.parse("abc"))
    }

    /**
     * THE WIRING, READ FROM THE SOURCE: a parser nothing calls would leave the field as it was. The typed colon, the
     * paste filter, the Enter path and the column landing all have to be there, and the landing has to clamp against the
     * line the tab holds.
     */
    @Test fun theFieldAcceptsTheColonAndTheJumpUsesTheColumn() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("a typed colon reaches the field", act.contains("c in '0'.code..'9'.code || c == ':'.code"))
        assertTrue("a pasted position is filtered, not stripped", act.contains("val t = GotoInput.filter(clipboardText())"))
        assertTrue("Enter parses line and column", act.contains("val at = GotoInput.parse(gotoText)"))
        assertTrue("and both are handed to the jump", act.contains("gotoLine(at.first, at.second)"))
        assertTrue(
            "the column is clamped against the line the caret landed on",
            Regex("fun gotoLine\\(n: Int, col: Int\\? = null\\)[\\s\\S]{0,900}?getColumnCount\\(target\\)[\\s\\S]{0,200}?setSelectionRegion\\(target, c, target, c\\)").containsMatchIn(act),
        )
        val ime = File("src/main/kotlin/app/keyport/ide/ImeBridge.kt").readText()
        assertTrue("the IME path uses the same grammar", ime.contains("fun gotoDigits(s: String): String = GotoInput.filter(s)"))
    }

    @Test fun aClipboardPositionCanBeTheFieldFormOrAPathWithLineAndColumn() {
        assertEquals(42 to 10, GotoInput.parseClipboard("42:10"))
        assertEquals(42 to null, GotoInput.parseClipboard("42"))
        assertEquals(42 to 10, GotoInput.parseClipboard("/srv/app/a.py:42:10"))
        assertEquals(42 to null, GotoInput.parseClipboard("/srv/app/a.py:42"))
        assertEquals(7 to 1, GotoInput.parseClipboard("C:\\work\\a.py:7:1"))
        assertEquals(12 to 5, GotoInput.parseClipboard("note 12:5"))
    }

    @Test fun clipboardTextWithoutAValidPositionOrAUrlIsRefused() {
        assertNull(GotoInput.parseClipboard(""))
        assertNull(GotoInput.parseClipboard("no position here"))
        assertNull(GotoInput.parseClipboard("a.py:0:5"))
        assertNull(GotoInput.parseClipboard("a.py:5:0"))
        assertNull(GotoInput.parseClipboard("https://example.com:8080/path"))
    }

    @Test fun theClipboardJumpRowAndHandlerExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Go to Line from Clipboard\", \"\") { gotoLineFromClipboard() }"))
        assertTrue(act.contains("\"goto.lineFromClipboard\" to { gotoLineFromClipboard() }"))
        val handler = Regex("private fun gotoLineFromClipboard\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(handler.contains("val clip = clipboardText().trim()"))
        assertTrue(handler.contains("if (clip.isEmpty()) { say(\"goto.clipboard\", \"The clipboard is empty\"); return }"))
        assertTrue(handler.contains("val at = GotoInput.parseClipboard(clip)"))
        assertTrue(handler.contains("say(\"goto.clipboard\", \"No line:column position in the clipboard\")"))
        assertTrue(handler.contains("gotoLine(at.first, at.second)"))
    }


    @Test fun theSelectionJumpRowAndHandlerExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Go to Line from Selection\", \"\") { gotoLineFromSelection() }"))
        assertTrue(act.contains("\"goto.lineFromSelection\" to { gotoLineFromSelection() }"))
        val handler = Regex("private fun gotoLineFromSelection\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(handler.contains("if (!c.isSelected) { say(\"goto.selection\", \"Select a line:column position first\"); return }"))
        assertTrue(handler.contains("GotoInput.parseClipboard(ed.text.subSequence(c.left, c.right).toString())"))
        assertTrue(handler.contains("say(\"goto.selection\", \"No line:column position in the selection\")"))
        assertTrue(handler.contains("gotoLine(at.first, at.second)"))
    }

}
