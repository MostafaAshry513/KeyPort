package app.keyport.ide

import kotlin.math.roundToInt

import android.content.Context
import android.graphics.Typeface

/** Bundled monospace font (JetBrains Mono, SIL OFL 1.1) for editor and terminal; falls back to the system monospace. */
object Fonts {
    @Volatile private var cached: Typeface? = null
    fun mono(ctx: Context): Typeface = cached ?: (runCatching { Typeface.createFromAsset(ctx.applicationContext.assets, "fonts/JetBrainsMono-Regular.ttf") }.getOrNull() ?: Typeface.MONOSPACE).also { cached = it }
}

/** Plan for the local PTY shell: which binary, environment and startup file. Pure, so it is unit-tested. */
object LocalShell {
    /** Written into the applet directory only after a complete `--install`, so a half-finished one is never trusted. */
    const val STAMP = ".applets-complete"

    // TERMUX'S INSTALL PATH IS A FACT ABOUT THAT APP, NOT THIS ONE'S SANDBOX: the shell it ships lives there, and the app
    // checks whether it may run it. Lint's SdCardPath would have this built from Context.getFilesDir(), which is KeyPort's
    // own directory and the wrong one (report 2026-12-27-524622f7, the last SdCardPath family in app code).
    @android.annotation.SuppressLint("SdCardPath")
    const val TERMUX_BASH = "/data/data/com.termux/files/usr/bin/bash"
    const val SYSTEM_SH = "/system/bin/sh"

    /** Termux bash when this app may run it, else the device shell. */
    fun pickShell(canExec: (String) -> Boolean, busybox: String? = null): String = when {
        canExec(TERMUX_BASH) -> TERMUX_BASH
        busybox != null && canExec(busybox) -> busybox
        else -> SYSTEM_SH
    }

    /**
     * The terminal's glyph size in points, from the one text-size setting the app has.
     *
     * The pane used to build its renderer at a hardcoded 14 and nothing ever changed it, so Ctrl+= made the editor
     * bigger and left the terminal alone - on a phone that is the difference between readable and not. The clamp is
     * Settings' own bounds, so the editor and the terminal cannot disagree about what a legal size is, and NaN (a
     * settings file that failed to parse) lands on the same 14 the editor uses.
     */
    fun sizeSp(fontSize: Float): Int {
        val f = if (fontSize.isNaN()) 14f else fontSize.coerceIn(Settings.FONT_MIN, Settings.FONT_MAX)
        return f.roundToInt().coerceAtLeast(1)
    }

    /** The bundled busybox is shipped as a native library so Android lets the app execute it. */
    fun isBusybox(shell: String) = shell.endsWith("/libbusybox.so") || shell.endsWith("/busybox")

    /**
     * BusyBox picks the applet from argv[0], and a file called libbusybox.so is not an applet name. So [dir] gets a symlink named
     * "busybox" to [bb], plus one symlink per applet (ls, clear, vi, grep ...). Returns the path to run ("dir/busybox"), or null when it cannot run.
     */
    /**
     * True when [dir] is already set up for [bb]: opening a terminal is then instant.
     *
     * "clear exists" is not evidence of a complete install. The applets are unpacked in the background on the first open, and a
     * process that dies (or a user who kills the app) half way through leaves a directory that has the link and the first few
     * applets and nothing else - measured against the real bundle, that is `busybox` and `clear` and no `ls`, `grep` or `sed`.
     * That directory used to read as ready, so the terminal kept a broken toolset for the life of the install and never repaired
     * it. [STAMP] is written only after `--install` exits 0, so a partial install is redone on the next open.
     */
    fun appletsReady(bb: String, dir: java.io.File): Boolean {
        val stamp = java.io.File(dir, STAMP)
        if (!stamp.isFile) return false
        if (runCatching { stamp.readText().trim() }.getOrNull() != stampFor(bb)) return false
        return runCatching { java.nio.file.Files.readSymbolicLink(java.io.File(dir, "busybox").toPath()).toString() == bb }.getOrDefault(false) &&
            java.io.File(dir, "clear").exists()
    }

    /** Names the binary a stamp was written for, so a replaced busybox unpacks again: its applet set may have changed. */
    private fun stampFor(bb: String): String =
        runCatching { java.io.File(bb).length().toString() + ":" + java.io.File(bb).name }.getOrDefault("")

