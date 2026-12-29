package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The sentence a missing language server gets, and the control that a failed check is not read as a missing server.
 */
class RemoteLangsHintTest {
    @Test fun aMissingServerSaysHowToInstallIt() {
        val s = RemoteLangsHint.missing(isFailure = false, bin = "pyright", install = "pip install pyright", reason = null)
        assertTrue(s, s.contains("not installed on the server"))
        assertTrue(s, s.contains("pip install pyright"))
    }

    /** THE CONTROL: a check that could not run says nothing about whether the server is there. */
    @Test fun aFailedCheckDoesNotSendAnyoneToInstallAnything() {
        val s = RemoteLangsHint.missing(isFailure = true, bin = "pyright", install = "pip install pyright", reason = "remote command timed out after 120s")
        assertFalse("no install instruction: $s", s.contains("pip install"))
        assertFalse("and no claim that it is missing: $s", s.contains("is not installed"))
        assertTrue("names the reason: $s", s.contains("timed out after 120s"))
        assertTrue("and says what it does not mean: $s", s.contains("says nothing about whether it is installed"))
    }

    @Test fun aFailureWithNoReasonStillReadsAsAQuestionThatGotNoAnswer() {
        val s = RemoteLangsHint.missing(isFailure = true, bin = "clangd", install = "apt install clangd", reason = null)
        assertTrue(s, s.contains("no answer"))
        assertFalse(s, s.contains("apt install"))
    }
}
