package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Tab and Shift+Tab on a selection. The two-line case is the one that means anything: a build that indents
 * only the first line of a block passes every one-line test, so the control for this file is a mutation that
 * does exactly that, and it is expected to leave oneLineAlone green and the two-line cases red.
 */
class IndentSelectionTest {

    private fun apply(text: String, e: IndentEdit) =
        text.substring(0, e.replaceStart) + e.replacement + text.substring(e.replaceEnd)

    @Test fun twoLinesBothMoveAndTheSelectionStillCoversThem() {
        val src = "a\nb\n"
        val e = IndentSelection.indent(src, 0, 4, "    ")
        assertEquals("    a\n    b\n", apply(src, e))
        assertEquals("the selection still covers both lines", "    a\n    b\n", apply(src, e).substring(e.selStart, e.selEnd))
    }

    @Test fun shiftTabPutsThemBackByteForByte() {
        val src = "a\nb\n"
        val up = IndentSelection.indent(src, 0, 4, "    ")
        val indented = apply(src, up)
        val down = IndentSelection.outdent(indented, up.selStart, up.selEnd, "    ")
        assertEquals("byte for byte back to the original", src, apply(indented, down))
        assertEquals("and the selection is the original one again", "a\nb\n", apply(indented, down).substring(down.selStart, down.selEnd))
    }

    @Test fun oneLineMovesAloneAndItsNeighbourDoesNot() {
        // the caret's line only: line 2 selected, lines 1 and 3 untouched
        val src = "a\nb\nc\n"
        val e = IndentSelection.indent(src, 2, 3, "  ")
        assertEquals("a\n  b\nc\n", apply(src, e))
    }

    @Test fun aSelectionEndingAtALineStartDoesNotTakeTheNextLine() {
        val src = "a\nb\nc\n"
        // "a\nb\n" ends at offset 4, which is the start of line 3
        val e = IndentSelection.indent(src, 0, 4, "  ")
        assertEquals("  a\n  b\nc\n", apply(src, e))
    }

    @Test fun anEmptyLineInTheBlockGainsNothingButKeepsItsPlace() {
        val src = "a\n\nb\n"
        val e = IndentSelection.indent(src, 0, 5, "  ")
        assertEquals("  a\n\n  b\n", apply(src, e))
    }

    @Test fun outdentRemovesOneTabOrUpToATabStopOfSpaces() {
        assertEquals("  a", apply("      a", IndentSelection.outdent("      a", 0, 7, "    ")))
        assertEquals("a", apply("\ta", IndentSelection.outdent("\ta", 0, 2, "    ")))
        // a line with one space loses the one it has rather than eating the character after it
        assertEquals("a", apply(" a", IndentSelection.outdent(" a", 0, 2, "    ")))
        // an unindented line is left alone
        assertEquals("a\nb", apply("a\nb", IndentSelection.outdent("a\nb", 0, 3, "    ")))
    }

    @Test fun nothingSelectedIsNoEdit() {
        val src = "a\nb\n"
        val e = IndentSelection.indent(src, 2, 2, "    ")
        assertEquals(src, apply(src, e))
        assertEquals(2, e.selStart)
        assertEquals(2, e.selEnd)
    }
}
