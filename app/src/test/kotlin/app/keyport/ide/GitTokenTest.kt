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
 * A token goes to its own host and nowhere else, and the rule is enforced where it is used.
 *
 * The script is executed for real in these tests, with the environment git would give it, because the whole point is
 * that the refusal lives in the script rather than in the caller that might get it wrong.
 */
class GitTokenTest {

    private val dir: File = Files.createTempDirectory("kptoken").toFile()

    @After fun clean() { dir.deleteRecursively() }

    /** Run the askpass script the way git does: the prompt as the only argument, the answer on stdout. */
    private fun askpass(prompt: String, host: String?, token: String?): Pair<Int, String> {
        val script = File(dir, "askpass.sh").apply { writeText(GitToken.askpassScript()); setExecutable(true) }
        val pb = ProcessBuilder("/bin/sh", script.path, prompt)
        pb.environment().remove("KP_GIT_HOST")
        pb.environment().remove("KP_GIT_TOKEN")
        if (host != null) pb.environment()["KP_GIT_HOST"] = host
        if (token != null) pb.environment()["KP_GIT_TOKEN"] = token
        val p = pb.start()
        val out = p.inputStream.bufferedReader().readText()
        return p.waitFor() to out.trim()
    }

    @Test fun theHostIsReadFromBothShapesOfUrl() {
        assertEquals("github.com", GitToken.hostOf("https://github.com/me/proj.git"))
        assertEquals("github.com", GitToken.hostOf("https://github.com/me/proj"))
        assertEquals("github.com", GitToken.hostOf("git@github.com:me/proj.git"))
        assertEquals("gitlab.example.org", GitToken.hostOf("https://user@gitlab.example.org:8443/me/proj.git"))
        assertEquals("", GitToken.hostOf(""))
        assertEquals("", GitToken.hostOf("   "))
    }

    @Test fun aTokenMatchesOnlyItsOwnHost() {
        assertTrue(GitToken.matches("https://github.com/me/proj.git", "github.com"))
        assertTrue(GitToken.matches("git@github.com:me/proj.git", "GitHub.com"))
        assertFalse("another host", GitToken.matches("https://gitlab.com/me/proj.git", "github.com"))
        assertFalse("no host at all", GitToken.matches("", "github.com"))
        assertFalse("no stored host", GitToken.matches("https://github.com/me/proj.git", ""))
    }

    /** THE SCRIPT'S OWN REFUSAL: the prompt names the host, and a prompt for another host gets no answer. */
    @Test fun theScriptAnswersItsHostAndRefusesEveryOther() {
        val (okUser, user) = askpass("Username for 'https://github.com': ", "github.com", "tok123")
        assertEquals("it answers the username", 0, okUser)
        assertEquals("x-access-token", user)

        val (okPass, pass) = askpass("Password for 'https://x-access-token@github.com': ", "github.com", "tok123")
        assertEquals("it answers the password", 0, okPass)
        assertEquals("with the token", "tok123", pass)

        val (bad, out) = askpass("Username for 'https://gitlab.com': ", "github.com", "tok123")
        assertEquals("another host gets nothing", 1, bad)
        assertEquals("and prints nothing", "", out)

        val (none, out2) = askpass("Username for 'https://github.com': ", null, "tok123")
        assertEquals("no stored host means no answer", 1, none)
        assertEquals("", out2)
    }

    /** Nothing that displays or logs a URL can carry a token that was embedded in it. */
    @Test fun aUrlWithCredentialsIsRedacted() {
        assertTrue(GitToken.hasEmbeddedCredentials("https://me:tok123@github.com/me/proj.git"))
        assertEquals("https://github.com/me/proj.git", GitToken.redact("https://me:tok123@github.com/me/proj.git"))
        assertFalse(GitToken.hasEmbeddedCredentials("https://github.com/me/proj.git"))
        assertFalse(GitToken.hasEmbeddedCredentials("git@github.com:me/proj.git"))
        assertEquals("https://github.com/me/proj.git", GitToken.redact("https://github.com/me/proj.git"))
    }

    /** The check of a stored token answers in three ways, and "could not check" is not "rejected". */
    @Test fun aTokenCheckHasThreeAnswers() {
        assertEquals(RemoteCheck.Valid, GitRemote { "abc123\tHEAD\nKPRC=0" }.checkRemote("https://github.com/me/proj.git"))
        assertEquals(RemoteCheck.Rejected, GitRemote { "fatal: Authentication failed\nKPRC=128" }.checkRemote("https://github.com/me/proj.git"))
        assertEquals(RemoteCheck.Unknown, GitRemote { "no marker here" }.checkRemote("https://github.com/me/proj.git"))
        assertEquals(RemoteCheck.Unknown, GitRemote { "KPRC=124" }.checkRemote("https://github.com/me/proj.git"))
    }

