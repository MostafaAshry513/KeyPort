package app.keyport.ide

import java.io.File
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * A folder on this device is a git folder too, and a device without git says so.
 *
 * The panel used to ask one question - is the SFTP cwd set - so a real repository in the phone's own storage was told to
 * open a server folder. The wiring is in MainActivity, which is not JVM-testable; what is tested here is the decision it
 * makes, and the executor it makes it with driven through the real `GitRemote` parse path against a real repository,
 * the way GitStageBlameTest runs a real git.
 */
class LocalGitTest {
    private val scratch = ArrayList<File>()

    @After fun cleanUp() { for (d in scratch) d.deleteRecursively() }

    /** The device shell when this host has one, else the host's own sh - the suite's convention for running a real git. */
    private fun shell(): String = if (File(LocalShell.SYSTEM_SH).canExecute()) LocalShell.SYSTEM_SH else "sh"

    /** The panel's local git: the same wrapper, the device executor. Nothing about the commands changes. */
    private fun local(): GitRemote = GitRemote { cmd -> LocalGit.run(shell(), cmd) }

    /** A throwaway repository made with a real git, so the executor runs the commands a device would run. */
    private fun repo(name: String = "repo"): File {
        val root = File(File(File(System.getProperty("java.io.tmpdir"), "kpgit-" + System.nanoTime()), name))
        scratch.add(root)
        root.mkdirs()
        val at = root.absolutePath
        LocalGit.run(shell(), "git -C '$at' init -q")
        File(root, "tracked.txt").writeText("one\n")
        LocalGit.run(shell(), "git -C '$at' add tracked.txt")
        LocalGit.run(shell(), "git -C '$at' -c user.email=qa@example.com -c user.name=qa commit -qm first")
        assertTrue("the fixture has a commit",
            LocalGit.run(shell(), "git -C '$at' rev-parse --verify HEAD").trim().isNotEmpty())
        return root
    }

    // ---- the decision the panel makes ----

    @Test fun aLocalFolderIsReadableWithoutAServer() {
        assertTrue("a local folder alone is enough", LocalGit.readable("/sdcard/Documents/kpgit", ""))
        assertTrue("a server folder alone is enough", LocalGit.readable(null, "/home/me/proj"))
        assertFalse("neither is the open-a-folder case", LocalGit.readable(null, ""))
    }

    @Test fun theLocalFolderWinsWhenBothAreSet() {
        assertEquals("/sdcard/Documents/kpgit", LocalGit.dir("/sdcard/Documents/kpgit", "/home/me/proj"))
        assertEquals("/home/me/proj", LocalGit.dir(null, "/home/me/proj"))
    }

    @Test fun anAbsentGitIsASentenceAndNotAnEmptyList() {
        assertEquals(LocalGit.MISSING, LocalGit.localError("/sdcard/Documents/kpgit", installed = false))
        assertTrue("the sentence names git", LocalGit.MISSING.contains("git"))
        assertTrue("and says it is not installed", LocalGit.MISSING.contains("not installed"))
    }

    /** The control for that sentence: everything that is not "local folder, no git" gets no sentence at all. */
    @Test fun nothingElseGetsTheSentence() {
        assertNull("a local folder with git", LocalGit.localError("/sdcard/Documents/kpgit", installed = true))
        assertNull("a server folder, whose git is the server's business", LocalGit.localError(null, installed = false))
        assertNull("no folder at all - that is open-a-folder, not a git question", LocalGit.localError("", installed = false))
    }

    /** And a shell that cannot even start is not a device with git on it. */
    @Test fun aShellThatWillNotStartIsNotGit() {
        assertFalse("no shell, no git", LocalGit.installed("/nonexistent/sh"))
    }

    // ---- the one read the git panes share ----

    @Test fun aDocumentIdOnThisDeviceNamesAPath() {
        assertEquals("/storage/emulated/0/Documents/kpgit/a.kt",
            LocalGit.devicePath("primary:Documents/kpgit/a.kt"))
        assertEquals("/sdcard/kpgit/a.kt", LocalGit.devicePath("/sdcard/kpgit/a.kt/"))
    }

