package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * The bundled BusyBox applet set: which applets a session gets, and when the install counts as finished.
 *
 * Plain JUnit on purpose. These tests run the shipped x86_64 binary on the build host - a phone runs the arm64 one, same build -
 * so they need no device and no Robolectric, and they measure the bundle that actually ships rather than a copy of a list.
 */
class AppletInstallTest {

    /**
     * The applets a real session needs, named. Every entry is used by something in this repo: the terminal's own startup file and
     * shims (tr, printf, tty), the QA scripts that drive the terminal (echo, sleep, grep, cat, clear, sed, ls, rm, id, wc, tail,
     * kill, pwd, head, mkdir, env, awk, which, mktemp, tee, od, find, touch, sort, seq, date, cut, top), and the work a session is
     * for: reading and editing files, finding text, archives, and the process tools that make a shell usable.
     *
     * Asserted against the bundle, so a future BusyBox build that drops one is a red test rather than a command that quietly falls
     * through to /system/bin, where a different implementation answers.
     */
    private val required = listOf(
        // files and directories
        "ls", "cat", "cp", "mv", "rm", "rmdir", "mkdir", "ln", "touch", "find", "stat", "pwd", "chmod", "chown", "du", "df",
        // reading and editing text
        "grep", "egrep", "sed", "awk", "cut", "tr", "sort", "uniq", "wc", "head", "tail", "nl", "diff", "cmp", "xargs", "tee",
        "printf", "echo", "seq", "rev", "patch", "split", "paste", "expand", "unexpand", "base64", "xxd", "od",
        // archives and transfer
        "tar", "gzip", "gunzip", "unzip", "md5sum", "sha256sum",
        // processes and the system
        "ps", "top", "kill", "killall", "free", "uptime", "uname", "id", "env", "which", "date", "sleep", "clear", "tty", "stty",
        "timeout", "nohup", "watch", "hostname",
        // pagers and the editor a session falls back to
        "vi", "less", "more",
        // the shell itself
        "ash", "sh", "test", "true", "false", "expr",
    )

    private fun bundle() = java.io.File("src/main/jniLibs/x86_64/libbusybox.so")

    /** The bundle copied somewhere executable, or null when this host cannot run it (the caller assumes the test away). */
    private fun runnable(): java.io.File? {
        val src = bundle()
        assertTrue("the shipped busybox is missing", src.exists() && src.length() > 500_000)
        val dir = java.nio.file.Files.createTempDirectory("kp").toFile()
        val bb = java.io.File(dir, "libbusybox.so"); src.copyTo(bb); bb.setExecutable(true)
        val ok = runCatching { ProcessBuilder(bb.path, "--help").start().waitFor() >= 0 }.getOrDefault(false)
        assumeTrue("this host cannot run the bundled busybox", ok)
        return bb
    }

    @Test fun everyAppletASessionNeedsIsInTheBundle() {
        val bb = runnable() ?: return
        // BusyBox picks its applet from argv[0], and a file called libbusybox.so is not an applet name - the same reason the
        // product installs a symlink named busybox before it runs --install. Run the list through that name.
        val named = java.io.File(bb.parentFile, "busybox")
        java.nio.file.Files.createSymbolicLink(named.toPath(), java.nio.file.Paths.get(bb.path))
        val p = ProcessBuilder(named.path, "--list").redirectErrorStream(true).start()
        val out = p.inputStream.readBytes().toString(Charsets.UTF_8); p.waitFor()
        val have = out.lines().map { it.trim() }.filter { it.isNotEmpty() }
        assertTrue("no applet list came back", have.size > 100)
        assertEquals("the bundle no longer carries these applets", emptyList<String>(), required.filter { it !in have })
    }

    /**
     * A half-finished install is not a finished one. The applets are unpacked in the background on the first open, and a process that
     * dies part way leaves the link and the first few applets: against the real bundle that is `busybox` and `clear` with no `ls`,
     * `grep` or `sed`. That directory used to read as ready, so the broken toolset was never repaired for the life of the install.
     */
    @Test fun aPartialAppletInstallIsNotReady() {
        val bb = runnable() ?: return
        val dir = java.io.File(bb.parentFile, "partial").also { it.mkdirs() }
        java.nio.file.Files.createSymbolicLink(java.io.File(dir, "busybox").toPath(), java.nio.file.Paths.get(bb.path))
        java.nio.file.Files.createSymbolicLink(java.io.File(dir, "clear").toPath(), java.nio.file.Paths.get(bb.path))
        assertFalse("busybox and clear alone are a partial install", LocalShell.appletsReady(bb.path, dir))
        val full = java.io.File(bb.parentFile, "full")
        assertTrue("the complete install through the product path is ready", LocalShell.installApplets(bb.path, full) != null && LocalShell.appletsReady(bb.path, full))
    }

    /** A replaced BusyBox unpacks again: the stamp names the binary it was written for, so a new applet set is not inherited. */
    @Test fun aReplacedBusyboxUnpacksAgain() {
        val bb = runnable() ?: return
        val applets = java.io.File(bb.parentFile, "bin")
        assertTrue("the install ran", LocalShell.installApplets(bb.path, applets) != null)
        assertTrue("a complete install is ready", LocalShell.appletsReady(bb.path, applets))
        val other = java.io.File(bb.parentFile, "other").also { it.writeBytes(ByteArray(1024)) }
        assertFalse("a stamp written for another binary does not cover this one", LocalShell.appletsReady(other.path, applets))
    }
}
