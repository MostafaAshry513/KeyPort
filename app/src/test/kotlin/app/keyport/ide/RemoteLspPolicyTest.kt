package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The two failure windows, and the control that the durable one did not move.
 */
class RemoteLspPolicyTest {
    /** A check that answered "not installed" is a fact with a long life: the full minute, unchanged. */
    @Test fun aMissingBinaryKeepsTheMinute() {
        assertEquals(60_000L, RemoteLspPolicy.lockMs(checkThrew = false))
    }

    /** A check that threw is a moment, not a fact: five seconds, so a flaky network cannot keep completion off. */
    @Test fun aCheckThatThrewIsShort() {
        assertEquals(5_000L, RemoteLspPolicy.lockMs(checkThrew = true))
        assertTrue("and shorter than the durable one", RemoteLspPolicy.lockMs(true) < RemoteLspPolicy.lockMs(false))
    }

    @Test fun bothWindowsCanBeGivenFromOutside() {
        assertEquals(1_000L, RemoteLspPolicy.lockMs(checkThrew = true, durableMs = 10_000, transientMs = 1_000))
        assertEquals(10_000L, RemoteLspPolicy.lockMs(checkThrew = false, durableMs = 10_000, transientMs = 1_000))
    }
}
