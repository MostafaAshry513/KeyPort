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
    fun pickShell(canExec: (String) -> Boolean): String = if (canExec(TERMUX_BASH)) TERMUX_BASH else SYSTEM_SH

    fun env(shell: String, home: String, rcPath: String): Array<String> {
        val termuxBin = "/data/data/com.termux/files/usr/bin"
        val path = (if (shell == TERMUX_BASH) "$termuxBin:" else "") + "/system/bin:/system/xbin:/vendor/bin"
        return arrayOf(
            "TERM=xterm-256color", "COLORTERM=truecolor", "LANG=en_US.UTF-8",
            "HOME=$home", "TMPDIR=$home/tmp", "PATH=$path", "ENV=$rcPath", "SHELL=$shell",
        )
    }

    fun args(shell: String, rcPath: String): Array<String> =
        if (shell == TERMUX_BASH) arrayOf("bash", "--rcfile", rcPath) else arrayOf("sh")

    /** Startup file: a short prompt that matches the toy prompt colours, and a few aliases. */
    fun rc(): String = "PS1='keyport\$ '\nalias ll='ls -l'\nalias la='ls -la'\n"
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
