package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * A folder of files can become a repository, and the panel can tell before and after.
 *
 * This is the one git action the app could not do at all: every other command assumes a repository exists, so a project
 * that lived only on the phone had no way to start being versioned. Runs the real git, the way GitStageBlameTest does.
 */
class GitInitTest {

    private val dir: File = Files.createTempDirectory("kpinit").toFile()

    @After fun clean() { dir.deleteRecursively() }

    /** The real git, run through a real shell, so the marker contract is the one production uses. */
    private fun realGit(): GitRemote {
        assumeTrue("git must be on PATH for this test", hasGit())
        return GitRemote { cmd ->
            val p = ProcessBuilder("/bin/sh", "-c", cmd).start()
            val out = StringBuilder()
            val drain = Thread { p.errorStream.bufferedReader().forEachLine { out.appendLine(it) } }.apply { isDaemon = true; start() }
            p.inputStream.bufferedReader().forEachLine { out.appendLine(it) }
            p.waitFor()
            drain.join(1000)
            out.toString()
        }
    }

    private fun hasGit(): Boolean = try {
        ProcessBuilder("/bin/sh", "-c", "git --version").start().waitFor() == 0
    } catch (t: Throwable) { false }

    @Test fun aPlainFolderIsNotARepositoryAndBecomesOne() {
        val git = realGit()
        File(dir, "a.txt").writeText("hello\n")
        assertFalse("a folder of files is not a repo", git.isRepo(dir.path))

        git.init(dir.path)

        assertTrue("init made it one", git.isRepo(dir.path))
        assertTrue("and wrote exactly one thing: .git", File(dir, ".git").isDirectory)
        assertTrue("the file that was there is untouched", File(dir, "a.txt").readText() == "hello\n")
    }

    /** The control: running it again in a repository git already made is allowed, and changes nothing about the answer. */
    @Test fun initialisingTwiceIsAllowed() {
        val git = realGit()
        git.init(dir.path)
        git.init(dir.path)
        assertTrue(git.isRepo(dir.path))
    }

    /** A status read before the repository exists is a refusal, not an empty change list. */
    @Test fun statusBeforeInitIsARefusal() {
        val git = realGit()
        val t = try { git.status(dir.path); null } catch (e: Throwable) { e }
        assertTrue("a folder that is not a repo refuses the read: " + t, t is GitFailure)
    }
}
