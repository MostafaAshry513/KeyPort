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
 * something when it is installed, at no cost in APK size - a JGit dependency would be 3.06 MB of jar at 6.10.1, the last
 * release at class file 55 (Java 11). The numbers here were 2.7 MB and "Java 25", which are both right and about
 * different releases: 2.72 MB is 5.13.3, and Java 25 is 8.0.0 (class file 69, which no Android toolchain loads). 7.x is
 * 61 (Java 17), the edge of what this project's AGP 8.7.3 dexes.
 *
 * AND WHEN IT IS NOT INSTALLED, THE PANEL SAYS SO. An absent git must not read as an empty change list: "no changes" and
 * "nothing was read" look identical in a list, and telling them apart is the whole point of [MISSING].
 */
object LocalGit {
    /** The directories a search actually covers, in the order [LocalShell.env] puts them on PATH. */
    val SEARCHED = listOf("/system/bin", "/system/xbin", "/vendor/bin")

    /**
     * The one sentence a device without git gets, named here so the panel and its test cannot drift.
     *
     * IT NAMES WHERE IT LOOKED, because "git isn't installed on this device" is a claim about the whole device and the app
     * only ever looked at [SEARCHED] plus whatever the zygote put on PATH. A user whose git is somewhere else was told
     * the device has none - which is false, and leaves them nothing to act on.
     */
    val MISSING = "git isn't installed on this device - looked on " + SEARCHED.joinToString(", ")

    /**
     * The sentence for a device that HAS git, in Termux, where this app cannot run it.
     *
     * Android does not let one app read or execute another app's data files, so /data/data/com.termux/files/usr/bin is
     * unreachable however much is installed in it (termux/termux-app#918). That user is not missing a program, they are
     * blocked by the platform, and the sentence says which: [MISSING] would send them to install a git they already have.
     */
    const val MISSING_TERMUX = "git isn't installed where this app can run it - the git you installed in Termux can't be " +
        "run from another app on Android"

    /** Termux's package: the one install a git this app cannot run is likely to be inside. */
    const val TERMUX_PACKAGE = "com.termux"

    /**
     * Whether Termux is installed, asked through a probe so this stays a decision instead of an Android call.
     *
     * The panel cannot look for Termux's git directly - its data directory is unreadable, which is the whole problem - so
     * the package is the only honest question left, and the sentence it picks says "the git you installed in Termux"
     * rather than claiming one is there.
     */
    fun termuxInstalled(hasPackage: (String) -> Boolean): Boolean = hasPackage(TERMUX_PACKAGE)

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
    fun localError(localFolder: String?, installed: Boolean, termuxInstalled: Boolean = false): String? = when {
        localFolder.isNullOrEmpty() || installed -> null
        termuxInstalled -> MISSING_TERMUX
        else -> MISSING
    }

    /**
     * The PATH a command runs with: the terminal's own, asked of [LocalShell] rather than written out again.
     *
     * The app's inherited PATH is the zygote's, which has no `/data/data/com.termux/files/usr/bin` on it - so a git
     * installed with Termux is not on it either. `LocalShell.env` adds that directory to the line only when the shell it
     * is handed is Termux's bash, and `pickShell` only picks that shell when this app can execute it - and it cannot: one
     * app cannot read or execute another app's data files, so in practice the directory is never on the line, a git
     * installed with Termux stays invisible here, and [MISSING] is what the user sees. It is the same line this app's own
     * terminal builds, so the two cannot disagree about what is installed - they are both blind to Termux's.
     */
    private fun pathFor(shell: String): String {
        val terminal = LocalShell.env(shell, "/", "/dev/null")
            .firstOrNull { it.startsWith("PATH=") }?.removePrefix("PATH=").orEmpty()
        // THE TERMINAL'S LINE FIRST, THE APP'S OWN AFTER IT. First, so a git the user can run in this app's terminal is
        // the one this panel runs. After, so nothing that already resolved from the app's own PATH stops resolving -
        // which is also what keeps this testable on a host whose git is nowhere near /system/bin.
        return listOf(terminal, System.getenv("PATH").orEmpty()).filter { it.isNotEmpty() }.joinToString(":")
    }

