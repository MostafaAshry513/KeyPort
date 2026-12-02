package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalShellTest {
    @Test fun usesTermuxBashOnlyWhenExecutable() {
        assertEquals(LocalShell.TERMUX_BASH, LocalShell.pickShell({ it == LocalShell.TERMUX_BASH }))
        assertEquals(LocalShell.SYSTEM_SH, LocalShell.pickShell({ false }))
    }

    @Test fun envHasTermHomePathAndRc() {
        val e = LocalShell.env(LocalShell.SYSTEM_SH, "/data/app/home", "/data/app/home/shrc").toList()
        assertTrue(e.contains("TERM=xterm-256color")); assertTrue(e.contains("HOME=/data/app/home"))
        assertTrue(e.contains("ENV=/data/app/home/shrc"))
        assertTrue(e.single { it.startsWith("PATH=") }.contains("/system/bin"))
        val tb = LocalShell.env(LocalShell.TERMUX_BASH, "/h", "/h/rc").single { it.startsWith("PATH=") }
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
