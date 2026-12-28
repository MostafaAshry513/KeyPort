package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: EXTEND THE SELECTION BY A LINE - one more line downward per press, the start never moving, and a refusal at the
 * last line.
 */
class ExtendLineTest {
    private val doc = "one\ntwo\nthree"

    @Test fun aBareCaretGrowsToItsOwnLineFirst() {
        assertEquals(0 to 3, ExtendLine.grow(doc, 1, 1))
    }

    @Test fun eachPressAddsOneMoreLineDownward() {
        assertEquals("one line becomes two", 0 to 7, ExtendLine.grow(doc, 0, 3))
        assertEquals("two become three", 0 to 13, ExtendLine.grow(doc, 0, 7))
    }

    @Test fun theStartNeverMoves() {
        assertEquals("a dragged selection keeps its start", 4 to 13, ExtendLine.grow(doc, 5, 6))
    }

    @Test fun aSelectionReachingTheLastLineIsRefused() {
        assertNull(ExtendLine.grow(doc, 0, 13))
        assertEquals("a caret on the only line selects that line", 0 to 4, ExtendLine.grow("only", 0, 0))
        assertNull("a single-line document has nothing below", ExtendLine.grow("only", 0, 4))
    }

    @Test fun shrinkingDropsTheLastLine() {
        assertEquals("three lines become two", 0 to 7, ExtendLine.shrink(doc, 0, 13))
        assertEquals("two become one", 0 to 3, ExtendLine.shrink(doc, 0, 7))
        assertEquals("the start never moves", 4 to 7, ExtendLine.shrink(doc, 5, 13))
    }

    @Test fun aOneLineSelectionCollapsesAndAnEmptyOneIsRefused() {
        assertEquals("one line has nothing to give back", 0 to 0, ExtendLine.shrink(doc, 0, 3))
        assertNull(ExtendLine.shrink(doc, 5, 5))
        assertNull(ExtendLine.shrink("", 0, 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Extend the Selection by a Line\", \"\") { extendSelectionLine() }"))
        assertTrue(act.contains("\"edit.extendLine\" to { extendSelectionLine() }"))
        assertTrue(act.contains("Cmd(\"Edit: Shrink the Selection by a Line\", \"\") { shrinkSelectionLine() }"))
        assertTrue(act.contains("\"edit.shrinkLine\" to { shrinkSelectionLine() }"))
        val helper = Regex("private fun extendSelectionLine\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ExtendLine.grow(ed.text.toString(), c.left, c.right)"))
        assertTrue(helper.contains("ed.setSelectionRegion(p.line, p.column, q.line, q.column)"))
        assertTrue(helper.contains("\"The selection already reaches the last line\""))
    }
}