    fun installApplets(bb: String, dir: java.io.File): String? = try {
        val link = java.io.File(dir, "busybox")
        if (appletsReady(bb, dir)) link.absolutePath else {
            dir.deleteRecursively(); dir.mkdirs()
            java.nio.file.Files.createSymbolicLink(link.toPath(), java.nio.file.Paths.get(bb))
            val p = ProcessBuilder(link.absolutePath, "--install", "-s", dir.absolutePath).redirectErrorStream(true).start()
            val drain = Thread { runCatching { p.inputStream.readBytes() } }.apply { isDaemon = true; start() }
            val deadline = System.currentTimeMillis() + 15000
            var code: Int? = null
            while (code == null && System.currentTimeMillis() < deadline) {
                code = try { p.exitValue() } catch (_: IllegalThreadStateException) { Thread.sleep(50); null }
            }
            if (code == null) { runCatching { p.destroy() }; null }
            else {
                runCatching { drain.join(1000) }
                if (code == 0 && java.io.File(dir, "clear").exists()) {
                    runCatching { java.io.File(dir, STAMP).writeText(stampFor(bb)) }
                    link.absolutePath
                } else null
            }
        }
    } catch (_: Throwable) { null }

    // THE TERMUX PATH AGAIN, THIS TIME AS THE PATH ENTRY IT IS ADDED AS: same fact, same reason as TERMUX_BASH above.
    @android.annotation.SuppressLint("SdCardPath")
    fun env(shell: String, home: String, rcPath: String, appletDir: String? = null,
            searchable: (String) -> Boolean = { dir -> java.io.File(dir).let { !it.exists() || it.canExecute() } }): Array<String> {
        val termuxBin = "/data/data/com.termux/files/usr/bin"
        // THE DEFAULT ASKS ABOUT DIRECTORIES THAT EXIST, because only those can answer EACCES. A directory that is not
        // there resolves nothing and costs nothing, and dropping it would change PATH on every host that has no
        // /system/bin - which is every JVM test and every CI runner - to fix a sentence that only a real unsearchable
        // directory produces. So: absent stays, present-but-unsearchable goes.
        // A PATH DIRECTORY THE APP CANNOT SEARCH IS NOT A MISSING COMMAND, IT IS "PERMISSION DENIED". /system/xbin is
        // drwxr-x--- root:shell on the emulator images, so this uid can neither be root nor in shell, cannot search it,
        // and ash reports EACCES for every command that is not there: `python3 -V` answered "ash: python3: Permission
        // denied" and `adb` gets the same sentence, so a user typing a command the image lacks is told to look for a
        // permission that does not exist. Only the directories this process can search go on the line; a directory it
        // cannot search adds nothing that is reachable, so removing it changes nothing except the sentence.
        val sys = listOf("/system/bin", "/system/xbin", "/vendor/bin").filter(searchable)
        val path = (if (shell == TERMUX_BASH) "$termuxBin:" else "") +
            (if (isBusybox(shell) && appletDir != null) "$appletDir:" else "") + sys.joinToString(":")
        return arrayOf(
            "TERM=xterm-256color", "COLORTERM=truecolor", "LANG=en_US.UTF-8",
            "HOME=$home", "TMPDIR=$home/tmp", "PATH=$path", "ENV=$rcPath", "SHELL=$shell",
        )
    }

    fun args(shell: String, rcPath: String): Array<String> =
        when { shell == TERMUX_BASH -> arrayOf("bash", "--rcfile", rcPath); isBusybox(shell) -> arrayOf("busybox", "ash"); else -> arrayOf("sh") }

    /** Startup file: a short prompt that matches the toy prompt colours, and a few aliases. [token] is this session's secret for the shims. */
    fun rc(busybox: Boolean = false, token: String = ""): String = "PS1='keyport\$ '\nalias ll='ls -l'\nalias la='ls -la'\n" +
        (if (busybox) shims(token) + "echo \"KeyPort shell: BusyBox ash, tty \$(tty)\"\n" else "")

