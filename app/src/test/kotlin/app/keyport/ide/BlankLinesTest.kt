package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COLLAPSE BLANK LINES - a run of two or more blank lines becomes one, in the selection or the whole document,
 * with nothing outside the range touched and nothing to collapse refused.
 */
class BlankLinesTest {
    private fun apply(content: String, first: Int, last: Int): String {
        val r = BlankLines.collapse(content, first, last) ?: return content
        return content.substring(0, r.start) + r.text + content.substring(r.end)
    }

    @Test fun aRunOfBlankLinesBecomesOne() {
        assertEquals("a\n\nb", apply("a\n\n\n\nb", 0, 4))
        assertEquals("a\n\nb\n", apply("a\n\n\nb\n", 0, 3))
    }

    @Test fun aSingleBlankLineIsLeftAlone() {
        assertNull(BlankLines.collapse("a\n\nb", 0, 2))
        assertNull(BlankLines.collapse("a\nb", 0, 1))
    }

    @Test fun onlyTheSelectedRangeChanges() {
        val doc = "a\n\n\n\nb\n\n\nc"
        assertEquals("the range ends where the selection does", "a\n\nb\n\n\nc", apply(doc, 0, 4))
        assertEquals(2, BlankLines.collapse(doc, 0, 4)!!.removed)
    }

    @Test fun leadingBlankLinesOfTheRangeAreKept() {
        assertEquals("three leading blanks collapse to one, not to none", "\na", apply("\n\n\na", 0, 3))
    }

    @Test fun aTrailingNewlineSurvives() {
        assertEquals("a\n\nb\n", apply("a\n\n\nb\n", 0, 3))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Collapse Blank Lines\", \"\") { collapseBlankLines() }"))
        assertTrue(act.contains("\"edit.collapseBlankLines\" to { collapseBlankLines() }"))
        val helper = Regex("private fun collapseBlankLines\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("BlankLines.collapse(ed.text.toString(), first, last)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No run of blank lines to collapse\""))
        assertTrue(helper.contains("if (c.isSelected) minOf(c.leftLine, c.rightLine) else 0"))
    }
}
