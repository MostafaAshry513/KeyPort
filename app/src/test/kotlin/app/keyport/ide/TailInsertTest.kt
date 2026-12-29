package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The two properties that let completion write without a version guard, pinned so removing either fails a test.
 *
 * Neither is about the answer being fresh. They are about the WRITE: where it starts, and how far it may reach. The
 * exposure is one-line-shaped - apply the answer's absolute range instead of a caret-relative one, or drop the tail
 * re-check as an optimisation - and both used to be invisible because they lived inside an Android callback.
 */
class TailInsertTest {

    @Test fun theInsertStartsAtTheCaretMinusThePrefixAndNowhereElse() {
        assertEquals(10, TailInsert.start(column = 12, prefixLength = 2))
        assertEquals(0, TailInsert.start(column = 3, prefixLength = 3))
        // the buffer moved under the answer by ten columns; the start follows the caret, not the answer
        assertEquals(20, TailInsert.start(column = 22, prefixLength = 2))
    }

    @Test fun aTailThatStillMatchesTheLiveLineIsOvertyped() {
        assertEquals(7, TailInsert.end("foo.alpha", column = 6, commit = "alpha", prefixLength = 2, tailEnd = 7))
    }

    @Test fun aTailThatNoLongerMatchesTheLineIsNotDeleted() {
        // the buffer moved between the read and the write: the text at the caret is not the commit's tail any more
        assertEquals(6, TailInsert.end("foo.alqha", column = 6, commit = "alpha", prefixLength = 2, tailEnd = 7))
    }

    @Test fun aTailEndBehindTheCaretReachesNowhere() {
        assertEquals(4, TailInsert.end("abcdef", column = 4, commit = "cdef", prefixLength = 1, tailEnd = 3))
    }

    @Test fun theAnswerCannotReachPastTheLineItIsAppliedTo() {
        assertEquals(2, TailInsert.end("ab", column = 1, commit = "bcdef", prefixLength = 0, tailEnd = 9))
    }
}
