package app.keyport.ide

import android.content.Context
import android.graphics.Typeface

/** Bundled monospace font (JetBrains Mono, SIL OFL 1.1) for editor and terminal; falls back to the system monospace. */
object Fonts {
    @Volatile private var cached: Typeface? = null
    fun mono(ctx: Context): Typeface = cached ?: (runCatching { Typeface.createFromAsset(ctx.applicationContext.assets, "fonts/JetBrainsMono-Regular.ttf") }.getOrNull() ?: Typeface.MONOSPACE).also { cached = it }
}

/** Plan for the local PTY shell: which binary, environment and startup file. Pure, so it is unit-tested. */
object LocalShell {
    const val TERMUX_BASH = "/data/data/com.termux/files/usr/bin/bash"
    const val SYSTEM_SH = "/system/bin/sh"

    /** Termux bash when this app may run it, else the device shell. */
    fun pickShell(canExec: (String) -> Boolean, busybox: String? = null): String = when {
        canExec(TERMUX_BASH) -> TERMUX_BASH
        busybox != null && canExec(busybox) -> busybox
        else -> SYSTEM_SH
    }

    /** The bundled busybox is shipped as a native library so Android lets the app execute it. */
    fun isBusybox(shell: String) = shell.endsWith("/libbusybox.so") || shell.endsWith("/busybox")

    /**
     * BusyBox picks the applet from argv[0], and a file called libbusybox.so is not an applet name. So [dir] gets a symlink named
     * "busybox" to [bb], plus one symlink per applet (ls, clear, vi, grep ...). Returns the path to run ("dir/busybox"), or null when it cannot run.
     */
    /** True when [dir] is already set up for [bb]: opening a terminal is then instant. */
    fun appletsReady(bb: String, dir: java.io.File): Boolean =
        runCatching { java.nio.file.Files.readSymbolicLink(java.io.File(dir, "busybox").toPath()).toString() == bb }.getOrDefault(false) && java.io.File(dir, "clear").exists()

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
            else { runCatching { drain.join(1000) }; if (code == 0 && java.io.File(dir, "clear").exists()) link.absolutePath else null }
        }
    } catch (_: Throwable) { null }

    fun env(shell: String, home: String, rcPath: String, appletDir: String? = null): Array<String> {
        val termuxBin = "/data/data/com.termux/files/usr/bin"
        val path = (if (shell == TERMUX_BASH) "$termuxBin:" else "") + (if (isBusybox(shell) && appletDir != null) "$appletDir:" else "") + "/system/bin:/system/xbin:/vendor/bin"
        return arrayOf(
            "TERM=xterm-256color", "COLORTERM=truecolor", "LANG=en_US.UTF-8",
            "HOME=$home", "TMPDIR=$home/tmp", "PATH=$path", "ENV=$rcPath", "SHELL=$shell",
        )
    }

    fun args(shell: String, rcPath: String): Array<String> =
        when { shell == TERMUX_BASH -> arrayOf("bash", "--rcfile", rcPath); isBusybox(shell) -> arrayOf("busybox", "ash"); else -> arrayOf("sh") }

    /** Startup file: a short prompt that matches the toy prompt colours, and a few aliases. */
    fun rc(busybox: Boolean = false): String = "PS1='keyport\$ '\nalias ll='ls -l'\nalias la='ls -la'\n" +
        (if (busybox) SHIMS + "echo \"KeyPort shell: BusyBox ash, tty \$(tty)\"\n" else "")

    /**
     * `ssh [user@host[:port]]` and `key` typed in the local shell: ash has no ssh client, so these shell functions hand the command to the
     * terminal pane through the window title (an OSC 2 sequence). The pane then switches to its own prompt and runs it.
     */
    const val TITLE_SSH = "KPSSH"
    const val TITLE_KEY = "KPKEY"
    const val SHIMS = "ssh() { printf '\\033]2;$TITLE_SSH %s\\007' \"\$*\"; }\nkey() { printf '\\033]2;$TITLE_KEY\\007'; }\n"
    /** The shell command the title asks for, or null when it is an ordinary title. */
    fun shimCommand(title: String?): String? = when {
        title == null -> null
        title == TITLE_KEY -> "key"
        title == TITLE_SSH || title.startsWith("$TITLE_SSH ") -> ("ssh " + title.removePrefix(TITLE_SSH).trim()).trim()
        else -> null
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

object PromptCheck {
    /** True when the screen text ends in a prompt character, i.e. the shell is waiting for input. */
    fun looksReady(screen: String): Boolean { val t = screen.trimEnd(); return t.isNotEmpty() && (t.endsWith("$") || t.endsWith("#") || t.endsWith("%") || t.endsWith(">")) }
}
