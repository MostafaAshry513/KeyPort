package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * THE TRAP THAT MADE THE BREAKPOINT COUNT WRONG, pinned so nobody walks into it twice.
 *
 * `Pdb.command` appends " -c continue" after the breakpoints when there is at least one, so counting " -c " in the
 * command gives breakpoints + 1 - and zero when there are none, which is why the wrong field looked right in the one
 * reading where it was zero. `debug.pdb start` reported bps=2 for a single breakpoint on the device, and the row that
 * read it had no way to tell a broken count from a stale set.
 *
 * The start line now takes the breakpoint set's own size and never parses the command. This test pins the reason: the
 * command is a rendering of the set, not the set.
 */
class PdbCommandTest {

    private fun dashCs(cmd: String) = Regex(" -c ").findAll(cmd).count()

    @Test fun theCommandCarriesOneMoreDashCThanThereAreBreakpoints() {
        assertEquals("no breakpoints, no -c at all", 0, dashCs(Pdb.command("t.py", emptyList())))
        assertEquals("one breakpoint plus the continue", 2, dashCs(Pdb.command("t.py", listOf(2))))
        assertEquals("two breakpoints plus the continue", 3, dashCs(Pdb.command("t.py", listOf(0, 4))))
    }

    @Test fun theCommandStillSetsEachBreakpointByItsOneBasedLine() {
        // 0-based in the set, 1-based on the command line: the same conversion the gutter mark and the toast use
        assertEquals(true, Pdb.command("t.py", listOf(2)).contains("b t.py:3"))
        assertEquals(true, Pdb.command("t.py", listOf(0)).contains("b t.py:1"))
    }
}
