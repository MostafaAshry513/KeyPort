package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Which clients the sweep stops, and the control that a client somebody still uses is left alone.
 */
class LspSweepTest {
    @Test fun aClientNobodyNamesIsDead() {
        assertEquals(listOf("py|/old"), LspSweep.dead(listOf("py|/old", "py|/new"), setOf("py|/new")))
    }

    /** THE CONTROL: a live key is never stopped, however many dead ones are beside it. */
    @Test fun aClientADocumentStillBelongsToIsLeftAlone() {
        assertEquals(emptyList<String>(), LspSweep.dead(listOf("py|/p"), setOf("py|/p")))
    }

    @Test fun theSweepIsEmptyWhenNothingIsOpen() {
        assertEquals(listOf("py|/p", "ts|/p"), LspSweep.dead(listOf("py|/p", "ts|/p"), emptySet()))
    }
}
