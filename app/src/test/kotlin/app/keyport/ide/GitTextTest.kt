package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The two places where a git session's stderr decided what the app told the user.
 *
 * Both are written against the answer the user gets - the repository root, and the word the footer shows - not
 * against the shape of the string, because a test that only proves stderr is absent passes on a build where the
 * footer says nothing at all.
 */
class GitTextTest {

    private val warning = "warning: unable to access '/home/runner/.config/git/ignore': Permission denied"
    private val root = "/home/qa/r11a"

    /** The SSH side: git writes its warnings to stderr, and only a session that folds them in lets them reach a reader. */
    private fun session(cmd: String, stdout: String, stderr: String, code: Int = 0): String = when {
        cmd.contains("2>&1") -> (if (stderr.isEmpty()) "" else stderr + "\n") + stdout
        cmd.contains("2>/dev/null") -> stdout + "KPRC=$code"
        else -> stdout
    }

    private fun diff() = "diff --git a/two.txt b/two.txt\n" +
        "--- a/two.txt\n" +
        "+++ b/two.txt\n" +
        "@@ -3 +3 @@\n" +
        "-line 3\n" +
        "+line 3 FIRST\n"

    /**
     * A remote whose apply step is answered by the session itself, so the answer depends on the command GitRemote
     * actually issued: with `2>&1` the warning is folded in, with `2>/dev/null` and a marker it is not. A fake that
     * returns a canned string for "any apply" cannot tell the two apart and would pass on the broken tree.
     */
    private fun remote(applyOut: String = "", applyErr: String = "", code: Int = 0) = GitRemote { cmd ->
        when {
            cmd.contains("diff --no-color -U0") -> diff()
            cmd.contains("apply --cached") -> session(cmd, applyOut, applyErr, code)
            else -> ""
        }
    }

    @Test fun theAppSaidNotInAGitRepoWhileInsideOneBecauseGitPrintedAWarningInFrontOfTheToplevel() {
        val out = session(toplevelCommand(root), "$root\n", warning)
        assertEquals("the repository root git reported, not git's warning and not nothing", root, repoRootOf(out))
    }

    @Test fun aDirectoryThatIsNotARepoStillReportsNoRoot() {
        val out = session(toplevelCommand("/tmp"), "", "fatal: not a git repository (or any of the parent directories): .git", 128)
        assertNull("a directory that is not a repo has no root", repoRootOf(out))
    }

    @Test fun theFooterSaidGitsWarningInsteadOfTheStagedConfirmationWhenTheStageSucceeded() {
        val said = remote(applyErr = warning).stageHunks(root, "two.txt", setOf(0))
        assertEquals("the word the footer shows after a stage that worked", "staged", applyResultMessage("stage", said))
    }

    @Test fun aRefusedApplyStillShowsGitsOwnWords() {
        val said = try {
            remote(applyOut = "error: patch does not apply\n", code = 1).stageHunks(root, "two.txt", setOf(0))
        } catch (e: Throwable) { e.message ?: "failed" }
        assertEquals("git's refusal reaches the footer", "error: patch does not apply", applyResultMessage("stage", said))
    }
}
