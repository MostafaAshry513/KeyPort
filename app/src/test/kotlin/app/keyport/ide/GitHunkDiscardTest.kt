package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Discarding one change in a file must leave the other changes alone.
 *
 * A phone editor is where a half-finished file lives: discarding one change has to be a scalpel, because the other
 * change in the same file is usually the work the user wanted to keep.
 */
class GitHunkDiscardTest {

    /** A working tree with two changes far apart, and HEAD without either of them. */
    private class Repo {
        val head = "line 1\nline 2\nline 3\nline 25\n"
        var work = "line 1\nline 2\nline 3 FIRST\nline 25 SECOND\n"

        private val diff = "diff --git a/two.txt b/two.txt\n" +
            "--- a/two.txt\n" +
            "+++ b/two.txt\n" +
            "@@ -3 +3 @@\n" +
            "-line 3\n" +
            "+line 3 FIRST\n" +
            "@@ -25 +25 @@\n" +
            "-line 25\n" +
            "+line 25 SECOND\n"

        /**
         * Answers each command the way the server would, including what it does to the file.
         *
         * THE MARKER IS PART OF THE COMMAND, not of this fake's opinion: GitRemote's read path sends
         * `... 2>/dev/null; echo KPRC=$?` and reads the exit status off the end of the reply, so a fake that answers
         * without it is not answering the line it was sent - it is answering a line nobody sends. That went unnoticed
         * until a read with no status stopped being read as an empty result.
         */
        fun exec(cmd: String): String = (when {
            // today's whole-file discard: the working tree goes back to HEAD, both changes with it
            cmd.contains("checkout HEAD --") -> { work = head; "" }
            cmd.contains("diff --no-color -U0") -> diff
            // a reverse apply of the patch: the patch carries the lines it touches, so the file follows them
            cmd.contains("apply") && cmd.contains("-R") -> {
                if (cmd.contains("line 3 FIRST")) work = work.replace("line 3 FIRST", "line 3")
                if (cmd.contains("line 25 SECOND")) work = work.replace("line 25 SECOND", "line 25")
                ""
            }
            else -> ""
        }) + if (cmd.contains("echo KPRC=")) "\nKPRC=0" else ""
    }

    @Test fun discardingTheFirstChangeLeavesTheSecondOneInTheFile() {
        val repo = Repo()
        GitRemote { repo.exec(it) }.discardHunks("/home/qa/r11a", "two.txt", setOf(0))
        assertFalse("the discarded change is gone", repo.work.contains("line 3 FIRST"))
        assertTrue("the change the user kept is still in the file", repo.work.contains("line 25 SECOND"))
    }

    @Test fun theFirstPressOnlyAsksAndTheSecondOneDiscards() {
        val gate = DiscardGate()
        assertFalse("the first press must not destroy anything", gate.press(7))
        assertEquals("and it says what the next press would do", "D again discards this hunk", gate.prompt(7))
        assertTrue("the second press on the same block discards", gate.press(7))
    }

    @Test fun movingToAnotherBlockBeforePressingAgainDoesNotDiscard() {
        val gate = DiscardGate()
        assertFalse(gate.press(7))
        assertFalse("a press on a different block only arms that block", gate.press(9))
        assertEquals("so the block under the view is the one that would go", "D again discards this hunk", gate.prompt(9))
    }
}
