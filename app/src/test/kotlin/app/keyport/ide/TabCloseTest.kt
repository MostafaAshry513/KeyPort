package app.keyport.ide

import app.keyport.ide.TabClose.Step
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TabCloseTest {
    @Test fun closeOthersKeepsTheActiveTab() {
        assertEquals(listOf(3, 1, 0), TabClose.victims(total = 4, active = 2, keepActive = true))
    }

    @Test fun closeAllKeepsNothing() {
        assertEquals(listOf(3, 2, 1, 0), TabClose.victims(total = 4, active = 2, keepActive = false))
    }

    @Test fun theIndicesAreDescendingSoEachOneStillNamesItsTab() {
        val v = TabClose.victims(total = 6, active = 0, keepActive = true)
        assertEquals(v.sortedDescending(), v)
        assertEquals(5, v.size)
    }

    @Test fun anEmptyStripHasNothingToClose() {
        assertEquals(emptyList<Int>(), TabClose.victims(total = 0, active = 0, keepActive = true))
    }

    @Test fun anActiveIndexOutOfRangeClosesEverything() {
        assertEquals(listOf(1, 0), TabClose.victims(total = 2, active = 9, keepActive = true))
    }

    @Test fun nothingToCloseIsItsOwnStep() {
        assertEquals(Step.NOTHING, TabClose.step(toClose = 0, dirtyAmong = 0, armed = false))
    }

    @Test fun modifiedTabsInTheWayNeedTheWarningFirst() {
        assertEquals(Step.WARN, TabClose.step(toClose = 3, dirtyAmong = 2, armed = false))
        assertEquals(Step.CLOSE, TabClose.step(toClose = 3, dirtyAmong = 2, armed = true))
    }

    @Test fun cleanTabsCloseWithoutAWarning() {
        assertEquals(Step.CLOSE, TabClose.step(toClose = 3, dirtyAmong = 0, armed = false))
    }

    @Test fun anArmDiesWithTheEditsItWasTakenAgainst() {
        assertTrue(TabClose.stillArmed(41, 41))
        assertFalse(TabClose.stillArmed(41, 42))
    }

    @Test fun closingEverythingLeavesOneTabToTypeIn() {
        assertTrue(TabClose.reseed(remaining = 0))
        assertFalse(TabClose.reseed(remaining = 1))
    }

    @Test fun theWarningNamesTheCountsAndTheWayBack() {
        assertEquals("Closing 3 tabs, 2 with unsaved changes. Run it again to close; Ctrl+Shift+T restores them.",
            TabClose.warning(toClose = 3, dirtyAmong = 2))
        assertEquals("Closing 1 tab, 1 with unsaved changes. Run it again to close; Ctrl+Shift+T restores them.",
            TabClose.warning(toClose = 1, dirtyAmong = 1))
    }
}