    /** The environment a command runs with carries the credentials, and only when they were set. */
    @Test fun theEnvironmentCarriesTheCredentialsAndNothingElseDoes() {
        val plain = LocalShell.env(LocalShell.SYSTEM_SH, "/h", "/rc")
        assertFalse("nothing is injected by default: " + plain.toList(), plain.any { it.startsWith("KP_GIT_TOKEN=") })

        val withExtra = LocalShell.env(LocalShell.SYSTEM_SH, "/h", "/rc", extra = mapOf("KP_GIT_TOKEN" to "tok", "GIT_TERMINAL_PROMPT" to "0"))
        assertTrue(withExtra.toList().contains("KP_GIT_TOKEN=tok"))
        assertTrue(withExtra.toList().contains("GIT_TERMINAL_PROMPT=0"))
        assertTrue("and the shell's own line is still there", withExtra.any { it.startsWith("PATH=") })
    }

    /** The child process really sees it, and sees nothing once the supplier is cleared. */
    @Test fun aCommandSeesTheCredentialsOnlyWhileTheyAreSet() {
        assumeTrue("a shell is needed for this test", File("/bin/sh").exists())
        LocalGit.credentials = { mapOf("KP_GIT_TOKEN" to "abc123") }
        try {
            val seen = LocalGit.run("/bin/sh", "printf '%s' \"${'$'}KP_GIT_TOKEN\"; echo KPRC=${'$'}?", timeoutSeconds = 10)
            assertTrue("the child saw the value: " + seen, seen.contains("abc123"))
        } finally { LocalGit.credentials = null }

        val after = LocalGit.run("/bin/sh", "printf '%s' \"[${'$'}KP_GIT_TOKEN]\"; echo KPRC=${'$'}?", timeoutSeconds = 10)
        assertTrue("and nothing once it is cleared: " + after, after.contains("[]"))
    }

    /** The credentials handed to a command name one host, and the URL decides whether any are handed at all. */
    @Test fun credentialsAreBuiltForOneHostOnly() {
        val env = GitToken.credentialEnv("GitHub.com", "tok", "/data/app/git-askpass.sh")
        assertEquals("the script is the askpass", "/data/app/git-askpass.sh", env["GIT_ASKPASS"])
        assertEquals("git must not wait on a terminal", "0", env["GIT_TERMINAL_PROMPT"])
        assertEquals("the host is normalised", "github.com", env["KP_GIT_HOST"])
        assertEquals("and the token travels here", "tok", env["KP_GIT_TOKEN"])
        assertEquals("four variables, nothing else", 4, env.size)
    }

    /** A stored token is offered for its own host and for no other. */
    @Test fun onlyTheMatchingHostIsChosen() {
        val stored = listOf("gitlab.com", "github.com")
        assertEquals("github.com", GitToken.hostFor("https://github.com/me/proj.git", stored))
        assertEquals("gitlab.com", GitToken.hostFor("git@gitlab.com:me/proj.git", stored))
        assertEquals(null, GitToken.hostFor("https://bitbucket.org/me/proj.git", stored))
        assertEquals(null, GitToken.hostFor("", stored))
    }

    /** The remote's URL is read before credentials are chosen, and a folder with no upstream has none. */
    @Test fun theRemoteUrlIsReadOrNull() {
        assertEquals("https://github.com/me/proj.git", GitRemote { "https://github.com/me/proj.git\nKPRC=0" }.remoteUrl("/p"))
        assertEquals(null, GitRemote { "KPRC=128" }.remoteUrl("/p"))
        assertEquals(null, GitRemote { "KPRC=0" }.remoteUrl("/p"))
    }

    /**
     * The three failure shapes a user meets first: a wrong token, an expired one, and one without permission.
     *
     * git reports all three the same way, so the app must not pretend to know which - and it must not report "could not
     * check" as a refusal, which is what a phone with no signal would otherwise say about a perfectly good token.
     */
    @Test fun everyFailureShapeIsSaidHonestly() {
        val rejected = GitToken.checkSentence(RemoteCheck.Rejected)
        assertTrue("wrong is named: " + rejected, rejected.contains("wrong"))
        assertTrue("expired is named: " + rejected, rejected.contains("expired"))
        assertTrue("no permission is named: " + rejected, rejected.contains("not allowed"))
        assertEquals("valid is not dressed up", "The token works.", GitToken.checkSentence(RemoteCheck.Valid))
        assertTrue("unknown never reads as a refusal", !GitToken.checkSentence(RemoteCheck.Unknown).contains("refused"))
        assertTrue("and says the server did not answer", GitToken.checkSentence(RemoteCheck.Unknown).contains("did not answer"))
    }

    /** A wrong token and an expired one are the same answer from git, which is why the sentence covers both. */
    @Test fun wrongAndExpiredAreIndistinguishableAndSaidSo() {
        val wrong = GitRemote { "remote: Invalid username or password.\nfatal: Authentication failed\nKPRC=128" }.checkRemote("https://github.com/me/proj.git")
        val expired = GitRemote { "remote: Permission to me/proj.git denied\nfatal: Authentication failed\nKPRC=128" }.checkRemote("https://github.com/me/proj.git")
        assertEquals(RemoteCheck.Rejected, wrong)
        assertEquals("the same answer for both", wrong, expired)
        assertEquals(GitToken.checkSentence(wrong), GitToken.checkSentence(expired))
    }
}
