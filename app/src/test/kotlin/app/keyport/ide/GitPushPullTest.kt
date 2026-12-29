package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Push and pull say whether they happened, including when the server refuses.
 *
 * The named case: a push the server rejects - non-fast-forward, no upstream, no credentials - exits non-zero and used
 * to be drawn as a document titled like a successful push, because the command line returned output and nobody read the
 * status. On the one command whose whole job is to move a user's work off the device.
 *
 * Everything here runs real git against a real bare repository on disk, so no network and no credentials are involved:
 * what is under test is whether the status decides, not who authenticates.
 */
class GitPushPullTest {

    private val root: File = Files.createTempDirectory("kppush").toFile()
    private val origin = File(root, "origin.git")
    private val work = File(root, "work")

    @After fun clean() { root.deleteRecursively() }

    private fun hasGit(): Boolean = try {
        ProcessBuilder("/bin/sh", "-c", "git --version").start().waitFor() == 0
    } catch (t: Throwable) { false }

    /** Setup runs through the same shell shape the app uses, so the marker contract is the production one. */
    private fun sh(cmd: String): String {
        val p = ProcessBuilder("/bin/sh", "-c", cmd).start()
        val out = StringBuilder()
        val drain = Thread { p.errorStream.bufferedReader().forEachLine { out.appendLine(it) } }.apply { isDaemon = true; start() }
        p.inputStream.bufferedReader().forEachLine { out.appendLine(it) }
        p.waitFor(); drain.join(1000)
        return out.toString()
    }

    private fun git() = GitRemote { sh(it) }

    private fun fail(t: Throwable) = t

    /** A bare origin, and a clone of it with one commit pushed, which is the state every other case starts from. */
    private fun setUpstream(): GitRemote {
        assumeTrue("git must be on PATH for this test", hasGit())
        // BOTH SIDES ON `main` FROM THE START: a bare repository whose HEAD is `master` makes every clone start on an
        // unborn branch, and then a commit pushed from it is a root commit that the server rejects - the setup would be
        // testing the wrong refusal.
        sh("git init -q --bare -b main '${origin.path}'")
        sh("git init -q -b main '${work.path}'")
        sh("git -C '${work.path}' config user.name tester")
        sh("git -C '${work.path}' config user.email tester@example.com")
        File(work, "a.txt").writeText("one\n")
        sh("git -C '${work.path}' add a.txt")
        sh("git -C '${work.path}' commit -q -m first")
        sh("git -C '${work.path}' remote add origin '${origin.path}'")
        return git()
    }

    @Test fun aPushThatWentSaysNothing() {
        val git = setUpstream()
        sh("git -C '${work.path}' push -q -u origin main")
        File(work, "b.txt").writeText("two\n")
        sh("git -C '${work.path}' add b.txt")
        sh("git -C '${work.path}' commit -q -m second")

        val out = git.push(work.path)

        assertTrue("it went: the origin has the commit", sh("git -C '${origin.path}' log --oneline main").contains("second"))
        assertTrue("and the output is returned for display: " + out, out.isNotBlank())
    }

    /** THE NAMED CASE: the server refuses, and that is a failure rather than a document that looks like a push. */
    @Test fun aRefusedPushIsAFailureWithGitsWords() {
        val git = setUpstream()
        sh("git -C '${work.path}' push -q -u origin main")

        // Somebody else pushed first, so this branch is behind: the server refuses the next push.
        val other = File(root, "other")
        sh("git clone -q '${origin.path}' '${other.path}'")
        sh("git -C '${other.path}' config user.name other")
        sh("git -C '${other.path}' config user.email other@example.com")
        File(other, "c.txt").writeText("three\n")
        sh("git -C '${other.path}' add c.txt")
        sh("git -C '${other.path}' commit -q -m other")
        sh("git -C '${other.path}' push -q origin HEAD:main")

        File(work, "d.txt").writeText("four\n")
        sh("git -C '${work.path}' add d.txt")
        sh("git -C '${work.path}' commit -q -m mine")

        val t = try { git.push(work.path); null } catch (e: Throwable) { e }
        assertTrue("a refused push is a failure: " + t, t is GitFailure)
        val sentence = GitPanelError.sentence(t!!)
        // NOT "error: failed to push some refs" - that line says something failed and nothing about why. The line that
        // answers is git's own "! [rejected] main -> main (fetch first)".
        assertTrue("and it carries git's reason: " + sentence, sentence.contains("rejected") && sentence.contains("fetch first"))
    }

    /** A branch with no upstream is refused by git, and that too is a failure rather than a silent success. */
    @Test fun aPushWithNoUpstreamIsAFailure() {
        val git = setUpstream()
        val t = try { git.push(work.path); null } catch (e: Throwable) { e }
        assertTrue("no upstream is a refusal: " + t, t is GitFailure)
        assertTrue(GitPanelError.sentence(t!!).contains("upstream") || GitPanelError.sentence(t).contains("no upstream"))
    }

    /** A pull that works brings the other side's commit into this tree. */
    @Test fun aPullThatWorksBringsTheCommit() {
        val git = setUpstream()
        sh("git -C '${work.path}' push -q -u origin main")

        val other = File(root, "other2")
        sh("git clone -q '${origin.path}' '${other.path}'")
        sh("git -C '${other.path}' config user.name other")
        sh("git -C '${other.path}' config user.email other@example.com")
        File(other, "e.txt").writeText("five\n")
        sh("git -C '${other.path}' add e.txt")
        sh("git -C '${other.path}' commit -q -m theirs")
        sh("git -C '${other.path}' push -q origin HEAD:main")

        git.pull(work.path)

        assertEquals("the file the other side added is here", "five\n", File(work, "e.txt").readText())
    }

    /** A pull with nothing to do is not a failure. */
    @Test fun aPullWithNothingToDoIsNotAFailure() {
        val git = setUpstream()
        sh("git -C '${work.path}' push -q -u origin main")
        val out = git.pull(work.path)
        assertTrue("up to date is an answer: " + out, out.contains("Already up to date") || out.contains("up-to-date") || out.isNotBlank())
    }

    /**
     * A pull that cannot reconcile is a failure, and it is the ordinary one on a phone: commits on both sides.
     *
     * git refuses to guess between merge and rebase ("Need to specify how to reconcile divergent branches"), which is a
     * refusal a user has to answer - not an empty result.
     */
    @Test fun aPullThatCannotReconcileIsAFailure() {
        val git = setUpstream()
        sh("git -C '${work.path}' push -q -u origin main")

        val other = File(root, "other3")
        sh("git clone -q '${origin.path}' '${other.path}'")
        sh("git -C '${other.path}' config user.name other")
        sh("git -C '${other.path}' config user.email other@example.com")
        File(other, "f.txt").writeText("six\n")
        sh("git -C '${other.path}' add f.txt")
        sh("git -C '${other.path}' commit -q -m theirs")
        sh("git -C '${other.path}' push -q origin HEAD:main")

        File(work, "g.txt").writeText("seven\n")
        sh("git -C '${work.path}' add g.txt")
        sh("git -C '${work.path}' commit -q -m mine")

        val t = try { git.pull(work.path); null } catch (e: Throwable) { e }
        assertTrue("a pull that cannot reconcile is a failure: " + t, t is GitFailure)
        assertTrue("with git's words: " + GitPanelError.sentence(t!!), GitPanelError.sentence(t).isNotBlank())
    }
}
