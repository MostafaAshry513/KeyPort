package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * A repository created here can be pointed at a server, which is what makes the init worth having.
 *
 * The named case: `git init` on a phone makes a repository with no remote, and the app could read a remote and not write
 * one - so push was impossible on a repository that started here.
 */
class GitRemoteCmdTest {

    private val root: File = Files.createTempDirectory("kpremote").toFile()
    private val work = File(root, "work")

    @After fun clean() { root.deleteRecursively() }

    private fun hasGit(): Boolean = try {
        ProcessBuilder("/bin/sh", "-c", "git --version").start().waitFor() == 0
    } catch (t: Throwable) { false }

    private fun sh(cmd: String): String {
        val p = ProcessBuilder("/bin/sh", "-c", cmd).start()
        val out = StringBuilder()
        val drain = Thread { p.errorStream.bufferedReader().forEachLine { out.appendLine(it) } }.apply { isDaemon = true; start() }
        p.inputStream.bufferedReader().forEachLine { out.appendLine(it) }
        p.waitFor(); drain.join(1000)
        return out.toString()
    }

    private fun git() = GitRemote { sh(it) }

    private fun repo(): GitRemote {
        assumeTrue("git must be on PATH for this test", hasGit())
        sh("git init -q -b main '${work.path}'")
        return git()
    }

    /** The whole loop a user runs: nothing, then a remote, then a different one, then nothing again. */
    @Test fun aFreshRepositoryGainsItsOrigin() {
        val git = repo()
        assertTrue("a new repository has no remote at all", git.remotes(work.path).isEmpty())

        git.addRemote(work.path, "origin", "https://github.com/me/proj.git")
        assertEquals(listOf("origin" to "https://github.com/me/proj.git"), git.remotes(work.path))
        assertEquals("and the rest of the panel reads it as the upstream", "https://github.com/me/proj.git", git.remoteUrl(work.path))

        git.setRemoteUrl(work.path, "origin", "https://github.com/me/other.git")
        assertEquals(listOf("origin" to "https://github.com/me/other.git"), git.remotes(work.path))

        git.removeRemote(work.path, "origin")
        assertTrue("removed means gone", git.remotes(work.path).isEmpty())
        assertEquals("and nothing to push to", null, git.remoteUrl(work.path))
    }

    /** Adding the same name twice is git's refusal, with git's words - not a second remote quietly replacing the first. */
    @Test fun aSecondAddOfTheSameNameIsAFailure() {
        val git = repo()
        git.addRemote(work.path, "origin", "https://github.com/me/proj.git")
        val t = try { git.addRemote(work.path, "origin", "https://github.com/me/other.git"); null } catch (e: Throwable) { e }
        assertTrue("it is a failure: " + t, t is GitFailure)
        assertTrue("with git's words: " + GitPanelError.sentence(t!!), GitPanelError.sentence(t).contains("already exists"))
        assertEquals("and the first URL is untouched", "https://github.com/me/proj.git", git.remoteUrl(work.path))
    }

    /** A URL that is not a URL is refused before anything is written. */
    @Test fun onlyUrlsAndPathsAreAccepted() {
        assertTrue(GitRemote.looksLikeGitUrl("https://github.com/me/proj.git"))
        assertTrue(GitRemote.looksLikeGitUrl("ssh://git@github.com/me/proj.git"))
        assertTrue(GitRemote.looksLikeGitUrl("git@github.com:me/proj.git"))
        assertTrue("a path on this device is a real remote", GitRemote.looksLikeGitUrl("/sdcard/projects/proj"))
        assertTrue(GitRemote.looksLikeGitUrl("file:///sdcard/projects/proj"))
        assertFalse("a bare host reads as a local path to git and fails on it", GitRemote.looksLikeGitUrl("github.com/me/proj"))
        assertFalse(GitRemote.looksLikeGitUrl(""))
        assertFalse("a URL with a space in it", GitRemote.looksLikeGitUrl("https://github.com/me/my proj.git"))
    }

    /** A remote name has to be one path component, and the rule is checked here so the panel can refuse early. */
    @Test fun remoteNamesAreOneComponent() {
        assertTrue(GitRemote.validRemoteName("origin"))
        assertTrue(GitRemote.validRemoteName("upstream-2"))
        assertTrue(GitRemote.validRemoteName("my.remote"))
        assertFalse("empty", GitRemote.validRemoteName(""))
        assertFalse("a space", GitRemote.validRemoteName("my remote"))
        assertFalse("a slash", GitRemote.validRemoteName("a/b"))
        assertFalse("a leading dot", GitRemote.validRemoteName(".hidden"))
        assertFalse("a lock file name", GitRemote.validRemoteName("origin.lock"))
    }
}
