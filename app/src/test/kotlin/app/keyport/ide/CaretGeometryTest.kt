package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The continuation bar at the end of a line a multi-caret selection passes through.
 *
 * A left-to-right line ends at its right edge, so the bar starts there; a right-to-left line ends at its left edge, so
 * the bar starts one width to the left of it. Drawing both to the right put the Arabic one inside the text it was meant
 * to continue past.
 */
class CaretGeometryTest {
    @Test fun aLeftToRightLinePutsTheBarAtItsRightEdge() {
        assertEquals(300f, CaretGeometry.continuationFillX(false, 300f, 12f))
    }

    @Test fun aRightToLeftLinePutsTheBarOneWidthToTheLeft() {
        assertEquals(288f, CaretGeometry.continuationFillX(true, 300f, 12f))
    }

    @Test fun theTwoDirectionsDifferByExactlyTheBarWidth() {
        val ltr = CaretGeometry.continuationFillX(false, 50f, 7.5f)
        val rtl = CaretGeometry.continuationFillX(true, 50f, 7.5f)
        assertTrue("the RTL bar starts left of the LTR one", rtl < ltr)
        assertEquals(7.5f, ltr - rtl)
    }

    @Test fun theLayoutsAnswerIsUsedHoweverLongTheLineIs() {
        // a 1000-column line, the layout answers column 900: a rule that gave up on long lines would answer 1 here
        assertEquals(901, CaretGeometry.caretOnLine(1, 1, 1000) { 900 })
    }

    @Test fun withNoLayoutToAskTheSameColumnIsKeptAndNotTheStartOfTheLine() {
        // the fallback is the column the caret had, clamped into the line - not offset 0, which is where the layout's
        // silence would have put it
        assertEquals(4, CaretGeometry.caretOnLine(3, 1, 1000) { null })
        assertEquals(4, CaretGeometry.caretOnLine(3, 1, 1000, null))
    }

    @Test fun anAnswerOutsideTheLineIsClampedIntoIt() {
        assertEquals(1, CaretGeometry.caretOnLine(3, 1, 10) { -5 })
        assertEquals(11, CaretGeometry.caretOnLine(3, 1, 10) { 99 })
    }

    @Test fun theColumnTheCaretHadIsClampedToAShorterTargetLine() {
        assertEquals(5, CaretGeometry.caretOnLine(50, 1, 4, null))
    }

    /**
     * The x the layout is asked about belongs to the target row or it does not, and on a shorter row the difference is
     * between the caret's own column and the row's end.
     */
    @Test fun anXPastTheEndOfAShorterRowIsNotOnIt() {
        // a row whose text ends at 98 answers "98" for every x after it; that is the row ending, not a place on it
        assertFalse(CaretGeometry.xInsideRow(115f, 98f))
        assertFalse("a negative x is left of the row", CaretGeometry.xInsideRow(-1f, 98f))
    }

    @Test fun bothEdgesOfTheRowBelongToIt() {
        // 0 is the leading edge of the first character on a left-to-right row, and on a right-to-left row it is the
        // leading edge of the FIRST character too - at the row's end, which is why that edge is inclusive.
        assertTrue(CaretGeometry.xInsideRow(0f, 98f))
        assertTrue(CaretGeometry.xInsideRow(98f, 98f))
        assertTrue("inside the last character's cell", CaretGeometry.xInsideRow(97.5f, 98f))
    }

    @Test fun anEmptyRowHasOnlyItsOwnEdge() {
        // column 0 of an empty line: its start is its end
        assertTrue(CaretGeometry.xInsideRow(0f, 0f))
        assertFalse(CaretGeometry.xInsideRow(0.5f, 0f))
    }
}
