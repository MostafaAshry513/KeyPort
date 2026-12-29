package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * A git action that failed says why, including when git's refusal carries none of the words the panel used to look for.
 *
 * The named case: `git commit` with nothing staged exits 1 and prints "nothing to commit, working tree clean". None of
 * "fatal", "error:" or "Failed:" is in it, so the user tapped Commit, the command failed, and the panel said nothing at
 * all - which reads exactly like a tap that worked. The exit status is the answer to "did it happen"; git's words are
 * the answer to "why not".
 */
class GitPanelErrorTest {

    /** A git whose every command answers with [reply], and which records the lines it was asked to run. */
    private fun remote(reply: String, seen: MutableList<String> = mutableListOf()) = GitRemote { cmd ->
        seen.add(cmd)
        reply
    }

    private fun failureOf(f: () -> Unit): Throwable {
        try { f() } catch (t: Throwable) { return t }
        fail("the command was reported as a success")
        throw IllegalStateException("unreachable")
    }

    @Test fun aCommitThatChangedNothingSaysWhy() {
        val r = remote("On branch main\nYour branch is up to date with 'origin/main'.\n\nnothing to commit, working tree clean\nKPRC=1")
        val t = failureOf { r.commitStaged("/sdcard/proj", "msg") }
        assertEquals("Failed: nothing to commit, working tree clean", GitPanelError.sentence(t))
    }

    /** The control: the same command with a zero status is a success, and says nothing. */
    @Test fun aCommitThatWorkedSaysNothing() {
        val r = remote("[main abc1234] msg\n 1 file changed\nKPRC=0")
        val out = r.commitStaged("/sdcard/proj", "msg")
        assertTrue("the output is still returned for display: " + out, out.contains("1 file changed"))
    }

    /** Staging is a mutating command too, and fails with the same unremarkable words. */
    @Test fun stagingThatFailedIsAFailure() {
        val r = remote("The following paths are ignored by one of your .gitignore files:\nbuild\nKPRC=1")
        val t = failureOf { r.stage("/sdcard/proj", "build") }
        assertEquals("Failed: build", GitPanelError.sentence(t))
    }

    /** When git has a `fatal:` line, that is the refusal, even when other lines follow it. */
    @Test fun aFatalLineWinsOverTheLastLine() {
        val r = remote("fatal: not a git repository (or any of the parent directories): .git\nhint: something else\nKPRC=128")
        val t = failureOf { r.commit("/sdcard/proj", "msg") }
        assertEquals("Failed: fatal: not a git repository (or any of the parent directories): .git", GitPanelError.sentence(t))
    }

    /**
     * THE THIRD STATE: the shell came back without an exit status, so whether the command ran is not known.
     *
     * It is not a success - nothing was confirmed - and it is not a git failure either, because git never said anything.
     * A command in this state must not arrive as a document titled like the command, which is what "no status" used to
     * become.
     */
    @Test fun aResultWithNoStatusIsUnknownAndNotASuccess() {
        val r = remote("/system/bin/sh: git: not found")
        val t = failureOf { r.unstage("/sdcard/proj", "a.txt") }
        assertTrue("it is the unknown state, not a git failure: " + t, t is GitUnknown)
        assertEquals("Failed: git reset -q HEAD -- 'a.txt' - the shell returned no exit status, so whether it ran is not known",
            GitPanelError.sentence(t))
    }

    /** An empty status is the same state as no status: something came back, and it is not an answer. */
    @Test fun anEmptyStatusIsUnknown() {
        val r = remote("nothing intelligible here\nKPRC=")
        val t = failureOf { r.commitStaged("/sdcard/proj", "m") }
        assertTrue("unknown: " + t, t is GitUnknown)
        assertTrue(GitPanelError.sentence(t).contains("the exit status came back empty"))
    }

    /** The control: a zero status is the one case that is a success, and it says nothing. */
    @Test fun aZeroStatusIsTheOnlySuccess() {
        val r = remote("KPRC=0")
        assertEquals("", r.commitStaged("/sdcard/proj", "m"))
    }

