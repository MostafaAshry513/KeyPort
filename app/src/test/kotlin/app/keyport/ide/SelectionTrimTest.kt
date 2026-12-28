package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: TRIM THE SELECTION'S EDGES - the whitespace at the two ends goes, everything inside stays exactly as it was, a
 * selection that is all whitespace or already trimmed is refused, and the blank-line command it sits next to is a
 * different command with a different answer.
 */
class SelectionTrimTest {
    @Test fun theEndsGo() {
        assertEquals("value", SelectionTrim.trim("  value  "))
        assertEquals("value", SelectionTrim.trim("\tvalue\n"))
        assertEquals("a", SelectionTrim.trim("\n\n  a  \n\n"))
    }

    @Test fun theInsideStaysExactlyAsItWas() {
        assertEquals("a  b", SelectionTrim.trim("  a  b  "))
        assertEquals("a\n  b", SelectionTrim.trim("a\n  b\n"))
        assertEquals("a\n\nb", SelectionTrim.trim("  a\n\nb  "))
    }

    @Test fun aSelectionThatIsAllWhitespaceIsRefused() {
        assertNull("there would be nothing left to keep", SelectionTrim.trim("   "))
        assertNull(SelectionTrim.trim("\n\t \n"))
    }

    @Test fun nothingToTrimIsRefused() {
        assertNull(SelectionTrim.trim(""))
        assertNull("already trimmed", SelectionTrim.trim("value"))
        assertNull(SelectionTrim.trim("a b"))
    }

    @Test fun thisIsNotTheBlankLineCommand() {
        // EdgeTrim drops whole blank lines and keeps the text of the rest byte for byte; this trims the characters at the
        // two ends. A block whose first line is indented keeps its indentation there and loses it here.
        assertEquals("  code\n  more", EdgeTrim.trim("  code\n  more\n\n"))
        assertEquals("code\n  more", SelectionTrim.trim("  code\n  more\n\n"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Trim the Selection's Edges\", \"\") { trimSelectionEdges() }"))
        assertTrue(act.contains("\"edit.trimSelectionEdges\" to { trimSelectionEdges() }"))
        assertTrue("the blank-line command keeps its own id", act.contains("\"edit.trimEdges\" to { trimEdgeBlankLines() }"))
        val helper = Regex("private fun trimSelectionEdges\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("SelectionTrim.trim("))
        assertTrue("a selection is required", helper.contains("if (!c.isSelected)"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to trim is said out loud", helper.contains("Nothing to trim"))
    }
}
