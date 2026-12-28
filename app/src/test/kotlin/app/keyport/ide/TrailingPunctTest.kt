package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: TRIM THE TRAILING PUNCTUATION - the comma a column arrives with goes from the end of every line, the line's own
 * trailing whitespace stays, a mark between two items is not a trailing mark, and nothing removed is refused.
 */
class TrailingPunctTest {
    @Test fun theColumnComesClean() {
        assertEquals("a\nb\nc", TrailingPunct.trim("a,\nb,\nc,"))
        assertEquals("a\nb", TrailingPunct.trim("a;\nb:"))
    }

    @Test fun aRunOfMarksGoesTogether() {
        assertEquals("a", TrailingPunct.trim("a,;"))
        assertEquals("a", TrailingPunct.trim("a..."))
        assertEquals("a", TrailingPunct.trim("a,.;:"))
    }

    @Test fun theTrailingWhitespaceStays() {
        assertEquals("a \nb", TrailingPunct.trim("a. \nb,"))
        assertEquals("a  ", TrailingPunct.trim("a,  "))
    }

    @Test fun aMarkInsideTheLineIsNotATrailingMark() {
        assertNull(TrailingPunct.trim("a, b"))
        assertNull(TrailingPunct.trim("key: value"))
        assertEquals("a, b\nc", TrailingPunct.trim("a, b,\nc,"))
    }

    @Test fun nothingToTrimIsRefused() {
        assertNull(TrailingPunct.trim(""))
        assertNull(TrailingPunct.trim("plain text"))
        assertNull(TrailingPunct.trim("a\nb"))
    }

    @Test fun theRestOfTheLineIsUntouched() {
        assertEquals("  a  b", TrailingPunct.trim("  a  b,"))
        assertEquals("it's", TrailingPunct.trim("it's,"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Trim the Trailing Punctuation\", \"\") { trimTrailingPunctuation() }"))
        assertTrue(act.contains("\"edit.trimTrailingPunct\" to { trimTrailingPunctuation() }"))
        assertTrue("the whitespace command keeps its own id", act.contains("\"edit.trimTrailing\" to {"))
        val helper = Regex("private fun trimTrailingPunctuation\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("TrailingPunct.trim("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to trim is said out loud", helper.contains("No trailing punctuation"))
    }
}