    /**
     * How long the process may live: a command that carries its own `timeout N` gets N plus a margin.
     *
     * ONE LEASH MUST NOT CUT A LIMIT THAT WAS ASKED FOR. `GitRemote.fetch` is the one command that waits on a network, and
     * it wraps itself in `timeout 30`; a 20-second process leash here stopped the fetch ten seconds before its own limit
     * and then reported the stop as if it were the network's answer. So the command's own timeout is read from the line
     * and the leash sits above it - the command's limit fires first, which is the one the caller chose, and this stays a
     * backstop for a process that ignores its own timeout.
     */
    fun leash(cmd: String, fallback: Long = 20): Long {
        val n = Regex("\\btimeout\\s+(\\d+)").find(cmd)?.groupValues?.get(1)?.toLongOrNull() ?: return fallback
        return maxOf(fallback, n + 10)
    }

    /**
     * Runs one command line through [shell] and returns everything it printed.
     *
     * The shell is the one the terminal uses (lib/LocalShell), so `git` resolves from PATH exactly as it does for a user
     * typing it there, and a device running a Termux git and one running a system git need no separate code path. A
     * failure to start the process is returned as its own message rather than thrown: the caller shows it, and a panel
     * that throws while composing shows nothing at all.
     */
    /**
     * The environment one command needs beyond the shell's own: credentials, and nothing else.
     *
     * Set once by the app and read at every command, so the token is decrypted for the child process and lives nowhere
     * else. It is a supplier rather than a map because the value has to be read fresh each time - a decrypted token kept
     * in a field is a token kept in memory for the life of the process, which is the thing this avoids.
     */
    @Volatile var credentials: (() -> Map<String, String>)? = null

    fun run(shell: String, cmd: String, timeoutSeconds: Long = leash(cmd)): String = try {
        val pb = ProcessBuilder(shell, "-c", cmd).redirectErrorStream(true)
        pb.environment()["PATH"] = pathFor(shell)
        credentials?.invoke()?.forEach { (k, v) -> pb.environment()[k] = v }
        val p = pb.start()
        val out = StringBuilder()
        val drain = Thread { runCatching { p.inputStream.bufferedReader().forEachLine { out.appendLine(it) } } }
            .apply { isDaemon = true; start() }
        val done = p.waitFor(timeoutSeconds, java.util.concurrent.TimeUnit.SECONDS)
        if (!done) runCatching { p.destroy() }
        drain.join(1000)
        if (!done) {
            // A COMMAND THAT DID NOT FINISH IS NOT A COMMAND THAT SAID NOTHING. The process was stopped, so whatever it
            // printed is a prefix - and a prefix of `git status` is an empty change list, which reads on screen as "no
            // changes" over a folder nobody finished reading. The marker is the one GitRemote already reads (KPRC=), so
            // the parse path turns this into a failure with words instead of an empty list, and 124 is the number a
            // timed-out command carries everywhere else. The sentence is there for the reader: on the failure path
            // GitRemote re-runs the command for git's own words, which here answers the same sentence.
            out.appendLine("git did not finish within ${timeoutSeconds}s and was stopped")
            out.appendLine("KPRC=124")
        }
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
     * A git check and when it was taken.
     *
     * THE ANSWER IS A FACT ABOUT THE DEVICE AT A MOMENT, not a property of the process: a user who installs git while the
     * app is running - Termux, a package manager, a sideloaded binary - had to restart the app before the panel stopped
     * telling them git was missing, because the answer was taken once in the process's lifetime and kept forever. So the
     * answer carries its own age, and [fresh] is the only way to read it: an answer that is old enough to be worth asking
     * again returns null, and the caller asks.
     *
     * The age is one panel opening's worth of time. Re-asking on every panel tick would spawn a shell for each stage and
     * commit click; never asking again is what the process-lifetime cache already did wrong. Five minutes is long enough
     * that a user working in the panel pays nothing, and short enough that a user who just installed git sees it.
     */
    data class Check(val installed: Boolean, val at: Long) {
        companion object {
            const val MAX_AGE_MS = 5 * 60 * 1000L

            /** The answer to show, or null when it is old enough that it has to be asked again. */
            fun fresh(check: Check?, now: Long): Boolean? =
                if (check != null && now - check.at <= MAX_AGE_MS) check.installed else null
        }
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