    /** A failure with no words still says something, and an exception that is not git's keeps its own message. */
    @Test fun everyFailureHasASentence() {
        assertEquals("Failed: git commit exited 1", GitPanelError.sentence(GitFailure("commit", "1", "")))
        assertEquals("Failed: boom", GitPanelError.sentence(RuntimeException("boom")))
    }

    /** A read keeps the parse contract: its status marker is stripped from the data a parser reads. */
    @Test fun readsStillStripTheMarker() {
        val r = remote(" M a.txt\u0000?? b.txt\u0000KPRC=0")
        val changes = r.status("/sdcard/proj")
        assertEquals(listOf("a.txt", "b.txt"), changes.map { it.path })
    }

    /** A fake that answers per command, for the questions that are not one command. */
    private fun answering(f: (String) -> String) = GitRemote { cmd -> f(cmd) }

    /** A conflict is a fact about the index, so it is read there and not from git's word for it. */
    @Test fun aConflictIsReadFromTheIndexNotFromTheWord() {
        val unmerged = answering { cmd ->
            if (cmd.contains("ls-files -u")) "100644 1111111111111111111111111111111111111111 1\ta.txt\nKPRC=0" else "KPRC=0"
        }
        assertTrue("unmerged entries are a conflict", unmerged.hasConflicts("/sdcard/proj"))

        // The same failed apply over a clean index is a refusal, whatever git printed.
        val clean = answering { cmd ->
            if (cmd.contains("ls-files -u")) "KPRC=0" else "error: Your local changes would be overwritten\nKPRC=1"
        }
        assertEquals(false, clean.hasConflicts("/sdcard/proj"))
        assertTrue("and the apply itself failed", !clean.stashApply("/sdcard/proj").first)
    }

    /** The control: a successful apply leaves no unmerged entries, and is reported as applied. */
    @Test fun anApplyThatWorkedHasNoConflicts() {
        val r = answering { cmd -> if (cmd.contains("ls-files -u")) "KPRC=0" else "On branch main\nKPRC=0" }
        assertTrue(r.stashApply("/sdcard/proj").first)
        assertEquals(false, r.hasConflicts("/sdcard/proj"))
    }

    /**
     * THE READ SIDE'S THIRD STATE: a status nobody could read is not an empty change list.
     *
     * This is the shape that made a folder with changes in it draw "Clean working tree": the marker was missing, the
     * output was returned as if it were data, and the parser found no entries in it.
     */
    @Test fun aReadWithNoStatusIsUnknownAndNotEmpty() {
        val r = remote("/system/bin/sh: git: not found")
        val t = failureOf { r.status("/sdcard/proj") }
        assertTrue("unknown, not an empty list: " + t, t is GitUnknown)
    }

    /** The same on the two reads that answer with null: null means what git said, not that nobody asked it. */
    @Test fun nullMeansGitAnsweredAndUnknownIsNotNull() {
        val noUpstream = remote("KPRC=128")
        assertEquals("no upstream is git's answer", null, noUpstream.unpushedCount("/sdcard/proj"))
        assertEquals("and the same for ahead/behind", null, noUpstream.aheadBehind("/sdcard/proj"))

        val unreadable = remote("/system/bin/sh: git: not found")
        assertTrue(failureOf { unreadable.unpushedCount("/sdcard/proj") } is GitUnknown)
        assertTrue(failureOf { unreadable.aheadBehind("/sdcard/proj") } is GitUnknown)
        assertTrue(failureOf { unreadable.hasConflicts("/sdcard/proj") } is GitUnknown)
    }

    /** The control: a read that answered is still read. */
    @Test fun aReadThatAnsweredStillAnswers() {
        assertEquals(2, remote("2\nKPRC=0").unpushedCount("/sdcard/proj"))
        assertEquals(1 to 3, remote("1\t3\nKPRC=0").aheadBehind("/sdcard/proj"))
    }
}
