package app.keyport.ide

import org.junit.Assert.assertEquals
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
}
