package app.keyport.ide

/**
 * git on the device itself, for a project folder that is not on a server.
 *
 * THE PANEL USED TO HAVE ONE SOURCE. `GitRemote` runs a command line through an executor its owner supplies, and the only
 * owner was `remoteFs.exec`, so a folder opened from the phone's own storage had no git at all: the panel said "Open a
 * server folder (SFTP) to use Git here" over a real repository with a commit in it, and a phone-only user could not
 * version their own project.
 *
 * WHY THIS IS AN EXECUTOR AND NOT A LIBRARY. GitParse already reads status, diff, log and blame, and GitRemote already
 * builds and quotes every command line; what was missing was something to run them. The device's own git is that
 * something when it is installed, at no cost in APK size - a JGit dependency would be 2.7 MB of jar and, at its current
 * release, Java 25 class files that Android cannot load.
 *
 * AND WHEN IT IS NOT INSTALLED, THE PANEL SAYS SO. An absent git must not read as an empty change list: "no changes" and
 * "nothing was read" look identical in a list, and telling them apart is the whole point of [MISSING].
 */
object LocalGit {
    /** The one sentence a device without git gets, named here so the panel and its test cannot drift. */
    const val MISSING = "git isn't installed on this device"

    /** The folder the panel's git commands name: the local one when it is open, the remote cwd otherwise. */
    fun dir(localFolder: String?, remoteCwd: String): String =
        if (!localFolder.isNullOrEmpty()) localFolder else remoteCwd

    /** True when the panel has a folder to read at all. False is the "open a folder" case, not an error about git. */
    fun readable(localFolder: String?, remoteCwd: String): Boolean =
        !localFolder.isNullOrEmpty() || remoteCwd.isNotEmpty()

    /**
     * What the panel says about git for this folder, or null when there is nothing to say.
     *
     * A remote folder never reaches this: the server's git is the server's business and this app has always assumed it
     * is there. Only a local folder with no git on the device gets the sentence.
     */
    fun localError(localFolder: String?, installed: Boolean): String? =
        if (!localFolder.isNullOrEmpty() && !installed) MISSING else null

    /**
     * The PATH a command runs with: the terminal's own, asked of [LocalShell] rather than written out again.
     *
     * The app's inherited PATH is the zygote's, which has no `/data/data/com.termux/files/usr/bin` on it - so a git the
     * user installed with Termux, and can run in the terminal right beside this panel, would be invisible here. It is
     * the same line the terminal builds, so the two cannot disagree about what is installed.
     */
    private fun pathFor(shell: String): String {
        val terminal = LocalShell.env(shell, "/", "/dev/null")
            .firstOrNull { it.startsWith("PATH=") }?.removePrefix("PATH=").orEmpty()
        // THE TERMINAL'S LINE FIRST, THE APP'S OWN AFTER IT. First, so a git the user can run in the terminal is the one
        // this panel runs. After, so nothing that already resolved from the app's own PATH stops resolving - which is
        // also what keeps this testable on a host whose git is nowhere near /system/bin.
        return listOf(terminal, System.getenv("PATH").orEmpty()).filter { it.isNotEmpty() }.joinToString(":")
    }

    /**
     * Runs one command line through [shell] and returns everything it printed.
     *
     * The shell is the one the terminal uses (lib/LocalShell), so `git` resolves from PATH exactly as it does for a user
     * typing it there, and a device running a Termux git and one running a system git need no separate code path. A
     * failure to start the process is returned as its own message rather than thrown: the caller shows it, and a panel
     * that throws while composing shows nothing at all.
     */
    fun run(shell: String, cmd: String, timeoutSeconds: Long = 20): String = try {
        val pb = ProcessBuilder(shell, "-c", cmd).redirectErrorStream(true)
        pb.environment()["PATH"] = pathFor(shell)
        val p = pb.start()
        val out = StringBuilder()
        val drain = Thread { runCatching { p.inputStream.bufferedReader().forEachLine { out.appendLine(it) } } }
            .apply { isDaemon = true; start() }
        val done = p.waitFor(timeoutSeconds, java.util.concurrent.TimeUnit.SECONDS)
        if (!done) runCatching { p.destroy() }
        drain.join(1000)
        out.toString()
    } catch (t: Throwable) {
        "could not run $shell: ${t.message ?: t.javaClass.simpleName}"
    }

    /**
     * The device path a Storage Access Framework document id names, or null when it names none.
     *
     * A folder on the device is a SAF tree, so a tab carries a document id and not a path. The two shapes that carry a
     * path are the two [MainActivity.lspRootPath] already maps for the root, so a file's path is read the same way the
     * root's is; anything else - a cloud provider's opaque id, a download id, "raw:" - has no path to give, and null is
     * that answer rather than a guess at one. A guessed path here is a git command aimed at a different file.
     */
    fun devicePath(docId: String?): String? = when {
        docId == null -> null
        docId.startsWith("primary:") -> "/storage/emulated/0/" + docId.removePrefix("primary:").trimEnd('/')
        docId.startsWith("/") -> docId.trimEnd('/')
        else -> null
    }

    /**
     * ONE READ FOR EVERY GIT PANE, and a sentence naming which read failed when it does.
     *
     * The hunk diff, the hunk list, blame and the gutter all need a file's text, and a local folder makes that two reads
     * with two failure modes. One function, so a pane cannot answer "nothing" where the honest answer is "this read
     * failed and here is why" - a pane with no rows is indistinguishable from a file with no changes.
     */
    fun read(path: String, local: Boolean, remote: (String) -> String): String = try {
        if (local) java.io.File(path).readText() else remote(path)
    } catch (t: Throwable) {
        throw IllegalStateException("cannot read $path " + (if (local) "on this device" else "on the server") +
            ": " + (t.message ?: t.javaClass.simpleName))
    }

    /**
     * True when [shell] can find a git to run.
     *
     * The exit status is the answer, not the presence of output: a shell that could not start at all returns its own
     * complaint (see [run]), and reading "any output" as installed would turn "no shell" into "git is here" and leave
     * every command failing afterwards with a message about the shell. `command -v` is also the question the shell
     * itself answers, so a PATH entry, a function or a Termux install all answer the way a user's own shell would.
     */
    fun installed(shell: String): Boolean =
        run(shell, "command -v git 2>/dev/null; echo KPRC=\$?").substringAfterLast("KPRC=", "").trim() == "0"
}
