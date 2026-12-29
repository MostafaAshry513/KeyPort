package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: STRIP THE SELECTION'S EMPHASIS - the pairs go and the words stay, a marker only counts as a delimiter by its
 * neighbours, a lone marker is left alone, and nothing removed is refused.
 */
class EmphasisStripTest {
    @Test fun thePairsGo() {
        assertEquals("bold", EmphasisStrip.of("**bold**"))
        assertEquals("italic", EmphasisStrip.of("_italic_"))
        assertEquals("struck", EmphasisStrip.of("~~struck~~"))
        assertEquals("code", EmphasisStrip.of("`code`"))
        assertEquals("a and b", EmphasisStrip.of("*a* and *b*"))
    }

    @Test fun anIdentifierIsNotEmphasis() {
        assertNull("snake_case_name is a name, not emphasis", EmphasisStrip.of("snake_case_name"))
        assertNull("2*3*4 is arithmetic", EmphasisStrip.of("2*3*4"))
        assertEquals("a snake_case_name", EmphasisStrip.of("*a* snake_case_name"))
    }

    @Test fun aLoneMarkerIsLeftAlone() {
        assertNull(EmphasisStrip.of("a * b"))
        assertNull(EmphasisStrip.of("**unclosed"))
        assertNull(EmphasisStrip.of("one ` backtick"))
    }

    @Test fun nestedEmphasisIsStrippedFromTheOutsideIn() {
        // THE SHAPE THE LAST REPORT NAMED AS UNASSERTED. The pair pass runs before the delimiter pass, so `**` goes first
        // and the `_` inside it is then a delimiter like any other.
        assertEquals("bold and italic", EmphasisStrip.of("**bold _and italic_**"))
        assertEquals("bold", EmphasisStrip.of("**_bold_**"))
        assertEquals("a b c", EmphasisStrip.of("_a **b** c_"))
        assertEquals("struck code", EmphasisStrip.of("~~struck `code`~~"))
    }

    @Test fun theRestOfTheTextIsUntouched() {
        assertEquals("if (x == 1) { y = 2 }", EmphasisStrip.of("**if** (x == 1) { _y_ = 2 }"))
    }

    @Test fun nothingToStripIsRefused() {
        assertNull(EmphasisStrip.of(""))
        assertNull(EmphasisStrip.of("plain text"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Strip the Selection's Emphasis\", id = \"edit.stripEmphasis\", \"\") { stripEmphasis() }"))
        assertTrue(act.contains("\"edit.stripEmphasis\" to { stripEmphasis() }"))
        val helper = Regex("private fun stripEmphasis\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("EmphasisStrip.of("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing stripped is said out loud", helper.contains("No emphasis"))
    }
}
