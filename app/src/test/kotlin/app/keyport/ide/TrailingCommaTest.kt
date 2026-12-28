package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: TOGGLE TRAILING COMMAS ON THE SELECTED LINES - the line's own last character decides, the comma goes before the
 * trailing whitespace, a blank line is left alone, and a comma is never invented after an opener or a colon.
 */
class TrailingCommaTest {
    @Test fun aPlainListGainsItsCommas() {
        assertEquals("a,\nb,\nc,", TrailingComma.toggle("a\nb\nc"))
        assertEquals("  1,\n  2,", TrailingComma.toggle("  1\n  2"))
    }

    @Test fun aCommaedListLosesThem() {
        assertEquals("a\nb", TrailingComma.toggle("a,\nb,"))
        assertEquals("  1\n  2", TrailingComma.toggle("  1,\n  2,"))
    }

    @Test fun theTrailingWhitespaceStaysWhereItWas() {
        assertEquals("a,  \nb,", TrailingComma.toggle("a  \nb"))
        assertEquals("a  \nb", TrailingComma.toggle("a,  \nb,"))
    }

    @Test fun anOpenerACloserOrAColonNeverGainsAComma() {
        assertEquals("{\n  a,\n}", TrailingComma.toggle("{\n  a\n}"))
        assertNull("a line that ends in a colon opens a block", TrailingComma.toggle("key:"))
        assertEquals("a value is an item, so it gains one", "key: value,", TrailingComma.toggle("key: value"))
        assertNull(TrailingComma.toggle("{"))
        assertNull(TrailingComma.toggle("("))
        assertNull("a closer is not given one either: `},` is a syntax error at the top level", TrailingComma.toggle("}"))
    }

    @Test fun aCloserStillLosesAStrayComma() {
        assertEquals("}", TrailingComma.toggle("},"))
        assertEquals("]", TrailingComma.toggle("],"))
    }

    @Test fun aBlankLineIsLeftExactlyAsItIs() {
        assertEquals("a,\n\n   \nb,", TrailingComma.toggle("a\n\n   \nb"))
    }

    @Test fun aMixedBlockIsDecidedLineByLine() {
        assertEquals("a,\nb\nc,", TrailingComma.toggle("a\nb,\nc"))
    }

    @Test fun nothingToChangeIsRefused() {
        assertNull(TrailingComma.toggle(""))
        assertNull(TrailingComma.toggle("\n\n  \n"))
        assertNull("a closer cannot take one", TrailingComma.toggle("}\n]\n)"))
        assertNull("nothing that can take a comma", TrailingComma.toggle("{\n[\n("))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Toggle Trailing Commas on the Selected Lines\", \"\") { toggleTrailingCommas() }"))
        assertTrue(act.contains("\"edit.toggleTrailingComma\" to { toggleTrailingCommas() }"))
        val helper = Regex("private fun toggleTrailingCommas\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("TrailingComma.toggle("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to change is said out loud", helper.contains("Nothing to change"))
    }
}
