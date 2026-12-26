package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Autosave after a delay: when a write is owed, and which tab may receive it.
 *
 * What this file proves is the rule and, in [aFileThatChangedDuringTheDelayIsRefusedNotOverwritten], the composition
 * the activity actually runs - the timer says the write is due, and the guard asked with the bytes this tab last saw
 * refuses it. What it does NOT prove is the timer, the toast or the write itself: those are the activity's, and a row on
 * a build is their evidence.
 */
class AutoSaveTest {

    @Test fun noEditOwesNoWrite() {
        assertNull(AutoSave.deadline(null, 1000))
        assertFalse(AutoSave.due(null, 5_000_000L, 1000))
    }

    @Test fun aWriteIsOwedOneDelayAfterTheLastEdit() {
        assertEquals(1_500L, AutoSave.deadline(1_000L, 500))
        assertFalse("one millisecond early is still early", AutoSave.due(1_000L, 1_499L, 500))
        assertTrue("due at exactly the deadline", AutoSave.due(1_000L, 1_500L, 500))
        assertTrue("still due long after it, so a timer that fired late does not skip the write", AutoSave.due(1_000L, 9_999L, 500))
    }

    @Test fun aSecondEditPushesTheDeadlineOut() {
        // A WORD IS ONE WRITE AT THE END OF IT, NOT ONE PER KEY. Both edits are inside the first deadline, and the second
        // one is the one that decides: at 1500 the tab has been quiet for 300 ms only.
        assertFalse(AutoSave.due(1_200L, 1_500L, 500))
        assertTrue(AutoSave.due(1_200L, 1_700L, 500))
    }

    @Test fun onlyAfterDelayHasADelayAndItIsClamped() {
        assertEquals(Settings.DELAY_MIN, AutoSave.delayFor(AutosaveMode.AFTER_DELAY, 1))
        assertEquals(Settings.DELAY_MAX, AutoSave.delayFor(AutosaveMode.AFTER_DELAY, 10_000_000))
        assertEquals(5_000, AutoSave.delayFor(AutosaveMode.AFTER_DELAY, 5_000))
        assertEquals("off saves nothing", 0, AutoSave.delayFor(AutosaveMode.OFF, 5_000))
        assertEquals("a focus change has no delay of its own", 0, AutoSave.delayFor(AutosaveMode.ON_FOCUS_CHANGE, 5_000))
        assertEquals("the deadline is clamped the same way", Settings.DELAY_MIN.toLong(), AutoSave.deadline(0L, 1)!!)
    }

    @Test fun onlyADirtyWritableFileIsWritten() {
        assertTrue(AutoSave.eligible(true, true, true, false))
        assertFalse("a clean tab owes nothing", AutoSave.eligible(false, true, true, false))
        assertFalse("no file behind the tab", AutoSave.eligible(true, false, true, false))
        assertFalse("no write access", AutoSave.eligible(true, true, false, false))
        assertFalse("settings, keybindings and tasks save through their own path", AutoSave.eligible(true, true, true, true))
    }

    @Test fun aFileThatChangedDuringTheDelayIsRefusedNotOverwritten() {
        // THE CASE A DELAYED SAVE MAKES LIKELY: the tab was quiet, someone else wrote the file, the timer fires. The
        // timer's answer is yes - the write is due - and the guard's answer, asked with the bytes this tab last saw, is
        // REFUSE. The two together are what stops autosave from overwriting an edit it never read.
        assertTrue(AutoSave.due(1_000L, 2_000L, 500))
        val tabSaw = ContentHash.of("print(1)\n".toByteArray())
        val onDisk = ContentHash.of("print(2)\n".toByteArray())
        assertEquals(ExternalChange.Verdict.REFUSE, ExternalChange.decide(tabSaw, 9, 1_000L, onDisk, 9, 1_000L))
        // THE CONTROL: the same bytes with a stamp that moved are not a conflict, so a refusal above is about the file's
        // contents and not about the clock.
        assertEquals(ExternalChange.Verdict.SAVE, ExternalChange.decide(tabSaw, 9, 1_000L, tabSaw, 9, 5_000L))
    }
}
