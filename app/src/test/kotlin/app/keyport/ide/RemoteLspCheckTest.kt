package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The remote server check has three outcomes and they are not interchangeable: the command ran and found the
 * binary, the command ran and did not find it, or the command never ran at all. Only the second may mention
 * installation.
 */
class RemoteLspCheckTest {
    private val bin = "kotlin-language-server"
    private val install = "curl -sSL https://raw.githubusercontent.com/fwcd/kotlin-language-server/main/install.sh | sh"

    @Test
    fun transportFailureDoesNotNameInstallation() {
        val result = RemoteLspCheck.classify(null, "channel is not opened")

        assertTrue("a null output means the check never ran", result is RemoteCheck.Unreachable)
        val said = RemoteLspCheck.message(bin, install, result)
        assertTrue("says the check could not run: " + said, said.contains("could not run"))
        assertFalse("must not claim the server is missing: " + said, said.contains("is not installed"))
        assertFalse("must not offer an install command: " + said, said.contains("Install it"))
        assertEquals(bin + ": could not reach the server", RemoteLspCheck.state(bin, result))
    }

    @Test
    fun missingBinaryNamesInstallation() {
        val result = RemoteLspCheck.classify("KP_MISSING\n", null)

        assertEquals(RemoteCheck.Missing, result)
        val said = RemoteLspCheck.message(bin, install, result)
        assertTrue("names the missing server: " + said, said.contains("is not installed"))
        assertTrue("offers the install command: " + said, said.contains(install))
        assertEquals(bin + ": not found on the server", RemoteLspCheck.state(bin, result))
    }

    @Test
    fun emptyOutputWithNoExitStatusMeansTheCheckNeverRan() {
        // The channel closed without telling us how the command ended. That is not a run.
        val result = RemoteLspCheck.classify("", null, exitStatus = -1)

        assertTrue("empty output and no exit status is unreachable: " + result, result is RemoteCheck.Unreachable)
        val said = RemoteLspCheck.message(bin, install, result)
        assertFalse("must not offer an install command: " + said, said.contains("Install it"))
        assertFalse("must not claim the server is missing: " + said, said.contains("is not installed"))
    }

    @Test
    fun emptyOutputMeansTheCommandRanAndFoundNothing() {
        // The command completed and printed nothing at all. That is a run, not a transport failure.
        assertEquals(RemoteCheck.Missing, RemoteLspCheck.classify("", null, exitStatus = 0))
        assertEquals(RemoteCheck.Missing, RemoteLspCheck.classify("\n", null, exitStatus = 1))
    }

    @Test
    fun presentSaysNothing() {
        val result = RemoteLspCheck.classify("KP_OK\n", null)

        assertEquals(RemoteCheck.Present, result)
        assertEquals("", RemoteLspCheck.message(bin, install, result))
        assertNull("no status line state when the server is there", RemoteLspCheck.state(bin, result))
        assertEquals("present", RemoteLspCheck.describe(result))
    }

    @Test
    fun unreachableKeepsTheReasonForTheLog() {
        val said = RemoteLspCheck.describe(RemoteCheck.Unreachable("Auth fail"))

        assertTrue("carries the transport reason: " + said, said.contains("Auth fail"))
        assertTrue(said.contains("could not run"))
    }
}
