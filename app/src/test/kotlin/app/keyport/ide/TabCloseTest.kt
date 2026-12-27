package app.keyport.ide

import app.keyport.ide.TabClose.Step
import java.io.File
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

    @Test fun closeSavedPicksOnlyCleanTabsInDescendingOrder() {
        // 0 clean, 1 dirty, 2 clean, 3 dirty, 4 clean
        assertEquals(listOf(4, 2, 0), TabClose.savedVictims(listOf(false, true, false, true, false)))
        assertEquals(emptyList<Int>(), TabClose.savedVictims(listOf(true, true, true)))
        assertEquals(emptyList<Int>(), TabClose.savedVictims(emptyList()))
        // Every tab clean: all are closed, and the empty strip needs the same reseed as Close All.
        val all = listOf(false, false, false)
        assertEquals(listOf(2, 1, 0), TabClose.savedVictims(all))
        assertTrue(TabClose.reseed(remaining = all.size - TabClose.savedVictims(all).size))
    }

    @Test fun theCloseSavedRowAndBindableIdRouteThroughTabCloseAndCloseAt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Close Saved Tabs\", \"\") { closeSavedTabs() }"))
        assertTrue(act.contains("\"file.closeSaved\" to { closeSavedTabs() }"))
        val handler = Regex("private fun closeSavedTabs\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("picks victims from the dirty flags", handler.contains("TabClose.savedVictims(docs.map { it.dirty })"))
        assertTrue("says so when there is nothing to close", handler.contains("toast(\"No saved tabs to close\")"))
        assertTrue("closes through the shared closeAt door", handler.contains("for (i in victims) closeAt(i)"))
        assertTrue("reseeds an emptied strip like Close All", handler.contains("if (TabClose.reseed(docs.size)) newDoc()"))
        assertTrue("reports the count", handler.contains("Closed \${victims.size} saved tab"))
    }
}
