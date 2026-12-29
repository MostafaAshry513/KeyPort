package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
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
        val root = File(Files.createTempDirectory("kp-localgit-").toFile(), name)
        scratch.add(root)
        root.mkdirs()
        val at = root.absolutePath.replace("'", "'\\''")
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
        assertTrue("and says it is not installed: " + LocalGit.MISSING, LocalGit.MISSING.contains("isn't installed"))
    }

    /** The first state says where it looked, so a user whose git is somewhere else can tell it was not seen. */
    @Test fun theAbsentSentenceNamesWhereItLooked() {
        LocalGit.SEARCHED.forEach { assertTrue("names " + it + ": " + LocalGit.MISSING, LocalGit.MISSING.contains(it)) }
    }

    /** The second state: git in Termux, which this app cannot run. Its own sentence, because its own fix. */
    @Test fun gitInTermuxGetsItsOwnSentence() {
        val msg = LocalGit.localError("/sdcard/Documents/kpgit", installed = false, termuxInstalled = true)
        assertEquals(LocalGit.MISSING_TERMUX, msg)
        assertTrue("names Termux: " + msg, msg!!.contains("Termux"))
        assertTrue("and says Android is what blocks it: " + msg, msg.contains("Android"))
        assertNotEquals("and is not the absent sentence", LocalGit.MISSING, msg)
    }

    /** The control for the second state: it appears only when git really is missing, not whenever Termux is installed. */
    @Test fun termuxAloneGetsNoSentence() {
        assertNull("a local folder with git", LocalGit.localError("/sdcard/Documents/kpgit", installed = true, termuxInstalled = true))
        assertNull("a server folder", LocalGit.localError(null, installed = false, termuxInstalled = true))
        assertNull("no folder at all", LocalGit.localError("", installed = false, termuxInstalled = true))
        assertEquals("and Termux absent falls back to the absent sentence", LocalGit.MISSING,
            LocalGit.localError("/sdcard/Documents/kpgit", installed = false, termuxInstalled = false))
    }

    /** The probe asks about Termux by name and nothing else. */
    @Test fun theTermuxProbeAsksAboutTermux() {
        val asked = mutableListOf<String>()
        assertTrue(LocalGit.termuxInstalled { asked.add(it); it == "com.termux" })
        assertFalse("a device without it", LocalGit.termuxInstalled { false })
        assertEquals(listOf("com.termux"), asked)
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

    // ---- a command that hangs is a failure, not silence ----

    @Test fun aCommandThatHangsSaysSoInsteadOfNothing() {
        assumeTrue("a shell to run", File("/bin/sh").canExecute() || LocalGit.installed(shell()))
        val t0 = System.currentTimeMillis()
        val out = LocalGit.run(shell(), "sleep 5; echo never", timeoutSeconds = 1)
        val took = System.currentTimeMillis() - t0
        assertTrue("the timeout marker is in the output: $out", out.contains("KPRC=124"))
        assertTrue("and a sentence a reader can use: $out", out.contains("did not finish"))
        assertTrue("it returned at the timeout, not after the sleep (took ${took}ms)", took < 4000)
    }

    /** THE LEASH MUST NOT CUT A LIMIT THE COMMAND ASKED FOR: fetch wraps itself in `timeout 30`. */
    @Test fun theLeashSitsAboveACommandsOwnTimeout() {
        assertEquals(40L, LocalGit.leash("timeout 30 git -C '/x' fetch --prune 2>&1; echo KPRC=\$?"))
        assertEquals(20L, LocalGit.leash("git -C '/x' status --porcelain=v1 -z"))
        assertEquals(20L, LocalGit.leash("timeout notanumber git status"))
    }

    /** And it is the command's own limit that fires, not the leash: the shell stops it and says 124 by itself. */
    @Test fun aCommandsOwnTimeoutFiresBeforeTheLeash() {
        assumeTrue("a shell to run", LocalGit.installed(shell()))
        val t0 = System.currentTimeMillis()
        val out = LocalGit.run(shell(), "timeout 1 sleep 5; echo KPRC=\$?")
        val took = System.currentTimeMillis() - t0
        assertTrue("the command's own timeout answered: $out", out.contains("KPRC=124"))
        assertTrue("the leash did not fire: $out", !out.contains("did not finish"))
        assertTrue("and it returned in about a second, not eleven (took ${took}ms)", took < 4000)
    }

    /** The control: a command that finishes adds nothing, so the marker cannot be a permanent line. */
    @Test fun aCommandThatFinishesAddsNothing() {
        assumeTrue("a shell to run", LocalGit.installed(shell()))
        val out = LocalGit.run(shell(), "echo hi; echo KPRC=\$?", timeoutSeconds = 5)
        assertTrue(out.contains("hi"))
        assertTrue("no timeout marker: $out", !out.contains("KPRC=124"))
    }

    /**
     * AND THE PARSE PATH REFUSES INSTEAD OF DRAWING AN EMPTY LIST. This is the case the marker exists for: a status
     * command that hangs used to come back as "" and read as "no changes" over a folder nobody finished reading.
     */
    @Test fun aHangingStatusIsAFailureAndNotAnEmptyChangeList() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        val r = repo()
        val slow = GitRemote { cmd -> LocalGit.run(shell(), "sleep 3; $cmd", timeoutSeconds = 1) }
        val threw = try { slow.status(r.absolutePath); false } catch (e: GitFailure) { true }
        assertTrue("a timed-out status must not answer with an empty list", threw)
    }

    // ---- the path a document id names ----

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

    // ---- an answer about the device is a fact at a moment, not a property of the process ----

    @Test fun noAnswerMeansAsk() {
        assertNull("nothing asked yet", LocalGit.Check.fresh(null, 1_000_000L))
    }

    @Test fun aFreshAnswerIsReused() {
        val c = LocalGit.Check(installed = true, at = 1_000_000L)
        assertEquals(true, LocalGit.Check.fresh(c, 1_000_000L))
        assertEquals(true, LocalGit.Check.fresh(c, 1_000_000L + LocalGit.Check.MAX_AGE_MS))
    }

    /** THE CONTROL FOR THE WHOLE POINT: a user who installs git while the panel is open must not need a restart. */
    @Test fun anOldAnswerExpires() {
        val c = LocalGit.Check(installed = false, at = 1_000_000L)
        assertNull("one millisecond past the age, it has to be asked again",
            LocalGit.Check.fresh(c, 1_000_000L + LocalGit.Check.MAX_AGE_MS + 1))
    }

    /** A device clock that went backwards must not make the answer immortal. */
    @Test fun aBackwardsClockDoesNotKeepAnAnswerForever() {
        val c = LocalGit.Check(installed = false, at = 2_000_000L)
        assertEquals(false, LocalGit.Check.fresh(c, 1_000_000L))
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

    /**
     * A TIMED-OUT COMMAND IS NOT RE-RUN FOR ITS WORDS. GitRemote fetches git's own words by running the command again on
     * the failure path; for a timeout that would spend the whole timeout a second time to print the same sentence, so the
     * panel would take two timeouts to say one thing. One invocation, and the words come from the stopped run.
     */
    @Test fun aTimedOutCommandIsNotRunAgain() {
        assumeTrue("a shell to run", LocalGit.installed(shell()))
        val r = repo()
        var calls = 0
        val slow = GitRemote { cmd -> calls++; LocalGit.run(shell(), "sleep 3; $cmd", timeoutSeconds = 1) }
        val failure = try { slow.status(r.absolutePath); null } catch (e: GitFailure) { e }
        assertTrue("a timeout must be a failure", failure != null)
        assertEquals("the command ran once, not twice", 1, calls)
        assertEquals("and the status says it timed out", GitRemote.TIMEOUT, failure!!.code)
        assertTrue("the words carry the sentence: ${failure.words}", failure.words.contains("did not finish"))
    }

    /** The control: an ordinary failure still fetches git's own words with a second run, which is why that path exists. */
    @Test fun anOrdinaryFailureStillFetchesTheWords() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        var calls = 0
        val remote = GitRemote { cmd -> calls++; LocalGit.run(shell(), cmd) }
        val failure = try { remote.status("/nonexistent-directory-for-kp") ; null } catch (e: GitFailure) { e }
        assertTrue("not a repo is a failure", failure != null)
        assertEquals("two runs: the read and the words", 2, calls)
        assertTrue("and git's words are there: ${failure!!.words}", failure.words.isNotEmpty())
    }

    /** The other direction: a device that has git is never told it hasn't. */
    @Test fun aDeviceWithGitHasNothingToSay() {
        assumeTrue("a git to run", LocalGit.installed(shell()))
        assertNull(LocalGit.localError("/sdcard/Documents/kpgit", LocalGit.installed(shell())))
    }
}
