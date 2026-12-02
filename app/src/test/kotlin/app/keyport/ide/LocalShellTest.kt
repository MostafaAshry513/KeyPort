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

    @Test fun sshAndKeyShimsMapToTerminalCommands() {
        assertEquals("ssh qa@host:22", LocalShell.shimCommand("KPSSH qa@host:22"))
        assertEquals("ssh", LocalShell.shimCommand("KPSSH"))
        assertEquals("key", LocalShell.shimCommand("KPKEY"))
        assertEquals(null, LocalShell.shimCommand("vim notes.txt"))
        assertEquals(null, LocalShell.shimCommand(null))
        val rc = LocalShell.rc(true)
        assertTrue(rc.contains("ssh() {") && rc.contains("key() {") && rc.contains("\\033]2;KPSSH"))
        assertTrue(!LocalShell.rc(false).contains("ssh() {"))
    }
}
