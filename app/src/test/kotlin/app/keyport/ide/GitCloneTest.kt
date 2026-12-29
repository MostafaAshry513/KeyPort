package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * A repository that lives somewhere else can be copied onto this device, and a refused clone says why.
 *
 * The named case for the name: the panel tells the user which folder will appear before anything is written, so the name
 * it predicts has to be the name git creates - for both shapes a URL comes in.
 */
class GitCloneTest {

    private val root: File = Files.createTempDirectory("kpclone").toFile()
    private val source = File(root, "source")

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

    /** The name the panel promises, for the shapes a repository URL is written in. */
    @Test fun thePredictedFolderIsTheOneGitMakes() {
        assertEquals("proj", GitRemote.cloneDirName("https://github.com/me/proj.git"))
        assertEquals("proj", GitRemote.cloneDirName("https://github.com/me/proj"))
        assertEquals("proj", GitRemote.cloneDirName("https://github.com/me/proj/"))
        assertEquals("proj", GitRemote.cloneDirName("git@github.com:me/proj.git"))
        assertEquals("proj", GitRemote.cloneDirName("  https://github.com/me/proj.git  "))
    }

    /** And the prediction holds against git itself: the directory git creates is the one that was named. */
    @Test fun cloningCreatesTheNamedFolder() {
        assumeTrue("git must be on PATH for this test", hasGit())
        sh("git init -q -b main '${source.path}'")
        sh("git -C '${source.path}' config user.name t")
        sh("git -C '${source.path}' config user.email t@e")
        File(source, "a.txt").writeText("hello\n")
        sh("git -C '${source.path}' add a.txt")
        sh("git -C '${source.path}' commit -q -m first")

        val into = File(root, "into"); into.mkdirs()
        val url = source.path
        val predicted = GitRemote.cloneDirName(url)

        git().clone(url, into.path)

        val made = File(into, predicted)
        assertTrue("the folder that was predicted is the folder that exists: " + predicted, made.isDirectory)
        assertEquals("with the repository in it", "hello\n", File(made, "a.txt").readText())
        assertTrue("and it is a repository", git().isRepo(made.path))
    }

    /** A refused clone is a failure with git's words, not an empty result. */
    @Test fun aRefusedCloneIsAFailure() {
        assumeTrue("git must be on PATH for this test", hasGit())
        val into = File(root, "into2"); into.mkdirs()
        val t = try { git().clone(File(root, "does-not-exist").path, into.path); null } catch (e: Throwable) { e }
        assertTrue("a clone of nothing is a failure: " + t, t is GitFailure)
        assertTrue("with git's words: " + GitPanelError.sentence(t!!), GitPanelError.sentence(t).isNotBlank())
    }
}
