package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LspServerStateTest {
    @Test fun aRunningServerSaysNothing() {
        assertNull(LspServerState.sentence(LspServerState.State.RUNNING))
    }

    @Test fun aServerThatNeverStartedSaysSo() {
        assertEquals("Python language server did not start", LspServerState.sentence(LspServerState.State.NOT_STARTED))
    }

    @Test fun aServerThatDiedSaysItStopped() {
        assertEquals("Python language server stopped; the next request starts a new one",
            LspServerState.sentence(LspServerState.State.STOPPED))
    }

    @Test fun theTwoFailuresAreNotTheSameSentence() {
        // the collapse this exists to stop: a death reported as "did not start" sends the reader to look for a start
        // failure that already happened, and a start failure reported as a death sends them to wait for a restart that
        // is not coming without asking again
        assertNotEquals(LspServerState.sentence(LspServerState.State.NOT_STARTED),
            LspServerState.sentence(LspServerState.State.STOPPED))
    }

    @Test fun theLanguageNameTravelsWithTheSentence() {
        assertEquals("Kotlin language server stopped; the next request starts a new one",
            LspServerState.sentence(LspServerState.State.STOPPED, "Kotlin"))
    }
}