    /**
     * `ssh [user@]host[:port]` and `key` typed in the local shell: ash has no ssh client, so these shell functions hand the command to the
     * terminal pane through the window title (an OSC 2 sequence). The title carries this session's secret [token] and a counter, so
     * (a) output from a file or a program cannot fake a command, because it cannot know the token, and (b) every call is a new title, so the
     * terminal always reports the change. Only one plain target is accepted: flags such as -i are refused, the app key is always used.
     */
    fun shims(token: String): String =
        "KP_N=0\n" +
        // WHERE A REFUSAL IS SPOKEN. stdout is what the user pointed somewhere, so a refusal printed there is exactly the
        // case that hides it: `python3 x.py > out.txt` put the sentence in the file and left the screen blank, and the
        // pipe only looked fine because head printed the line for us. The terminal's own device is resolved once, here,
        // and a subshell can still write to /dev/pts/N because that needs no controlling terminal - which is the reason
        // this is not /dev/tty, the thing that failed in a pipeline and was taken back out.
        "KP_TTY=\$(tty 2>/dev/null)\n" +
        "[ -n \"\$KP_TTY\" ] && [ -w \"\$KP_TTY\" ] || KP_TTY=\n" +
        "kp_say() { if [ -n \"\$KP_TTY\" ]; then printf '%s\\n' \"\$1\" > \"\$KP_TTY\"; else printf '%s\\n' \"\$1\" >&2; fi; }\n" +
        "ssh() { case \"\$1\" in -*) echo \"ssh: flags are not supported, use: ssh [user@]host[:port] (the KeyPort key is used)\"; return 1;; esac\n" +
        "  [ \$# -le 1 ] || { echo \"usage: ssh [user@]host[:port]\"; return 1; }\n" +
        "  KP_N=\$((KP_N+1)); printf '\\033]2;KP:$token:%s:ssh:%s\\007' \"\$KP_N\" \"\$(printf %s \"\$1\" | tr -cd 'A-Za-z0-9._@:-')\"; }\n" +
        "key() { KP_N=\$((KP_N+1)); printf '\\033]2;KP:$token:%s:key:\\007' \"\$KP_N\"; }\n" +
        // python3 IS A THIRD VERB ON THE SAME CHANNEL, NOT A BINARY. Chaquopy ships the interpreter as a native library with
        // no standalone binary, so there is nothing on PATH to exec; the app runs the file in its own process instead. The
        // shell function refuses every form it cannot honour BEFORE emitting a title - pipes, redirects, background, flags -
        // because a runner that silently dropped a redirect would be worse than one that says it cannot take it. -V and
        // --version are let through: the version query is the cheapest proof the runtime is alive, and it is the first
        // thing anyone types.
        // A PIPE OR A REDIRECT IS REFUSED BY NAME, BEFORE ANY REQUEST IS SENT. The request travels as an OSC title on
        // fd 1, and the app writes the program's output back into the pane, not into the shell's fd 1 - so the shell is
        // not in the data path at all. `python3 payoff.py | head -1` would print the whole run and never satisfy head,
        // and `python3 payoff.py > out.txt` would print to the screen and leave out.txt empty. Saying that is the honest
        // answer; making either look as if it worked is the silence this whole family of fixes exists to remove. The
        // redirect that would otherwise swallow the title is the same check, so nothing is dropped quietly either way.
        "python3() { [ -t 1 ] || { kp_say 'python3: this terminal does not support a pipe or a redirect yet - run the file on its own line'; return 2; }\n" +
        "  case \"\$1\" in -V|--version) KP_N=\$((KP_N+1)); printf '\\033]2;KP:$token:%s:pyv:\\007' \"\$KP_N\"; return 0;; esac\n" +
        "  case \"\$*\" in *\\|*|*\\>*|*\\<*|*\\&*) echo 'python3: pipes, redirects and background are not supported in this terminal yet - run the file on its own'; return 2;; esac\n" +
        "  case \"\$1\" in -*) echo 'python3: python3 FILE runs a file, python3 -V prints the version; other flags are not supported yet'; return 2;; esac\n" +
        "  [ \$# -eq 1 ] || { echo 'usage: python3 FILE'; return 2; }\n" +
        // A PATH THIS CHANNEL CANNOT CARRY IS REFUSED, NOT SHORTENED. The path is cleaned with tr for the title, and tr
        // DELETES what it does not match: an Arabic file name, a space, a bracket or a tilde arrived at the parser
        // truncated or empty, PY_PATH refused it, shimCommand returned null and the whole command vanished - no output, no
        // error, no exit line. That is the same silence the dash check above refuses out loud, so a path the clean would
        // change is refused here by name instead of being handed over as something the user did not type.
        "  KP_CLEAN=\$(printf %s \"\$1\" | tr -cd 'A-Za-z0-9._/-')\n" +
        "  [ \"\$KP_CLEAN\" = \"\$1\" ] || { echo 'python3: the path has a character this terminal cannot hand to the runner yet - letters, digits, dot, underscore, slash and dash only'; return 2; }\n" +
        "  KP_N=\$((KP_N+1)); printf '\\033]2;KP:$token:%s:py:%s\\007' \"\$KP_N\" \"\$KP_CLEAN\" ; }\n" +
        "python() { python3 \"\$@\"; }\n"

    private val TARGET = Regex("[A-Za-z0-9._@:-]{1,200}")
    /** A path the shell may hand to the in-process runner: no spaces, no shell metacharacters, and no leading dash. */
    private val PY_PATH = Regex("[A-Za-z0-9._/-]{1,300}")

    /** The shell command a title asks for, or null when it is an ordinary title, has the wrong token or a bad target. */
    fun shimCommand(title: String?, token: String): String? {
        if (title == null || token.isEmpty()) return null
        val p = title.split(':', limit = 5)
        if (p.size != 5 || p[0] != "KP" || p[1] != token || p[2].toIntOrNull() == null) return null
        return when (p[3]) {
            "key" -> if (p[4].isEmpty()) "key" else null
            "ssh" -> if (p[4].isEmpty()) "ssh" else if (!p[4].startsWith("-") && TARGET.matches(p[4])) "ssh " + p[4] else null
            "py" -> if (PY_PATH.matches(p[4]) && !p[4].startsWith("-")) "py " + p[4] else null
            "pyv" -> if (p[4].isEmpty()) "pyv" else null
            else -> null
        }
    }

