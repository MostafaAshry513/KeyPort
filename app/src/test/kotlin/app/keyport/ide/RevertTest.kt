package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RevertTest {
    @Test fun aWelcomeTabIsNotAFile() {
        assertEquals("the Welcome tab is not a file", Revert.refusal(null, null, false, false, true))
    }

    @Test fun aTabThatWasNeverSavedHasNothingOnDisk() {
        assertEquals("this tab was never saved, so there is no file to go back to", Revert.refusal(null, null, false, false, false))
    }

    @Test fun readOnlyAndUnwritableTabsRefuse() {
        assertEquals("this tab is read-only", Revert.refusal("content://a", null, true, false, false))
        assertEquals("this tab's file could not be written, so the edits it would discard cannot be recovered",
            Revert.refusal("content://a", null, false, true, false))
    }

    @Test fun aSavedTabAndARemoteTabMayBothBeReverted() {
        assertNull(Revert.refusal("content://a", null, false, false, false))
        assertNull(Revert.refusal(null, "/srv/flow.py", false, false, false))
    }

    @Test fun anArmDiesWithTheEditsItWasTakenAgainst() {
        assertTrue(Revert.stillArmed(41, 41))
        assertFalse(Revert.stillArmed(41, 42))
    }

    @Test fun theCaretStaysWhereItWasWhileTheNewTextHoldsIt() {
        assertEquals(3 to 2, Revert.caretAfter(3, 2, 10, 7))
        // exactly at the old end, and still inside the new text
        assertEquals(9 to 4, Revert.caretAfter(9, 4, 10, 4))
    }

    @Test fun theCaretIsPulledInWhenTheFileShrank() {
        // line 40 does not exist in a 2-line file, so the line clamps to the last one - and the column stays, because
        // 3 is inside that line's 5 characters. The same rule as the (9,9) case below: clamp each coordinate to what
        // the new text can hold, do not zero one of them.
        assertEquals(1 to 3, Revert.caretAfter(40, 3, 2, 5))
    }

    @Test fun theCaretIsClampedToTheLastLineWhenThatLineIsShorter() {
        // last line has 4 characters, the caret column was 9
        assertEquals(9 to 4, Revert.caretAfter(9, 9, 10, 4))
    }

    @Test fun aFileThatGrewLeavesTheCaretAlone() {
        assertEquals(2 to 6, Revert.caretAfter(2, 6, 40, 12))
    }

    @Test fun anEmptyTextParksTheCaretAtTheStart() {
        assertEquals(0 to 0, Revert.caretAfter(5, 5, 0, 0))
    }
}
