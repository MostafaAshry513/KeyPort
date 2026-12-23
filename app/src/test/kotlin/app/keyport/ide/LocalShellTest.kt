package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalShellTest {
    // python3 IS A THIRD VERB ON THE TOKEN CHANNEL, not a binary: Chaquopy ships no interpreter to exec, so the shell
    // function hands the path to the app. Both halves are checked here - the function refuses what it cannot honour, and
    // the parser accepts only a path.
    @Test fun theShellHandsPythonToTheAppOnTheSameChannel() {
        val t = "abc123"
        val rc = LocalShell.rc(true, t)
        assertTrue("python3 is defined", rc.contains("python3() {"))
        assertTrue("and refuses a pipe rather than dropping it", rc.contains("pipes, redirects and background are not supported"))
        assertTrue("and lets the version query through", rc.contains("pyv"))
        assertTrue("and refuses a pipe or a redirect before sending anything", rc.contains("[ -t 1 ]"))
        assertTrue("and says it on the terminal, which a redirect cannot swallow", rc.contains("KP_TTY=$(tty"))
        assertTrue("with stderr when the shell has no terminal device", rc.contains("kp_say()"))
        assertTrue("and refuses a path it cannot carry instead of shortening it",
                   rc.contains("the path has a character this terminal cannot hand to the runner yet"))
        assertEquals("a plain file is accepted", "py flow.py", LocalShell.shimCommand("KP:$t:1:py:flow.py", t))
        assertEquals("and a path with directories",
                     "py /sdcard/Documents/flow.py", LocalShell.shimCommand("KP:$t:2:py:/sdcard/Documents/flow.py", t))
        assertEquals("the version verb", "pyv", LocalShell.shimCommand("KP:$t:3:pyv:", t))
        assertEquals("a wrong token is refused", null, LocalShell.shimCommand("KP:zzz:1:py:flow.py", t))
        assertEquals("a flag is not a path", null, LocalShell.shimCommand("KP:$t:4:py:-c", t))
    }

    // A PATH DIRECTORY THE APP CANNOT SEARCH IS NOT A MISSING COMMAND. /system/xbin is root:shell on the images, so the
    // shell reported "Permission denied" for every command that was not there and the user was sent looking for a
    // permission that does not exist. Both directions: an unsearchable directory is absent, a searchable one is present.
    @Test fun aPathDirectoryTheAppCannotSearchIsNotOnTheLine() {
        val p = LocalShell.env(LocalShell.SYSTEM_SH, "/h", "/h/rc", null, { it != "/system/xbin" })
            .single { it.startsWith("PATH=") }
        assertTrue("the unsearchable directory is gone", !p.contains("/system/xbin"))
        assertTrue("and the searchable one stays", p.contains("/system/bin"))
    }

    @Test fun andOneTheAppCanSearchIsOnTheLine() {
        val p = LocalShell.env(LocalShell.SYSTEM_SH, "/h", "/h/rc", null, { it == "/system/xbin" })
            .single { it.startsWith("PATH=") }
        assertEquals("PATH=/system/xbin", p)
    }

    @Test fun usesTermuxBashOnlyWhenExecutable() {
        assertEquals(LocalShell.TERMUX_BASH, LocalShell.pickShell({ it == LocalShell.TERMUX_BASH }))
        assertEquals(LocalShell.SYSTEM_SH, LocalShell.pickShell({ false }))
    }

    /** Every directory searchable, so a host run sees the same PATH an Android run would with the permissions to match. */
    private val allDirs = { _: String -> true }

    @Test fun envHasTermHomePathAndRc() {
        val e = LocalShell.env(LocalShell.SYSTEM_SH, "/data/app/home", "/data/app/home/shrc", null, allDirs).toList()
        assertTrue(e.contains("TERM=xterm-256color")); assertTrue(e.contains("HOME=/data/app/home"))
        assertTrue(e.contains("ENV=/data/app/home/shrc"))
        assertTrue(e.single { it.startsWith("PATH=") }.contains("/system/bin"))
        val tb = LocalShell.env(LocalShell.TERMUX_BASH, "/h", "/h/rc", null, allDirs).single { it.startsWith("PATH=") }
        assertTrue(tb.startsWith("PATH=/data/data/com.termux/files/usr/bin:"))
    }

    @Test fun argsPerShell() {
        assertEquals(listOf("sh"), LocalShell.args(LocalShell.SYSTEM_SH, "/rc").toList())
        assertEquals(listOf("bash", "--rcfile", "/rc"), LocalShell.args(LocalShell.TERMUX_BASH, "/rc").toList())
    }

    @Test fun rcSetsAPrompt() { assertTrue(LocalShell.rc().startsWith("PS1=")) }

    @Test fun touchScrollKeepsTheRemainder() {
        val s = TouchScroll(20f)
        assertEquals(0, s.rows(8f)); assertEquals(0, s.rows(8f))
        assertEquals(1, s.rows(8f))            // 24px total
        assertEquals(-2, s.rows(-48f))         // 4px left + (-48) = -44 -> -2 rows
    }

    @Test fun bundledFontIsInTheAssets() {
        val f = java.io.File("src/main/assets/fonts/JetBrainsMono-Regular.ttf")
        assertTrue("font file ${f.absolutePath}", f.exists() && f.length() > 100_000)
    }

    @Test fun sshAndKeyShimsNeedTheSessionToken() {
        val t = "abc123"
        assertEquals("ssh qa@host:22", LocalShell.shimCommand("KP:abc123:4:ssh:qa@host:22", t))
        assertEquals("ssh", LocalShell.shimCommand("KP:abc123:1:ssh:", t))
        assertEquals("key", LocalShell.shimCommand("KP:abc123:2:key:", t))
        assertEquals(null, LocalShell.shimCommand("KP:wrong:4:ssh:evil@x", t))      // a title from untrusted output
        assertEquals(null, LocalShell.shimCommand("KPSSH evil@x", t))
        assertEquals(null, LocalShell.shimCommand("KP:abc123:4:ssh:-oProxyCommand=x", t))
        assertEquals(null, LocalShell.shimCommand("KP:abc123:4:ssh:a b", t))
        assertEquals(null, LocalShell.shimCommand("KP:abc123:4:key:extra", t))
        assertEquals(null, LocalShell.shimCommand("KP::1:key:", ""))
        assertEquals(null, LocalShell.shimCommand("vim notes.txt", t))
        assertEquals(null, LocalShell.shimCommand(null, t))
        val rc = LocalShell.rc(true, t)
        assertTrue(rc.contains("ssh() {") && rc.contains("key() {") && rc.contains("KP:abc123:"))
        assertTrue(!LocalShell.rc(false, t).contains("ssh() {"))
    }
}
