package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE PHONE-LINK BRIDGE'S REFUSAL RULE, including the case that must never become a refusal.
 *
 * A guest with Project access can overwrite a file in the open project (LinkHost.kt:242 -> the bridge at
 * MainActivity.kt:2923). It is refused in exactly two states: the host has that file open and dirty, or the host has it
 * open and the file no longer holds what that tab last read or wrote. Everything else writes, and the link-write line
 * records it.
 *
 * THE TEST THAT MATTERS MOST IS `noTabAndNoBaselineIsNotAConflict`. The bridge reads the open tab's baseline, and a tab
 * that does not exist - or one restored from a store written before the hash existed - has none. A rule that treated a
 * missing baseline as a conflict would refuse every guest write to every file the host had merely opened, and it would
 * look correct in the two refusal tests above. So the "no tab" state is modelled here as null dirty and null hash, and
 * it must come back null: no refusal, no comparison, the write goes ahead.
 *
 * What this cannot see is the wiring - that the Activity reads the file's bytes and passes the tab's own baseline. That
 * is the device row's business; this file pins the decision.
 */
class LinkWriteTest {

    @Test fun aDirtyTabIsRefusedAndBothSidesAreToldWhich() {
        // dirty wins even when the bytes agree: what would be lost is the host's unsaved text, not a difference on disk
        assertEquals(LinkWrite.UNSAVED, LinkWrite.reason(true, "aa", 2, 2, "aa", 2, 2))
        assertTrue("the guest must be told the host has unsaved changes",
            LinkWrite.guestSays(LinkWrite.UNSAVED).contains("unsaved changes"))
        assertTrue("the host must be told the tab has unsaved changes",
            LinkWrite.hostSays(LinkWrite.UNSAVED, "a.py").contains("unsaved changes"))
        assertTrue("the host line names the file", LinkWrite.hostSays(LinkWrite.UNSAVED, "a.py").contains("a.py"))
    }

    @Test fun aFileThatMovedUnderTheTabIsRefused() {
        assertEquals(LinkWrite.CHANGED, LinkWrite.reason(false, "aa", 2, 2, "bb", 2, 2))
        // the size alone is enough: a provider that re-stamps without changing the hash cannot hide a shorter file
        assertEquals(LinkWrite.CHANGED, LinkWrite.reason(false, "aa", 2, 2, "aa", 3, 3))
        // and the file's own length covers what the tab's window does not
        assertEquals(LinkWrite.CHANGED, LinkWrite.reason(false, "aa", 2, 4096, "aa", 2, 8192))
        assertTrue("the guest must be told which of the two it is",
            LinkWrite.guestSays(LinkWrite.CHANGED).contains("changed on disk"))
        assertTrue("the host must be told which of the two it is",
            LinkWrite.hostSays(LinkWrite.CHANGED, "a.py").contains("changed on disk"))
    }

    @Test fun noTabAndNoBaselineIsNotAConflict() {
        // NO TAB HOLDS THE FILE: dirty false, hash null, size 0, length 0. There is nothing of the host's to lose.
        assertNull(LinkWrite.reason(false, null, 0, 0, "bb", 2, 2))
        // the same for a tab whose store predates the hash: opened, clean, no baseline to compare against
        assertNull(LinkWrite.reason(false, null, 0, 0, "bb", 2, 2))
        // a provider that reports no length does not turn a matching hash into a refusal
        assertNull(LinkWrite.reason(false, "aa", 2, 0, "aa", 2, 0))
        // and a matching baseline writes
        assertNull(LinkWrite.reason(false, "aa", 2, 2, "aa", 2, 2))
    }
}