    /** The control: an id that names no path gets null, not a path with a guess in it. */
    @Test fun anIdThatNamesNoPathIsNull() {
        assertNull("no uri at all", LocalGit.devicePath(null))
        assertNull("a provider's opaque id", LocalGit.devicePath("1A2B3C4D"))
        assertNull("raw: is another provider's scheme", LocalGit.devicePath("raw:/storage/emulated/0/a.kt"))
        assertNull("home: is not this device's storage", LocalGit.devicePath("home:Documents/a.kt"))
    }

    @Test fun aLocalReadReturnsTheFile() {
        val f = File(File(System.getProperty("java.io.tmpdir"), "kpread-" + System.nanoTime()))
        scratch.add(f)
        f.writeText("one\ntwo\n")
        assertEquals("one\ntwo\n", LocalGit.read(f.absolutePath, local = true) { error("the remote arm must not run") })
    }

    /** A failed read names the path and the reason: a pane that draws nothing is the answer this exists to prevent. */
    @Test fun aFailedLocalReadSaysWhichReadFailed() {
        val gone = File(File(System.getProperty("java.io.tmpdir"), "kp-gone-" + System.nanoTime()), "a.kt")
        val said = try { LocalGit.read(gone.absolutePath, local = true) { "" }; "" } catch (e: IllegalStateException) { e.message ?: "" }
        assertTrue("names the path: $said", said.contains(gone.absolutePath))
        assertTrue("and the side it read from: $said", said.contains("on this device"))
    }

    /** And the other side is not the device's: the server arm is used, and its failure says so. */
    @Test fun theServerReadIsTheServers() {
        assertEquals("from the server", LocalGit.read("/home/me/a.kt", local = false) { "from the server" })
        val said = try { LocalGit.read("/home/me/a.kt", local = false) { error("no session") }; "" } catch (e: IllegalStateException) { e.message ?: "" }
        assertTrue("says the server, not the device: $said", said.contains("on the server"))
    }

    // ---- the executor, driven through the parse path, against a real repository ----

    @Test fun aCleanRepositoryReadsClean() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        assertEquals(emptyList<GitChange>(), local().status(repo().absolutePath))
    }

    @Test fun aNewFileIsOneUntrackedEntry() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        val r = repo()
        File(r, "new.txt").writeText("x\n")
        val changes = local().status(r.absolutePath)
        assertEquals("one entry for one file: $changes", 1, changes.size)
        assertEquals("new.txt", changes[0].path)
        assertTrue("and the parser read it as untracked, not as a status code it invented", changes[0].isUntracked)
    }

    @Test fun theLogAndTheDiffComeBackThroughTheSameExecutor() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        val r = repo()
        val log = local().log(r.absolutePath, 5)
        assertEquals("the fixture's one commit", 1, log.size)
        assertEquals("first", log[0].subject)
        File(r, "tracked.txt").writeText("one\ntwo\n")
        val diff = local().diffFile(r.absolutePath, "tracked.txt")
        assertTrue("the change is in the diff: $diff", diff.contains("+two"))
    }

    /**
     * THE CONTROL FOR THE QUOTING. A project folder with a space in its name is ordinary on Android ("My Documents"),
     * and an unquoted path there makes git answer about a different directory, or about none, while the panel shows an
     * empty list. The same repository, named with a space, must still answer - and the same again with a quote in it,
     * because the quoting is `q()`'s and a path with one in it is where a shell quoting bug hides.
     */
    @Test fun aPathWithASpaceOrAQuoteStillAnswers() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        val spaced = repo("my repo")
        File(spaced, "spaced.txt").writeText("x\n")
        assertEquals(listOf("spaced.txt"), local().status(spaced.absolutePath).map { it.path })
        val quoted = repo("it's mine")
        File(quoted, "quoted.txt").writeText("x\n")
        assertEquals(listOf("quoted.txt"), local().status(quoted.absolutePath).map { it.path })
    }

    /** The other direction: a device that has git is never told it hasn't. */
    @Test fun aDeviceWithGitHasNothingToSay() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        assertNull(LocalGit.localError("/sdcard/Documents/kpgit", LocalGit.installed(shell())))
    }
}
