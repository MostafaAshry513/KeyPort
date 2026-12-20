package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Run on a LOCAL file. The mapping is the whole decision, so it is tested here rather than through the Activity:
 * a shell script runs on the shell the app ships, and every other extension says which interpreter the device does
 * not have instead of emitting a command that would fail with "not found".
 *
 * The remote runner is pinned in the same class, in the same test file, because the tempting "fix" here is to make
 * localRunner look like runner - and runner says bash, which this app does not ship.
 */
class TasksLocalRunnerTest {

    @Test fun aShellScriptRunsOnTheShellTheAppShips() {
        assertEquals("sh '/data/user/0/app.keyport.ide/files/run/a.sh'", Tasks.localRunner("/data/user/0/app.keyport.ide/files/run/a.sh"))
        assertEquals("sh '/tmp/b.bash'", Tasks.localRunner("/tmp/b.bash"))
        // uppercase extension: the mapping lowercases before it decides
        assertEquals("sh '/tmp/C.SH'", Tasks.localRunner("/tmp/C.SH"))
    }

    @Test fun aPathWithAQuoteIsQuotedSoTheShellSeesOneWord() {
        assertEquals("sh '/tmp/it'\\''s.sh'", Tasks.localRunner("/tmp/it's.sh"))
    }

    @Test fun theRemoteRunnerStillNamesBashAndTheLocalOneDoesNot() {
        // Pinned together: runner() is written for the server, where bash may exist. If localRunner ever starts
        // agreeing with it, the local run names an interpreter the bundle does not carry.
        assertEquals("bash '/srv/a.sh'", Tasks.runner("/srv/a.sh"))
        assertTrue(Tasks.localRunner("/srv/a.sh")!!.startsWith("sh "))
    }

    @Test fun anInterpreterTheDeviceLacksIsNamedRatherThanCommanded() {
        for ((path, needs) in listOf("/x/a.py" to "python3", "/x/a.js" to "node", "/x/a.ts" to "npx", "/x/a.go" to "go", "/x/a.rb" to "ruby", "/x/a.php" to "php", "/x/a.lua" to "lua")) {
            assertNull("$path has no local runner", Tasks.localRunner(path))
            assertTrue("$path must name $needs", Tasks.localRunnerWhy(path).contains(needs))
        }
    }

    @Test fun anUnknownExtensionSaysOnlyShellScriptsRunHere() {
        assertNull(Tasks.localRunner("/x/a.txt"))
        assertTrue(Tasks.localRunnerWhy("/x/a.txt").contains("only shell scripts"))
    }
}