    fun title(shell: String) = when { shell == TERMUX_BASH -> "shell (bash)"; isBusybox(shell) -> "shell (ash)"; else -> "shell (sh)" }
}

/** Touch-drag to terminal rows: keeps the sub-row remainder so slow drags still scroll. */
class TouchScroll(private val lineHeight: Float) {
    val lineHeightPx: Float get() = lineHeight
    private var acc = 0f

    /** [distanceY] as in GestureDetector.onScroll (positive = finger moved up). Returns rows to add to the scroll offset (negative = older lines). */
    fun rows(distanceY: Float): Int {
        acc += distanceY
        val r = (acc / lineHeight).toInt()
        acc -= r * lineHeight
        return r
    }

    fun reset() { acc = 0f }
}

enum class TermKey { NEXT, PREV, CLOSE }

/** Terminal-panel shortcuts that the host handles (not the shell). Pure so the mapping is unit-tested. */
object TermKeys {
    fun classify(keyCode: Int, ctrl: Boolean, shift: Boolean): TermKey? = when {
        ctrl && !shift && keyCode == android.view.KeyEvent.KEYCODE_PAGE_DOWN -> TermKey.NEXT
        ctrl && !shift && keyCode == android.view.KeyEvent.KEYCODE_PAGE_UP -> TermKey.PREV
        ctrl && shift && keyCode == android.view.KeyEvent.KEYCODE_W -> TermKey.CLOSE
        else -> null
    }

    // APP CHORDS ARE NOT DECIDED HERE ANY MORE. This object used to carry `appChord`, a keycode list of the four chords a
    // terminal would let through, and it was one of the two lists that made Ctrl+P and Ctrl+Shift+P die in the terminal:
    // the route decided by keycode instead of by what the table says a chord is for. Keymap.SURFACE_SCOPED holds that
    // decision now, ChordScope.surface reads it, and the route runs whatever command it names - so the four chords below
    // are still answered, and so is every chord added to the set later, without a new case here.
}


/**
 * Input typed before the shell is ready (it has not printed its prompt yet, so it has not set up the terminal) is held and sent in
 * order once it is. Writing earlier can lose or echo-split the first characters.
 */
class EarlyInput {
    private val buf = StringBuilder()
    var ready = false
        private set

    /** Text to write now, or null when it was queued. */
    fun offer(s: String): String? { if (ready) return s; buf.append(s); return null }

    /** The shell is ready: returns everything queued (possibly empty). Safe to call twice. */
    fun markReady(): String { ready = true; return buf.toString().also { buf.setLength(0) } }

    fun reset() { ready = false; buf.setLength(0) }

    /** Hold input again (the PTY is being resized: the shell redraws its prompt and would swallow or split what arrives now). */
    fun hold() { ready = false }
}

/**
 * A PTY resize sends SIGWINCH and ash ends a half-typed line when it arrives (it runs the first half and then the rest as a second
 * command). So the pane applies a resize only when no partial line has been written to the shell: [onWrite] sees every write,
 * Enter / Ctrl+C / Ctrl+D clear it, and [capMs] makes sure a stuck line cannot hold a resize back for long.
 */
class ResizeGate(private val capMs: Long = 3000) {
    private var dirtySince = -1L

    fun onWrite(s: String, now: Long) {
        for (c in s) {
            if (c == '\r' || c == '\n' || c == '\u0003' || c == '\u0004') dirtySince = -1L
            else if (dirtySince < 0) dirtySince = now
        }
    }

    fun shouldDefer(now: Long): Boolean = dirtySince >= 0 && now - dirtySince < capMs

    /** The newest size the view asked for; [poll] hands it out once, and only when the line is clean (or the cap has passed). */
    private var pendCols = -1
    private var pendRows = -1
    fun request(cols: Int, rows: Int) { pendCols = cols; pendRows = rows }
    val hasPending: Boolean get() = pendCols >= 0
    fun poll(now: Long): IntArray? {
        if (pendCols < 0 || shouldDefer(now)) return null
        val r = intArrayOf(pendCols, pendRows); pendCols = -1; pendRows = -1; return r
    }

    fun reset() { dirtySince = -1L; pendCols = -1; pendRows = -1 }
}

object PromptCheck {
    /** True when the screen text ends in a prompt character, i.e. the shell is waiting for input. */
    fun looksReady(screen: String): Boolean { val t = screen.trimEnd(); return t.isNotEmpty() && (t.endsWith("$") || t.endsWith("#") || t.endsWith("%") || t.endsWith(">")) }
}
