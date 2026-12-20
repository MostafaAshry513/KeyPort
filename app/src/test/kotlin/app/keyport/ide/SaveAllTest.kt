package app.keyport.ide

import app.keyport.ide.SaveAll.Plan
import org.junit.Assert.assertEquals
import org.junit.Test

class SaveAllTest {
    @Test fun anUnchangedTabIsNotSaved() {
        assertEquals(Plan.UNCHANGED, SaveAll.plan(dirty = false, hasPath = true, readOnly = false, noWrite = false))
    }

    @Test fun aDirtyTabWithAPathIsSaved() {
        assertEquals(Plan.SAVE, SaveAll.plan(dirty = true, hasPath = true, readOnly = false, noWrite = false))
    }

    @Test fun anUntitledBufferIsSkippedRatherThanNamed() {
        assertEquals(Plan.NO_NAME, SaveAll.plan(dirty = true, hasPath = false, readOnly = false, noWrite = false))
    }

    @Test fun readOnlyAndUnwritableAreTheirOwnReasons() {
        assertEquals(Plan.READ_ONLY, SaveAll.plan(dirty = true, hasPath = true, readOnly = true, noWrite = false))
        assertEquals(Plan.UNWRITABLE, SaveAll.plan(dirty = true, hasPath = true, readOnly = false, noWrite = true))
    }

    @Test fun theCountsSeparateWhatSavesFromWhatIsReported() {
        val plans = listOf(Plan.SAVE, Plan.SAVE, Plan.UNCHANGED, Plan.NO_NAME, Plan.READ_ONLY)
        val (saving, skipped) = SaveAll.count(plans)
        assertEquals(2, saving)
        assertEquals(listOf(Plan.NO_NAME, Plan.READ_ONLY), skipped)
    }

    @Test fun aSummaryCountsTheReasonsByKind() {
        assertEquals("Saving 5 tabs; skipped 2: 1 read-only, 1 remote changed",
            SaveAll.summary(5, listOf(Plan.READ_ONLY, Plan.REMOTE_CHANGED)))
        assertEquals("Saving 2 tabs; skipped 3: 3 read-only",
            SaveAll.summary(2, listOf(Plan.READ_ONLY, Plan.READ_ONLY, Plan.READ_ONLY)))
        assertEquals("Saving 1 tab; skipped 1: 1 no name yet", SaveAll.summary(1, listOf(Plan.NO_NAME)))
    }

    @Test fun nothingToDoIsSaidPlainly() {
        assertEquals("Nothing to save", SaveAll.summary(0, emptyList()))
        assertEquals("Nothing saved: 2 read-only", SaveAll.summary(0, listOf(Plan.READ_ONLY, Plan.READ_ONLY)))
    }

    @Test fun everySkipReasonHasWords() {
        assertEquals("no name yet", SaveAll.reason(Plan.NO_NAME))
        assertEquals("read-only", SaveAll.reason(Plan.READ_ONLY))
        assertEquals("no write access", SaveAll.reason(Plan.UNWRITABLE))
        assertEquals("remote changed", SaveAll.reason(Plan.REMOTE_CHANGED))
    }
}
