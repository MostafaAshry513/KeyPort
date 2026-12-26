package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The server-copy guard: may an upload replace what is on the server?
 *
 * What this file proves is the decision, and in [aDelayedSaveOfAServerFileThatChangedWhileItWaitedIsRefused] the
 * composition the activity runs - the timer says the write is due and the guard refuses it. What it does NOT prove is
 * the upload, the status line or the SFTP round trip: those are the activity's, and a row on a build is their evidence.
 */
class RemoteGuardTest {

    private fun v(recorded: Long, current: Long, armed: Boolean = false, strict: Boolean = true) =
        RemoteGuard.decide(recorded, current, armed, strict)

    @Test fun theSameStampIsNotAConflict() {
        assertEquals(RemoteGuard.Verdict.SAVE, v(5, 5))
        assertEquals(RemoteGuard.Verdict.SAVE, v(5, 5, strict = false))
    }

    @Test fun aDifferentStampIsAConflict() {
        assertEquals(RemoteGuard.Verdict.REFUSE, v(5, 6))
        assertEquals(RemoteGuard.Verdict.REFUSE, v(5, 6, strict = false))
    }

    @Test fun theHandRefusesOnceOnAnUnknownStampAndStillWritesWhenNeitherSideIsKnown() {
        // the explicit path's behaviour before this file existed, kept byte for byte: one side unknown refuses, both
        // sides unknown writes (a provider that cannot stamp is not evidence that the file changed)
        assertEquals(RemoteGuard.Verdict.REFUSE, v(5, 0, strict = false))
        assertEquals(RemoteGuard.Verdict.REFUSE, v(0, 5, strict = false))
        assertEquals(RemoteGuard.Verdict.SAVE, v(0, 0, strict = false))
    }

    @Test fun aDelayedSaveRefusesEveryUnknownStamp() {
        // THE WIDER ANSWER, AND THE ONLY PLACE AUTOSAVE IS STRICTER THAN THE HAND: a timer cannot be told to overwrite
        // and nobody is watching, so "cannot tell" is a refusal rather than a write.
        assertEquals(RemoteGuard.Verdict.UNVOUCHED, v(5, 0))
        assertEquals(RemoteGuard.Verdict.UNVOUCHED, v(0, 5))
        assertEquals(RemoteGuard.Verdict.UNVOUCHED, v(0, 0))
    }

    @Test fun theArmedOverwriteWinsInEveryState() {
        for (recorded in longArrayOf(0L, 5L)) for (current in longArrayOf(0L, 5L, 6L)) for (strict in booleanArrayOf(true, false)) {
            assertEquals("recorded=$recorded current=$current strict=$strict", RemoteGuard.Verdict.SAVE, v(recorded, current, armed = true, strict = strict))
        }
    }

    @Test fun aDelayedSaveOfAServerFileThatChangedWhileItWaitedIsRefused() {
        // THE CASE THE DELAY MAKES LIKELY: the tab went quiet, someone else wrote the file on the server, the timer
        // fires. The timer's answer is yes and the guard's answer is refuse - the two together are what stops an
        // autosave from overwriting a copy it never read.
        assertTrue(AutoSave.due(1_000L, 2_000L, 500))
        assertEquals(RemoteGuard.Verdict.REFUSE, v(1_000L, 2_000L))
        // CONTROL: the same stamp with the file untouched is a save, so the refusal above is about the server's copy
        // and not about a timer that refuses everything.
        assertEquals(RemoteGuard.Verdict.SAVE, v(1_000L, 1_000L))
    }
}
