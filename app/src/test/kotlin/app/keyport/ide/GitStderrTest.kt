package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * git's stderr is not data.
 *
 * The app runs git over SSH with `2>&1`, so one warning - "unable to access .../.config/git/ignore", "LF will be
 * replaced by CRLF", a `hint:` - lands in front of the output a parser reads, and stderr comes first. The status
 * parser then reads its two-character status code and its file path out of the warning: the git panel showed a row
 * labelled with git's own warning text, said "Enter unstages the file" about a file that was not staged, and
 * Ctrl+Enter on that row toasted "Not in a git repo" instead of opening the file's hunks. The blame parser takes
 * the first line as its header, so a warning in front of it returns null and the blame panel just disappears.
 *
 * [shell] models the SSH side: with `2>&1` stderr is folded in front of stdout exactly as the real session prints
 * it, and a parsed command gets its exit status back on the marker it asks for.
 */
class GitStderrTest {

    private val warning = "warning: unable to access '/home/runner/.config/git/ignore': Permission denied\n"

    private fun shell(stdout: String, stderr: String = "", exit: Int = 0): (String) -> String = { cmd ->
        val body = if (cmd.contains("2>&1")) stderr + stdout else stdout
        if (cmd.contains("KPRC=")) body + "KPRC=$exit" else body
    }

    @Test fun aWarningBeforeTheStatusIsNotTheStatusCode() {
        val ch = GitRemote(shell(" M two.txt\u0000", warning + warning)).status("/home/qa/r11a")
        assertEquals("one entry", 1, ch.size)
        assertEquals("the path is the file, not the rest of the warning", "two.txt", ch[0].path)
        assertEquals("the code is the porcelain code", " M", ch[0].code)
        assertFalse("a modified file is not staged", ch[0].isStaged)
    }

    @Test fun aStatusStreamThatIsNotEntriesIsNotShownAsFiles() {
        val ch = GitRemote(shell("fatal: not a git repository (or any of the parent directories): .git\n")).status("/tmp")
        assertEquals("git's own words are not file entries", 0, ch.size)
    }

    @Test fun aWarningBeforeBlameDoesNotHideTheBlame() {
        val blame = "0123456789abcdef0123456789abcdef01234567 1 1 1\n" +
            "author Mostafa Ashry\nauthor-time 1700000000\nsummary base\n"
        val b = GitRemote(shell(blame, warning)).blameLine("/home/qa/r11a", "two.txt", 1)
        assertNotNull("blame is not hidden by a warning in front of it", b)
        assertEquals("Mostafa Ashry", b!!.author)
    }

    @Test fun aLineThatIsNotAnEntryIsReportedNotDroppedInSilence() {
        val seen = ArrayList<String>()
        val ch = GitRemote.parseStatus("fatal: not a git repository (or any of the parent directories): .git\n") { seen.addAll(it) }
        assertEquals("no entries", 0, ch.size)
        assertEquals("the line git printed is reported once", 1, seen.size)
        assertTrue("and it is git's own line", seen[0].startsWith("fatal:"))
    }

    @Test fun aFailedCommandIsReportedNotReadAsAnEmptyTree() {
        val g = GitRemote(shell("", "fatal: not a git repository\n", exit = 128))
        var threw = false
        try { g.status("/tmp") } catch (e: IllegalStateException) { threw = true }
        assertTrue("a non-zero git status must not look like a clean tree", threw)
    }
}
