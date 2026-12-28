package app.keyport.ide

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Canvas
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.jcraft.jsch.ChannelShell
import com.jcraft.jsch.JSch
import com.jcraft.jsch.Session
import com.termux.terminal.KeyHandler
import com.termux.terminal.TerminalEmulator
import com.termux.terminal.TerminalOutput
import com.termux.terminal.TerminalSession
import com.termux.terminal.TerminalSessionClient
import com.termux.view.TerminalRenderer
import java.util.concurrent.Executors

/** How often the pane re-checks that it really holds Android focus while the app says it owns input. */
private const val FOCUS_CLAIM_STEP_MS = 50L
/** 200 x 50 ms = 10 s: long enough for a cold start on a loaded device, short enough that a stuck claim is reported. */
private const val FOCUS_CLAIM_TRIES = 200

/**
 * Keyboard-first terminal. Before a connection it is a tiny local prompt:
 *   ssh user@host[:port]   connect (remembers the target; plain "ssh" reuses it)
 *   key                    show + copy the public key (generated on first use)
 *   forget                 forget the pinned host key for the last target
 *   help
 * After connect every key goes to the remote shell.
 */
class TerminalPane(ctx: Context, private val vault: SshVault, sizeSp: Int = 14) : View(ctx) {
    private val ui = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    /** The glyph size this pane draws at. It is the app's one text-size setting, not a constant, so zoom reaches it. */
    private var textSizeSp = sizeSp.coerceAtLeast(1)
    private var renderer = TerminalRenderer((textSizeSp * ctx.resources.displayMetrics.scaledDensity).toInt(), Fonts.mono(ctx))
    private var emu: TerminalEmulator? = null

    /** Set by the activity: the open project's real filesystem path, so shells start in the project. */
    var projectPathProvider: (() -> String?)? = null
    private var startedCwd = ""

    /** The directory the running shell started in (the shared project's directory when one is open). */
    fun linkCwd(): String = startedCwd
    /** Real PTY shell for the local tab (null: toy prompt, or ssh). */
    private var shell: TerminalSession? = null

    /**
     * Whether a dead shell's one restart is still on offer, and the little this pane needs to tell an end the user asked
     * for from an end that happened to them: the last line submitted at the prompt, and a bare Ctrl+D.
     */
    private var restartAvailable = false
    private var restartUsed = false
    private val typedLine = StringBuilder()
    private var lastLine = ""
    private var eofTyped = false
    /** Called on any touch so the host moves app focus to this pane and shows the keyboard. */
    var onTapped: (() -> Unit)? = null
    private var touchScroll = TouchScroll(renderer.fontLineSpacing.toFloat().coerceAtLeast(1f))

    /**
     * Change the glyph size, and TELL THE SHELL. A terminal that grows its letters without reporting the new columns
     * and rows leaves the shell drawing to the old width: ls, top and vim wrap in the wrong place or run past the edge,
     * which is what a user gets for zooming in to read. onSizeChanged is where cols and rows are computed and where the
     * PTY is resized, so the size change goes through it with the same width and height - only the metrics moved.
     */
    fun setTextSize(sp: Int) {
        val want = sp.coerceAtLeast(1)
        if (want == textSizeSp) return
        textSizeSp = want
        renderer = TerminalRenderer((want * resources.displayMetrics.scaledDensity).toInt(), Fonts.mono(context))
        touchScroll = TouchScroll(renderer.fontLineSpacing.toFloat().coerceAtLeast(1f))
        if (width > 0 && height > 0) onSizeChanged(width, height, width, height)
        invalidate()
    }
    internal val scrollTop: Int get() = top
    private val gestures by lazy {
        android.view.GestureDetector(context, object : android.view.GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: android.view.MotionEvent) = true
            override fun onFling(e1: android.view.MotionEvent?, e2: android.view.MotionEvent, vx: Float, vy: Float): Boolean {
                val rows = (-vy / (touchScroll.lineHeightPx * 8f)).toInt()
                if (rows != 0) scroll(rows)
                return true
            }
            override fun onScroll(e1: android.view.MotionEvent?, e2: android.view.MotionEvent, dx: Float, dy: Float): Boolean {
                val r = touchScroll.rows(dy)
                // Finger moving down (negative dy) reveals older lines; the shell's alternate screen (vim, less) has no scrollback.
                if (r != 0) scroll(r)
                return true
            }
        })
    }

    override fun onTouchEvent(e: android.view.MotionEvent): Boolean {
        if (e.actionMasked == android.view.MotionEvent.ACTION_DOWN) {
            touchScroll.reset()
            if (!hasFocus()) requestFocus()
            onTapped?.invoke()
        }
        gestures.onTouchEvent(e)
        return true
    }

    private val early = EarlyInput()
    private val readyCheck = Runnable { markShellReady() }

    private val resizeGate = ResizeGate()
    private fun writeShell(sh: TerminalSession, s: String) { resizeGate.onWrite(s, android.os.SystemClock.uptimeMillis()); val b = s.toByteArray(); sh.write(b, 0, b.size) }

    private var holdUntil = 0L
    private var firstTouch = true
    private fun holdInput(ms: Long) {
        if (shell == null) return
        early.hold(); holdUntil = android.os.SystemClock.uptimeMillis() + ms
        ui.removeCallbacks(readyCheck); ui.postDelayed(readyCheck, ms)
    }

    /**
     * Set by the activity: true while the app's focus state says THIS pane owns input. The app state and the real Android
     * focus are two different things (a recomposed pane, a view that is not attached yet), and when they drift apart typed
     * keys land somewhere else with no error anywhere. This is the pane's side of that contract.
     */
    var ownsFocus: () -> Boolean = { false }
    private var claimStart = 0L
    private var claimTries = 0

    /** The activity just gave this pane input: take real Android focus as soon as the view allows, and log the delay. */
    fun claimFocus() {
        claimStart = android.os.SystemClock.uptimeMillis(); claimTries = 0
        ensureFocus()
    }

    /**
     * Not a one-shot ladder. It is re-run when the view attaches and on every focus loss while the pane still owns input,
     * so a pane that appears late or is re-created takes focus back instead of leaving the keys pointed at the editor.
     * The 10 s budget here is deliberately LONGER than the 3000 ms PTY0f demands: the row holds the product to what a person
     * would accept before their first keystroke, while the app keeps trying past it so a slow device still ends up with a
     * working terminal instead of a dead one. Do not make the two numbers match.
     */
    private fun ensureFocus() {
        if (claimStart == 0L) claimStart = android.os.SystemClock.uptimeMillis()
        if (!ownsFocus()) return
        if (isAttachedToWindow && !hasFocus()) requestFocus()
        if (isAttachedToWindow && hasFocus()) {
            val now = android.os.SystemClock.uptimeMillis()
            // t= is the same clock the handoff marker logs, so a row can measure marker -> focus ok and never depend on when
            // the claim started. after= stays for the claim's own budget.
            android.util.Log.i("KeyPort", "term: focus ok after=${now - claimStart} t=$now tries=$claimTries")
            context.getSystemService(android.view.inputmethod.InputMethodManager::class.java)?.restartInput(this)
            return
        }
        if (claimTries++ >= FOCUS_CLAIM_TRIES) {
            android.util.Log.i("KeyPort", "term: focus gave up after=${android.os.SystemClock.uptimeMillis() - claimStart} attached=$isAttachedToWindow focused=${hasFocus()} owner=${ownsFocus()}")
            return
        }
        ui.postDelayed({ ensureFocus() }, FOCUS_CLAIM_STEP_MS)
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        // The pane usually does not exist yet when the activity hands the terminal its input: Ctrl+J sets focus to TERMINAL
        // and calls claimFocus on a term that is still null, so the claim would otherwise start from whatever moment
        // ensureFocus first ran and the delay it logs would not be the handoff's. Attaching while the app already says
        // this pane owns input IS the handoff, so the budget starts here. A pane that attaches without owning input keeps
        // the old path: nothing is claimed or measured until the app gives it input.
        ui.post { if (ownsFocus()) claimFocus() else ensureFocus() }
    }

    override fun onFocusChanged(gain: Boolean, dir: Int, prev: android.graphics.Rect?) {
        super.onFocusChanged(gain, dir, prev)
        if (gain) firstTouch = true
        else if (ownsFocus()) {
            android.util.Log.i("KeyPort", "term: focus lost while owner, taking it back")
            ui.postDelayed({ ensureFocus() }, FOCUS_CLAIM_STEP_MS)
        }
    }

    private fun markShellReady() {
        ui.removeCallbacks(readyCheck)
        if (early.ready) return
        val q = early.markReady()
        val sh = shell
        if (sh != null && q.isNotEmpty()) writeShell(sh, q)
        // THE SHELL IS UP, AND WHOEVER STARTED IT MAY HAVE A COMMAND FOR IT. Run (F5) on a local file opens this pane
        // and has nothing to type into yet; the command waits in the activity until this line runs, and then goes in
        // through sendCommand - the same door a keystroke uses, so it is held and paced exactly like one.
        onShellReady?.invoke()
    }

    private fun sendRaw(s: String) {
        noteTyped(s)
        if (starting) { synchronized(startQueue) { startQueue.append(s) }; return }
        val sh = shell
        if (sh != null) {
            // The soft keyboard resizes the PTY right after the first key: wait for that to settle before typing into the shell.
            if (firstTouch) {
                firstTouch = false
                // The first keys after the pane takes focus are the ones that used to vanish with no trace: record the state
                // they arrived in, so a row that loses a command can say whether it ever reached this pane.
                android.util.Log.i("KeyPort", "term: first input shell=${sh != null} focused=${hasFocus()} ready=${early.ready} held=${holdUntil > android.os.SystemClock.uptimeMillis()}")
                if (early.ready) holdInput(450)
            }
            val now = early.offer(s) ?: return
            writeShell(sh, now)
        } else out.write(s)
    }

    internal val shellReady: Boolean get() = early.ready

    @Volatile private var starting = false
    private val startQueue = StringBuilder()
    private var prepStart = 0L
    @Volatile private var appletsFailed = false
    private var lastCols = 80
    private var lastRows = 24
    // The soft keyboard animates the view through many sizes. The PTY only gets the settled size, and an unchanged
    // cols/rows never sends SIGWINCH (each one makes ash redraw its prompt on a new line).
    private var appliedCols = -1
    private var appliedRows = -1
    private val applyResize = object : Runnable {
        override fun run() {
            if (!resizeGate.hasPending) return
            // A partial line is in the shell: SIGWINCH would split it. Retry right after Enter; the gate lets go after 3 s anyway.
            val sz = (if (shell != null) resizeGate.poll(android.os.SystemClock.uptimeMillis()) else resizeGate.poll(Long.MAX_VALUE))
            if (sz == null) { ui.postDelayed(this, 100); return }
            val c = sz[0]; val r = sz[1]
            if (c == appliedCols && r == appliedRows) return
            appliedCols = c; appliedRows = r
            val sh = shell
            if (sh != null) sh.updateSize(c, r) else emu?.resize(c, r)
            val ch = channel
            if (connected && ch != null) io.execute { runCatching { ch.setPtySize(c, r, 0, 0) } }
        }
    }
    private fun bbPath() = java.io.File(context.applicationInfo.nativeLibraryDir, "libbusybox.so").absolutePath
    private fun appletDir() = java.io.File(context.filesDir.absolutePath, "bin")
    /** True when the first open must unpack busybox applets: do that off the UI thread. */
    private fun needsInstall(): Boolean {
        val bb = bbPath()
        val sh = LocalShell.pickShell({ java.io.File(it).canExecute() }, bb)
        return LocalShell.isBusybox(sh) && !appletsFailed && !LocalShell.appletsReady(bb, appletDir())
    }

    /** Secret of the running local shell; titles that do not carry it cannot start ssh or key. */
    @Volatile private var shimToken = ""
    private fun newToken(): String { val b = ByteArray(16); java.security.SecureRandom().nextBytes(b); return b.joinToString("") { "%02x".format(it) } }

    private fun startShell(cols: Int, rows: Int): Boolean {
        return try {
            val home = context.filesDir.absolutePath
            val cwd = projectPathProvider?.invoke()?.takeIf { java.io.File(it).isDirectory } ?: home
            startedCwd = cwd
            java.io.File(home, "tmp").mkdirs()
            val rc = java.io.File(home, "shrc")
            val bb = java.io.File(context.applicationInfo.nativeLibraryDir, "libbusybox.so").absolutePath
            var sh = LocalShell.pickShell({ java.io.File(it).canExecute() }, bb)
            val applets = java.io.File(home, "bin")
            if (LocalShell.isBusybox(sh)) sh = (if (appletsFailed) null else LocalShell.installApplets(sh, applets)) ?: LocalShell.SYSTEM_SH
            shimToken = newToken(); rc.writeText(LocalShell.rc(LocalShell.isBusybox(sh), shimToken))
            val s = TerminalSession(sh, cwd, LocalShell.args(sh, rc.absolutePath), LocalShell.env(sh, home, rc.absolutePath, applets.absolutePath), 2000, client)
            s.updateSize(cols, rows)
            appliedCols = cols; appliedRows = rows
            val e = s.emulator ?: return false
            early.reset(); resizeGate.reset()
            shell = s; emu = e; title = LocalShell.title(sh)
            ui.postDelayed(readyCheck, 2500)   // fallback when the prompt is never recognised
            true
        } catch (_: Throwable) { false }
    }

    /** Drop the PTY shell and go back to the toy prompt (needed before ssh, which draws into the toy emulator).
     *
     *  [reason] is the caller, and it is logged before anything is torn down. This function used to be silent, and
     *  that silence is why a session that ended when the user typed `key` took a whole investigation to find: the
     *  shell, its scrollback and its working directory were gone, the tab showed a prompt that answered "Unknown
     *  command", and logcat said nothing at all. Every caller names itself now, so the next session that ends
     *  unexpectedly says who ended it. */
    fun leaveShell(reason: String) {
        val s = shell ?: return
        android.util.Log.i("KeyPort", "term: leaveShell($reason) ends the local session")
        ui.removeCallbacks(applyResize)
        shell = null
        runCatching { s.finishIfRunning() }
        val e = emu
        emu = TerminalEmulator(out, e?.mColumns ?: 80, e?.mRows ?: 24, 2000, client)
        title = "local"
        prompt()
    }

    /**
     * Remember what was typed at the prompt, so an exit the user asked for can be told from one that happened to them.
     * Escape sequences (arrows, function keys) are stripped first: their final letter is not text the user typed.
     */
    private fun noteTyped(raw: String) {
        val s = raw.replace(Regex("\u001b\\[[0-9;?]*[A-Za-z]"), "")
        for (ch in s) when {
            ch == '\r' || ch == '\n' -> { lastLine = typedLine.toString().trim(); typedLine.setLength(0) }
            ch == '\u0004' -> eofTyped = typedLine.isEmpty()
            ch == '\u007f' || ch == '\b' -> if (typedLine.isNotEmpty()) typedLine.setLength(typedLine.length - 1)
            ch.code in 32..126 || ch.code > 127 -> typedLine.append(ch)
            else -> { }
        }
    }

    /**
     * The local shell ended, and the screen says so. This is the moment the app used to lie: onSessionFinished called
     * leaveShell, which threw the dead session's buffer away and printed a fresh prompt, so the one sentence that said
     * the shell had died - the library writes "[Process completed (signal N) - press Enter]" into the buffer itself -
     * was deleted, and the prompt that replaced it answered "Unknown command" to every keystroke.
     *
     * The reason is read, not guessed: getExitStatus() is negative for a signal (SIGKILL is -9) and a code otherwise,
     * and an end is deliberate when the user typed exit/logout or a bare Ctrl+D at that prompt. A signal is never
     * deliberate; a typed exit is deliberate whatever its code.
     */
    private fun shellExited(s: TerminalSession) {
        val status = s.exitStatus
        val deliberate = eofTyped || Regex("^(exit|logout)(\\s+\\d+)?$").matches(lastLine)
        val kind = if (status < 0) "signal ${-status}" else "exit code $status"
        val offer = !deliberate && !restartUsed
        val notice = when {
            deliberate -> "shell exited ($kind)"
            offer -> "shell exited ($kind) - press R to restart"
            else -> "shell exited ($kind) - restart offer spent, Ctrl+Shift+` opens a new terminal"
        }
        android.util.Log.i("KeyPort", "term: shell exited kind=$kind deliberate=$deliberate offer=$offer")
        restartAvailable = offer
        lastLine = ""; typedLine.setLength(0); eofTyped = false
        ui.removeCallbacks(applyResize)
        shell = null
        title = notice                     // the header says exactly what the buffer says
        print("\r\n$notice\r\n")
        prompt()
    }

    /**
     * THE PROJECT ROOT MOVED, SO THE SHELL MOVES WITH IT - by starting a new one there, not by typing a cd.
     *
     * A shell started at the project root kept that directory for the life of the session, so after a switch to a child
     * folder the tree and the terminal disagreed: the tree listed the child, and `cat inner.py` in the pane ran in the
     * parent and produced nothing. Proven on a device by reading the shell's own /proc/<pid>/cwd, not inferred from a
     * screenshot.
     *
     * WHY A RESTART AND NOT A cd: a cd is a command the user did not type, and it lands wherever the shell is - a half
     * written line, vim, a REPL, a build. Nothing in a PTY tells an idle prompt from a busy one reliably enough to gate
     * that on, so the choice is between a command that can corrupt their line and a session that starts clean in the
     * right place. VS Code makes the same call for a workspace change. The cost is stated in the pane itself: the
     * scrollback and any foreground process in this pane end, the tab keeps its size, and one line says why.
     *
     * Returns true when a shell was restarted, so the caller can say what happened rather than assume it.
     */
    fun rootMoved(where: String?): Boolean {
        val s = shell ?: return false          // no local shell: nothing to move, the next one starts in the new root
        val c = emu?.mColumns ?: lastCols
        val r = emu?.mRows ?: lastRows
        android.util.Log.i("KeyPort", "term: rootMoved from=$startedCwd to=${where ?: "unavailable"} cols=$c rows=$r")
        leaveShell("rootMoved")                // ends the session and clears the buffer, by name, in the log
        print("project folder moved to /" + (where ?: "?") + " - this shell starts there\r\n")
        if (!startShell(c, r)) {
            android.util.Log.i("KeyPort", "term: rootMoved shell failed")
            print("Could not start a shell here.\r\n"); prompt(); return false
        }
        android.util.Log.i("KeyPort", "term: rootMoved shell started cwd=$startedCwd")
        return true
    }

    /** One fresh shell in the same root, on the user's key. The offer is spent the moment it is used. */
    private fun restartShell() {
        restartAvailable = false
        restartUsed = true
        lastLine = ""; typedLine.setLength(0); eofTyped = false
        val c = emu?.mColumns ?: lastCols
        val r = emu?.mRows ?: lastRows
        if (!startShell(c, r)) {
            android.util.Log.i("KeyPort", "term: shell restart failed")
            print("shell restart failed\r\n"); prompt()
            return
        }
        android.util.Log.i("KeyPort", "term: shell restarted after exit cwd=$startedCwd")
    }

    /**
     * The "shell" toy command: a fresh local shell in the same root, at the pane's current size, when this pane has none.
     *
     * It is the way back from a deliberate exit - the user typed exit and the pane sat at the local prompt with no shell
     * behind it - and it is separate from the one restart offer an unexpected death leaves, which this must neither
     * spend nor revive. One log line per outcome, so a row can name the branch it took rather than infer it from the
     * screen.
     */
    private fun startToyShell() {
        val c = emu?.mColumns ?: lastCols
        val r = emu?.mRows ?: lastRows
        if (!startShell(c, r)) {
            android.util.Log.i("KeyPort", "term: shell toy failed cwd=$startedCwd cols=$c rows=$r")
            print("Could not start a shell here.\r\n"); prompt()
            return
        }
        android.util.Log.i("KeyPort", "term: shell toy started cwd=$startedCwd cols=$c rows=$r")
    }

    /** SSH from the palette or a shortcut: works from the real shell tab too. */
    fun sshConnect(target: String) { ui.post { leaveShell("sshConnect"); connect(target) } }
    /** Shows (generating on first use) the SSH public key without ending a live session, the same as typing `key`. */
    fun showSshKey() { ui.post { showKey(promptAfter = shell == null) } }
    val hasShell: Boolean get() = shell != null
    private var top = 0

    init {
        // The pane draws its text on a canvas, so without this the accessibility tree has an empty View where the
        // terminal is: nothing can read what the terminal shows, not TalkBack and not a QA row.
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
    }

    /**
     * What the terminal shows, as the accessibility layer reads it: the visible region, not the scrollback.
     *
     * The rows drawn are [top] to `top + mRows - 1` of the active buffer, which is the same slice
     * [TerminalRenderer.render] draws and the same one copy mode and the search read, so a row that reads this reads
     * what is on screen. Trailing blank rows are dropped: the screen is taller than its text, and a block of trailing
     * newlines is noise to a reader.
     */
    internal fun visibleText(): String {
        val e = emu ?: return ""
        if (e.mRows <= 0 || e.mColumns <= 0) return ""
        val t = try {
            e.screen.getSelectedText(0, top, e.mColumns - 1, top + e.mRows - 1, true, false)
        } catch (_: Throwable) { return "" }
        var end = t.length
        while (end > 0 && (t[end - 1] == '\n' || t[end - 1] == ' ')) end--
        return t.substring(0, end)
    }

    /** The class name the accessibility tree reports for this pane, so a reader can tell the terminal from its chrome. */
    override fun getAccessibilityClassName(): CharSequence = "app.keyport.ide.TerminalPane"

    /**
     * The node is built when a client asks for it - a uiautomator dump, a TalkBack focus - and never in [onDraw], so
     * this costs nothing per frame and nothing per keystroke. What it costs per query is one copy of the visible
     * region: a screen is `mRows` x `mColumns` characters (24 x 80 by default), so a few KB of chars and one string.
     */
    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        val t = visibleText()
        if (t.isNotEmpty()) info.contentDescription = t
    }

    @Volatile private var session: Session? = null
    @Volatile private var channel: ChannelShell? = null
    @Volatile private var connected = false
    @Volatile private var busy = false
    private val line = StringBuilder()
    private val inbox = ArrayList<ByteArray>()
    private var inboxPosted = false
    private val pendingPrint = StringBuilder()

    // Copy mode (keyboard selection) and scrollback search
    private var copyMode = false
    private var cx = 0
    private var cy = 0
    private var ax = -1
    private var ay = -1
    private var searchTyping: StringBuilder? = null
    private var lastSearch = ""
    private var hint = ""
    private val hintPaint = android.graphics.Paint().apply { color = 0xFFE8BF6A.toInt(); textSize = 13f * ctx.resources.displayMetrics.scaledDensity; isAntiAlias = true; typeface = Typeface.MONOSPACE }
    private var reconnectTarget: String? = null
    // Compose state: the header strip reads this in MainActivity, and a plain @Volatile var never triggers
    // recomposition, so the strip kept showing "local" during a live ssh session (SSH-HEADER frame, run 47132515346).
    var title: String by mutableStateOf("local")

    private val out = object : TerminalOutput() {
        override fun write(data: ByteArray, offset: Int, count: Int) {
            val b = data.copyOfRange(offset, offset + count)
            if (!io.isShutdown) runCatching { io.execute { runCatching { channel?.outputStream?.apply { write(b); flush() } } } }
        }
        override fun titleChanged(oldTitle: String?, newTitle: String?) {}
        override fun onCopyTextToClipboard(text: String?) { copy(text ?: "") }
        override fun onPasteTextFromClipboard() { paste() }
        override fun onBell() {}
        override fun onColorsChanged() { postInvalidate() }
    }

    private val client = object : TerminalSessionClient {
        override fun onTextChanged(s: TerminalSession?) {
            postInvalidate()
            ui.post { onOutput?.invoke() }
            if (!early.ready && s != null && s === shell) ui.post { if (!early.ready && android.os.SystemClock.uptimeMillis() >= holdUntil && PromptCheck.looksReady(s.emulator?.screen?.transcriptText ?: "")) markShellReady() }
        }
        override fun onTitleChanged(s: TerminalSession?) {
            val cmd = LocalShell.shimCommand(s?.title, shimToken) ?: return
            if (s !== shell) return
            // `key` asks to SEE the public key, not to leave the shell, so it prints into the live session the way
            // shell output arrives and the PTY, its scrollback and its working directory all survive. `ssh` does
            // replace the local shell, which is what the user asked for when they typed it.
            if (cmd == "key") { ui.post { showKey(promptAfter = shell == null) }; return }
            // python3 IS RUN IN THIS PROCESS AND MUST NOT REPLACE THE SHELL, which is why it is handled here beside `key`
            // rather than falling through to leaveShell: the shell, its scrollback and its working directory all survive a
            // script run, and the user gets their prompt back.
            if (cmd == "pyv") { ui.post { printPythonVersion() }; return }
            if (cmd.startsWith("py ")) { ui.post { runPythonFile(cmd.removePrefix("py ")) }; return }
            ui.post { leaveShell("shim:$cmd"); run(cmd) }
        }
        override fun onSessionFinished(s: TerminalSession?) { if (s != null && s === shell) ui.post { shellExited(s) } }
        override fun onCopyTextToClipboard(s: TerminalSession?, text: String?) { copy(text ?: "") }
        override fun onPasteTextFromClipboard(s: TerminalSession?) { paste() }
        override fun onBell(s: TerminalSession?) {}
        override fun onColorsChanged(s: TerminalSession?) {}
        override fun onTerminalCursorStateChange(state: Boolean) {}
        override fun getTerminalCursorStyle(): Int? = null
        override fun logError(tag: String?, message: String?) {}
        override fun logWarn(tag: String?, message: String?) {}
        override fun logInfo(tag: String?, message: String?) {}
        override fun logDebug(tag: String?, message: String?) {}
        override fun logVerbose(tag: String?, message: String?) {}
        override fun logStackTraceWithMessage(tag: String?, message: String?, e: Exception?) {}
        override fun logStackTrace(tag: String?, e: Exception?) {}
    }

    init { isFocusable = true; isFocusableInTouchMode = true }

    /** Text from the soft keyboard / IME: same path as hardware keys, so one pane owns all input. */
    fun typeText(t: CharSequence) {
        // The IME can still be bound to this pane while an overlay is drawn on top of it. Every IME commit comes through here,
        // so input that arrives while the app says this pane does not own input is dropped here - and said out loud, because a
        // silent drop is how a command typed over Settings ends up running in the shell with nothing in the log.
        if (!ownsFocus()) { android.util.Log.i("KeyPort", "term: dropped ${t.length} IME chars, pane does not own input"); return }
        if (busy && !connected && shell == null) return
        val s = t.toString()
        var i = 0
        while (i < s.length) {
            val cp = s.codePointAt(i)
            i += Character.charCount(cp)
            when (cp) {
                '\n'.code, '\r'.code -> onKey(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ENTER))
                else -> {
                    top = 0
                    val str = String(Character.toChars(cp))
                    if (connected || shell != null) sendRaw(str) else { line.append(str); print(str) }
                }
            }
        }
        invalidate()
    }

    override fun onCheckIsTextEditor(): Boolean = true

    override fun onCreateInputConnection(attrs: android.view.inputmethod.EditorInfo): android.view.inputmethod.InputConnection {
        attrs.inputType = android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or android.text.InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
        attrs.imeOptions = android.view.inputmethod.EditorInfo.IME_FLAG_NO_FULLSCREEN or android.view.inputmethod.EditorInfo.IME_FLAG_NO_EXTRACT_UI
        return object : android.view.inputmethod.BaseInputConnection(this, false) {
            private var composing = ""
            override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean { composing = ""; if (text != null) typeText(text); return true }
            override fun setComposingText(text: CharSequence?, newCursorPosition: Int): Boolean { composing = text?.toString() ?: ""; return true }
            override fun finishComposingText(): Boolean { if (composing.isNotEmpty()) typeText(composing); composing = ""; return true }
            override fun deleteSurroundingText(before: Int, after: Int): Boolean {
                repeat(maxOf(before, 1)) { onKey(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL)) }
                return true
            }
            override fun sendKeyEvent(event: KeyEvent): Boolean { if (event.action == KeyEvent.ACTION_DOWN) onKey(event); return true }
        }
    }

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) {
        val cols = (w / renderer.fontWidth).toInt().coerceAtLeast(10)
        val rows = (h / renderer.fontLineSpacing).coerceAtLeast(3)
        lastCols = cols; lastRows = rows
        val e = emu
        if (e == null) {
            appliedCols = cols; appliedRows = rows
            if (needsInstall()) {
                starting = true
                prepStart = android.os.SystemClock.uptimeMillis()
                android.util.Log.i("KeyPort", "term: preparing shell")
                emu = TerminalEmulator(out, cols, rows, 2000, client)
                print("KeyPort: preparing shell...\r\n")
                val bb = bbPath(); val dir = appletDir()
                io.execute {
                    val ok = LocalShell.installApplets(bb, dir) != null
                    ui.post {
                        starting = false
                        if (!ok) appletsFailed = true
                        if (shell == null && !connected) {
                            val startedOk = startShell(lastCols, lastRows)
                            if (startedOk) {
                                val q = synchronized(startQueue) { val t = startQueue.toString(); startQueue.setLength(0); t }
                                android.util.Log.i("KeyPort", "term: shell started ok=true queued=${q.length} after=${android.os.SystemClock.uptimeMillis() - prepStart}")
                                if (q.isNotEmpty()) sendRaw(q)
                            }
                            else {
                                android.util.Log.i("KeyPort", "term: shell started ok=false queued=0 after=${android.os.SystemClock.uptimeMillis() - prepStart}")
                                synchronized(startQueue) { startQueue.setLength(0) }
                                if (emu == null) emu = TerminalEmulator(out, lastCols, lastRows, 2000, client)
                                print("KeyPort terminal. Type 'help'.\r\n")
                                prompt()
                            }
                        } else {
                            // A shell (or an ssh link) already took over while the applets unpacked:
                            // drop what was queued for the new shell so it cannot flush into a later one.
                            synchronized(startQueue) { startQueue.setLength(0) }
                        }
                    }
                }
            } else if (!startShell(cols, rows)) {
                emu = TerminalEmulator(out, cols, rows, 2000, client)
                print("KeyPort terminal. Type 'help'.\r\n")
                prompt()
            }
        } else {
            resizeGate.request(cols, rows)
            if (shell != null && (ow != w || oh != h)) { firstTouch = false; holdInput(450) }
            ui.removeCallbacks(applyResize)
            if (shell != null) ui.postDelayed(applyResize, 250) else applyResize.run()
        }
    }

    override fun onDraw(c: Canvas) {
        val e = emu ?: return
        if (copyMode) {
            val sy1: Int; val sy2: Int; val sx1: Int; val sx2: Int
            if (ay >= 0 || ax >= 0) {
                val startFirst = ay < cy || (ay == cy && ax <= cx)
                sx1 = if (startFirst) ax else cx; sy1 = if (startFirst) ay else cy
                sx2 = if (startFirst) cx else ax; sy2 = if (startFirst) cy else ay
            } else { sx1 = cx; sx2 = cx; sy1 = cy; sy2 = cy }
            renderer.render(e, c, top, sy1, sy2, sx1, sx2)
        } else renderer.render(e, c, top, -1, -1, -1, -1)
        val msg = searchTyping?.let { "Search: $it\u2588  (Enter find, Esc cancel)" } ?: if (copyMode) hint else ""
        if (msg.isNotEmpty()) {
            val y = height - 6f
            val p = android.graphics.Paint().apply { color = 0xCC000000.toInt() }
            c.drawRect(0f, y - hintPaint.textSize - 4f, width.toFloat(), height.toFloat(), p)
            c.drawText(msg, 6f, y, hintPaint)
        }
    }

    /**
     * RUNS A PYTHON FILE IN THE APP'S OWN INTERPRETER, and says so plainly: this is in-process, not a process.
     *
     * Chaquopy ships Python as a native library with no standalone binary, so there is no `python3` on PATH to exec. The
     * shell function hands the path here through the same token channel `ssh` and `key` use, and keyport_run.py runs the
     * file with __name__ == '__main__' while handing every write back to this pane as it happens - so a script that prints
     * for ten seconds shows ten seconds of output, and one that hangs looks hung instead of blank.
     *
     * WHAT IT COSTS, SAID HERE SO NOBODY DISCOVERS IT BY SURPRISE: no pipes, no redirection and no `$?` in the shell. The
     * shell function refuses those forms before it emits anything, so the refusal is a sentence the user reads rather than
     * a redirect that quietly did nothing.
     */
    private fun runPythonFile(path: String) {
        val full = if (path.startsWith("/")) path else java.io.File(startedCwd, path).absolutePath
        print("python3 $path\r\n")
        Thread {
            val write = java.util.function.Consumer<String> { chunk ->
                val crlf = chunk.replace("\r\n", "\n").replace("\n", "\r\n")
                ui.post { print(crlf) }
            }
            val code = try {
                com.chaquo.python.Python.getInstance().getModule("keyport_run")
                    .callAttr("run", full, com.chaquo.python.PyObject.fromJava(write)).toInt()
            } catch (t: Throwable) {
                ui.post { print("python3: " + (t.message ?: t.javaClass.simpleName) + "\r\n") }
                -1
            }
            ui.post { print("[exit $code]\r\n") }
        }.start()
    }

    /** The real interpreter's version, from the interpreter - not a constant this app wrote down. */
    private fun printPythonVersion() {
        val v = runCatching {
            com.chaquo.python.Python.getInstance().getModule("sys").get("version").toString().trim()
        }.getOrElse { "python3: the interpreter is not available (" + (it.message ?: it.javaClass.simpleName) + ")" }
        print(v + "\r\n")
    }

    private fun print(s: String) {
        val e = emu ?: run { pendingPrint.append(s); return }
        val b = s.toByteArray()
        e.append(b, b.size)
        top = 0
        invalidate()
    }

    private fun prompt() = print("\u001b[32mkeyport\u001b[0m$ ")

    private fun copy(t: String) {
        (context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager)
            .setPrimaryClip(ClipData.newPlainText("KeyPort", t))
    }

    fun paste() {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val t = cm.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString() ?: return
        if (shell != null) sendRaw(t.replace("\r\n", "\r").replace('\n', '\r')) else if (connected) emu?.paste(t) else { line.append(t.replace("\n", " ")); print(t.replace("\n", " ")) }
    }

    fun onKey(ev: KeyEvent): Boolean {
        val e = emu ?: return true
        val ctrl = ev.isCtrlPressed
        val alt = ev.isAltPressed
        val shift = ev.isShiftPressed
        val kc = ev.keyCode
        if (kc == KeyEvent.KEYCODE_SHIFT_LEFT || kc == KeyEvent.KEYCODE_SHIFT_RIGHT ||
            kc == KeyEvent.KEYCODE_CTRL_LEFT || kc == KeyEvent.KEYCODE_CTRL_RIGHT ||
            kc == KeyEvent.KEYCODE_ALT_LEFT || kc == KeyEvent.KEYCODE_ALT_RIGHT) return true
        if (copyMode) return copyKey(ev)
        // Ctrl+Shift+Space is the Android input-method switch on many keyboards, so Ctrl+Shift+M (mark) also enters copy mode.
        if (ctrl && shift && (kc == KeyEvent.KEYCODE_SPACE || kc == KeyEvent.KEYCODE_F || kc == KeyEvent.KEYCODE_M)) { enterCopyMode(kc == KeyEvent.KEYCODE_F); return true }
        if (shift && kc == KeyEvent.KEYCODE_PAGE_UP) { scroll(-e.mRows / 2); return true }
        if (shift && kc == KeyEvent.KEYCODE_PAGE_DOWN) { scroll(e.mRows / 2); return true }
        if (ctrl && shift && kc == KeyEvent.KEYCODE_V) { paste(); return true }
        if (ctrl && shift && kc == KeyEvent.KEYCODE_C) { copy(e.screen.transcriptText); return true }
        if (!connected && shell == null) return localKey(ev)
        top = 0
        var mod = 0
        if (ctrl) mod = mod or KeyHandler.KEYMOD_CTRL
        if (alt) mod = mod or KeyHandler.KEYMOD_ALT
        if (shift) mod = mod or KeyHandler.KEYMOD_SHIFT
        val code = KeyHandler.getCode(kc, mod, e.isCursorKeysApplicationMode, e.isKeypadApplicationMode)
        if (code != null) { sendRaw(code); return true }
        var u = ev.getUnicodeChar(ev.metaState and (KeyEvent.META_CTRL_MASK or KeyEvent.META_ALT_MASK).inv())
        if (u == 0) return true
        if (ctrl) {
            u = when {
                u in 'a'.code..'z'.code -> u - 'a'.code + 1
                u in 'A'.code..'Z'.code -> u - 'A'.code + 1
                u == '['.code -> 27
                u == '\\'.code -> 28
                u == ']'.code -> 29
                u == ' '.code -> 0
                else -> u
            }
        }
        val s = String(Character.toChars(u))
        sendRaw(if (alt) "\u001b$s" else s)
        return true
    }

    val isConnected: Boolean get() = connected

    /** Local-prompt line being typed (for tests). */
    internal val pendingLine: String get() = line.toString()

    /** Type [cmd] and Enter into the connected shell. False when there is no SSH session. */
    /**
     * Stop whatever is running: the byte a Ctrl+C key press sends (0x03), straight to the session.
     *
     * A PHONE HAS NO CTRL KEY, so "stop that command" had no way in from the palette or the menu - the only route was the
     * keyboard's own on-screen Ctrl, when it has one. This writes the byte rather than the text "^C" because the terminal driver,
     * not the shell, is what turns it into a signal; and it does NOT append a Return, because the point is to interrupt the line
     * the reader is in the middle of, not to submit it.
     *
     * False when there is no session to interrupt, so the caller can say so instead of appearing to work.
     */
    fun interrupt(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0003")
        invalidate()
        return true
    }

    /**
     * Terminal: Send EOF - the Ctrl+D a phone has no key for. 0x04 is what a terminal driver turns into end-of-input
     * (a shell exits at it, a here-doc or a REPL such as Python ends its input with it), so the control byte goes
     * through sendRaw and no Return is appended: the byte is the line discipline's EOF, not text followed by Enter.
     * False when neither a shell nor a connected session exists, so the palette can say so.
     */
    fun sendEof(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0004")
        invalidate()
        return true
    }

    /**
     * Terminal: Send Tab - the Tab key a phone software keyboard does not have. A terminal driver reads 0x09 as Tab,
     * which is the shell's completion key and a REPL's indent key, so the literal tab goes through sendRaw with no
     * Return after it. False with neither a shell nor a connected session, so the palette can say so.
     */
    fun sendTab(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\t")
        invalidate()
        return true
    }

    /**
     * Terminal: Send Escape - the Esc a phone keyboard does not have. 0x1b is what a program in the terminal reads as
     * Escape (leave insert mode in vim, back out of a menu, dismiss a prompt), so the control byte goes through
     * sendRaw with no Return after it. False with neither a shell nor a connected session.
     */
    fun sendEsc(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u001b")
        invalidate()
        return true
    }

    /**
     * Terminal: Cursor Up/Down/Left/Right - the four arrow keys a phone keyboard does not have. A terminal application
     * reads them as the standard CSI sequences (ESC [ A/B/C/D): Up/Down recall the shell's history and move between
     * rows, Left/Right move the cursor for editing a command. Exactly one sequence goes through sendRaw with no Return.
     * False with neither a shell nor a connected session (or an unknown direction), so the palette can say so.
     */
    fun sendCursor(direction: Char): Boolean {
        if (!connected && shell == null) return false
        val seq = when (direction) {
            'U' -> "\u001b[A"
            'D' -> "\u001b[B"
            'R' -> "\u001b[C"
            'L' -> "\u001b[D"
            else -> return false
        }
        sendRaw(seq)
        invalidate()
        return true
    }

    /**
     * Terminal: Home / End - move the cursor to the start or end of the current terminal line, another pair of keys a
     * phone keyboard does not have. Sends the standard Home/End CSI sequence (ESC [ H / ESC [ F) through sendRaw with
     * no Return; false with neither a shell nor a connected session.
     */
    fun sendEdge(end: Boolean): Boolean {
        if (!connected && shell == null) return false
        sendRaw(if (end) "\u001b[F" else "\u001b[H")
        invalidate()
        return true
    }

    /**
     * Terminal: Clear Screen - the Ctrl+L key a phone keyboard does not have. 0x0c is the form feed a readline shell
     * treats as clear-and-redraw (and many REPLs honour); it goes through sendRaw with no Return. False with neither a
     * shell nor a connected session.
     */
    fun sendClear(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u000c")
        invalidate()
        return true
    }

    /** Terminal: Delete Previous Word - the Ctrl+W readline key (0x17) a phone keyboard lacks, sent via sendRaw. */
    fun sendKillWord(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0017")
        invalidate()
        return true
    }

    /**
     * Terminal: Beginning of Line - the Ctrl+A readline key (0x01). The palette already had Home, which sends the Home
     * KEY SEQUENCE; a shell whose readline does not bind that sequence (or a program with its own line editor) only
     * answers the control character, so both routes exist. False with no shell/SSH session.
     */
    fun sendLineStart(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0001")
        invalidate()
        return true
    }

    /** Terminal: End of Line - the Ctrl+E readline key (0x05), the other half of [sendLineStart]. */
    fun sendLineEnd(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0005")
        invalidate()
        return true
    }

    /**
     * Terminal: Suspend the Foreground Job - the Ctrl+Z key (0x1A) that stops the running command and hands the prompt
     * back, the way a shell does. On a phone a command that hangs otherwise leaves the reader with the interrupt (which
     * kills it) or closing the tab (which loses the session); suspending keeps it and lets it be resumed with `fg`.
     * False with no shell/SSH session.
     */
    fun sendSuspend(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u001a")
        invalidate()
        return true
    }

    /**
     * Terminal: Yank - the Ctrl+Y readline key (0x19) that puts back what Ctrl+U, Ctrl+K or Ctrl+W just killed. The
     * kill ring lives in the shell, so the pane only has to send the byte; on a phone, undoing a kill without retyping
     * the command is the whole point. False with no shell/SSH session.
     */
    fun sendYank(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0019")
        invalidate()
        return true
    }

    /**
     * Terminal: Delete to End of Line - the Ctrl+K readline key (0x0B) that kills from the cursor to the end of the
     * line being typed. Ctrl+U discards the whole line and Ctrl+W one word; on a phone, fixing the tail of a long
     * command without retyping its head is the case this covers. False with no shell/SSH session.
     */
    fun sendKillToEnd(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u000b")
        invalidate()
        return true
    }

    /** Terminal: Clear Input Line - the Ctrl+U readline key (0x15) that discards the line being typed. */
    fun sendKillLine(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0015")
        invalidate()
        return true
    }

    /**
     * Terminal: Reverse History Search - the Ctrl+R readline key (0x12) that starts an incremental search through
     * the shell's command history. The byte goes through sendRaw with no Return; the reader types the search text next
     * in the terminal and Enter accepts (Ctrl+C cancels via the interrupt command). False with no shell/SSH session.
     */
    fun sendHistorySearch(): Boolean {
        if (!connected && shell == null) return false
        sendRaw("\u0012")
        invalidate()
        return true
    }

    fun sendCommand(cmd: String): Boolean {
        if (!connected && shell == null) return false
        top = 0
        sendRaw(cmd.replace("\r", "").replace("\n", " ") + "\r")
        invalidate()
        return true
    }

    /** Last [max] rows of screen + scrollback, oldest first. */
    fun recentLines(max: Int): List<String> {
        val e = emu ?: return emptyList()
        val lo = -e.screen.activeTranscriptRows
        val hi = e.mRows - 1
        val start = maxOf(lo, hi - max + 1)
        return (start..hi).map { rowText(it) }
    }

    fun startCopyMode() = enterCopyMode(false)
    internal val inCopyMode: Boolean get() = copyMode
    var onNotice: ((String) -> Unit)? = null
    /**
     * Called on the UI thread after output lands in the terminal. A debug session started in here watches this for
     * pdb's first prompt, because the prompt arrives on its own: the key path alone would only notice it on the next
     * keypress, and a row that pressed Ctrl+F5 and stopped would read "no pdb line" and call a live session dead.
     * One callback per chunk of output, never a log line.
     */
    var onOutput: (() -> Unit)? = null
    /** Called once the shell is up: a run that opened this pane sends its command here. */
    var onShellReady: (() -> Unit)? = null

    private fun enterCopyMode(search: Boolean) {
        val e = emu ?: return
        copyMode = true
        cx = e.cursorCol.coerceAtLeast(0); cy = e.cursorRow.coerceAtLeast(0)
        ax = -1; ay = -1
        hint = "COPY: arrows move, Space/v select, Enter/y copy, / search, n/N next/prev, g/G top/end, Esc exit"
        if (search) searchTyping = StringBuilder()
        ensureVisible(); invalidate()
    }

    private fun exitCopyMode() { copyMode = false; searchTyping = null; ax = -1; ay = -1; top = 0; invalidate() }

    private fun ensureVisible() {
        val e = emu ?: return
        if (cy < top) top = cy
        if (cy > top + e.mRows - 1) top = cy - e.mRows + 1
    }

    private fun rowText(y: Int): String {
        val e = emu ?: return ""
        return try { e.screen.getSelectedText(0, y, e.mColumns, y) ?: "" } catch (_: Throwable) { "" }
    }

    /** Find [q] (case-insensitive) starting after the cursor in direction [dir] (+1 / -1), wrapping once. */
    private fun search(q: String, dir: Int) {
        val e = emu ?: return
        if (q.isEmpty()) return
        val lo = -e.screen.activeTranscriptRows
        val hi = e.mRows - 1
        val total = hi - lo + 1
        var y = cy
        var startX = if (dir > 0) cx + 1 else cx - 1
        for (n in 0..total) {
            val s = rowText(y)
            val idx = if (dir > 0) s.indexOf(q, startX.coerceAtLeast(0), ignoreCase = true)
                      else (if (startX < 0) -1 else s.lastIndexOf(q, startX, ignoreCase = true))
            if (idx >= 0) {
                cy = y; cx = idx; ax = idx + q.length - 1; ay = y
                ensureVisible(); hint = "match line ${y - lo + 1}   n next  N prev  Esc exit"; invalidate(); return
            }
            y += dir
            if (y > hi) y = lo
            if (y < lo) y = hi
            startX = if (dir > 0) 0 else Int.MAX_VALUE / 2
        }
        hint = "no match for \"$q\""; invalidate()
    }

    private fun copyKey(ev: KeyEvent): Boolean {
        val e = emu ?: return true
        val kc = ev.keyCode
        val st = searchTyping
        if (st != null) {
            when (kc) {
                KeyEvent.KEYCODE_ESCAPE -> searchTyping = null
                KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> { searchTyping = null; lastSearch = st.toString(); ax = -1; ay = -1; search(lastSearch, 1) }
                KeyEvent.KEYCODE_DEL -> if (st.isNotEmpty()) TextOps.dropLastCodePoint(st)
                else -> { val u = ev.unicodeChar; if (u >= 32 && !ev.isCtrlPressed) st.append(String(Character.toChars(u))) }
            }
            invalidate(); return true
        }
        val lo = -e.screen.activeTranscriptRows
        val hi = e.mRows - 1
        when (kc) {
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_Q -> { exitCopyMode(); return true }
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_H -> cx = (cx - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_L -> cx = (cx + 1).coerceAtMost(e.mColumns - 1)
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> cy = (cy - 1).coerceAtLeast(lo)
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> cy = (cy + 1).coerceAtMost(hi)
            KeyEvent.KEYCODE_PAGE_UP -> cy = (cy - e.mRows / 2).coerceAtLeast(lo)
            KeyEvent.KEYCODE_PAGE_DOWN -> cy = (cy + e.mRows / 2).coerceAtMost(hi)
            KeyEvent.KEYCODE_MOVE_HOME, KeyEvent.KEYCODE_0 -> cx = 0
            KeyEvent.KEYCODE_MOVE_END -> cx = e.mColumns - 1
            KeyEvent.KEYCODE_G -> { if (ev.isShiftPressed) cy = hi else cy = lo }
            KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_V -> { if (ax >= 0 || ay >= 0) { ax = -1; ay = -1 } else { ax = cx; ay = cy } }
            KeyEvent.KEYCODE_SLASH -> searchTyping = StringBuilder()
            KeyEvent.KEYCODE_N -> if (lastSearch.isNotEmpty()) search(lastSearch, if (ev.isShiftPressed) -1 else 1)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_Y -> {
                val (x1, y1, x2, y2) = if (ay >= 0 || ax >= 0) {
                    val first = ay < cy || (ay == cy && ax <= cx)
                    if (first) listOf(ax, ay, cx, cy) else listOf(cx, cy, ax, ay)
                } else listOf(0, cy, e.mColumns, cy)
                val txt = try { e.screen.getSelectedText(x1, y1, x2, y2) ?: "" } catch (_: Throwable) { "" }
                copy(txt.trimEnd())
                exitCopyMode()
                print("")
                hintFlash("copied ${txt.trim().length} chars")
                return true
            }
        }
        ensureVisible(); invalidate()
        return true
    }

    private fun hintFlash(s: String) { android.util.Log.i("KeyPort", "term: $s"); onNotice?.invoke(s) }

    /**
     * Terminal: Scroll to the Top / Bottom of the scrollback - the two ends of a long log, which on a phone are a very
     * long fling away. The pane's own [top] offset is the scroll position (negative is further back), so the top end is
     * the whole transcript and the bottom end is the live screen. False with no session, like the other commands here.
     */
    fun scrollToTop(): Boolean {
        val e = emu ?: return false
        top = -e.screen.activeTranscriptRows
        invalidate()
        return true
    }

    fun scrollToBottom(): Boolean {
        if (emu == null) return false
        top = 0
        invalidate()
        return true
    }

    private fun scroll(d: Int) {
        val e = emu ?: return
        top = (top + d).coerceIn(-e.screen.activeTranscriptRows, 0)
        invalidate()
    }

    private fun localKey(ev: KeyEvent): Boolean {
        if (busy) return true
        when (ev.keyCode) {
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                val cmd = line.toString().trim(); line.setLength(0)
                print("\r\n")
                if (restartAvailable && cmd.isEmpty()) { restartShell(); return true }
                val rt = reconnectTarget
                if (cmd.isEmpty() && rt != null) { reconnectTarget = null; connect(rt); return true }
                run(cmd)
            }
            KeyEvent.KEYCODE_DEL -> if (line.isNotEmpty()) { TextOps.dropLastCodePoint(line); print("\b \b") }
            else -> {
                if (ev.isCtrlPressed && ev.keyCode == KeyEvent.KEYCODE_U) {
                    print("\b \b".repeat(line.length)); line.setLength(0); return true
                }
                if (ev.isCtrlPressed || ev.isAltPressed) return true
                val u = ev.unicodeChar
                // R takes the restart offer the notice names; the prompt is empty here, so nothing typed is lost.
                if (restartAvailable && line.isEmpty() && (u == 'r'.code || u == 'R'.code)) { restartShell(); return true }
                if (u >= 32) { val s = String(Character.toChars(u)); line.append(s); print(s) }
            }
        }
        return true
    }

    private fun run(cmd: String) {
        val parts = cmd.split(Regex("\\s+")).filter { it.isNotEmpty() }
        when (parts.firstOrNull()) {
            null -> prompt()
            "help" -> { print(
                "ssh user@host[:port]  connect (key login only)\r\n" +
                "ssh                   reconnect to last target\r\n" +
                "key                   show + copy public key\r\n" +
                "forget                forget pinned host key of last target\r\n" +
                "shell                 start a local shell in this folder\r\n" +
                "Ctrl+Shift+V paste, Ctrl+Shift+C copy screen, Shift+PgUp/PgDn scroll\r\n" +
                "Ctrl+Shift+Space select/copy mode, Ctrl+Shift+F search scrollback\r\n" +
                "Ctrl+Shift+` new terminal, Ctrl+PgUp/PgDn switch, Ctrl+Shift+W close\r\n" +
                "Ctrl+` returns to the editor\r\n"); prompt() }
            "key" -> showKey()
            "forget" -> {
                vault.lastTarget()?.let { vault.forgetHostKey(it.substringAfter("@")) }
                print("Host key forgotten.\r\n"); prompt()
            }
            "shell" -> {
                if (shell != null) {
                    // Unreachable from the prompt - the PTY owns the keys while a shell is alive - but the command must
                    // never start a second shell if some future path reaches the dispatcher: two shells would be two
                    // readers on one emulator.
                    android.util.Log.i("KeyPort", "term: shell toy refused, shell already alive")
                    print("A shell is already running here.\r\n"); prompt()
                } else startToyShell()
            }
            "ssh" -> {
                val t = parts.getOrNull(1) ?: vault.lastTarget()
                if (t == null) { print("Usage: ssh user@host[:port]\r\n"); prompt() } else connect(t)
            }
            else -> { print("Unknown command: ${parts[0]}. Type help.\r\n"); prompt() }
        }
    }

    /** Shows (generating on first use) the SSH public key. [promptAfter] draws the KeyPort prompt after it, which
     *  only the toy prompt needs: in a live shell the shell owns the prompt, and a second one printed by the app
     *  would say the shell had been replaced when it had not. */
    fun showKey(promptAfter: Boolean = true) {
        busy = true
        print(if (vault.hasKey()) "" else "Generating RSA 3072 key (takes a few seconds)...\r\n")
        Thread {
            try {
                val pub = vault.publicKey() ?: vault.generate()
                ui.post {
                    copy(pub)
                    print("Public key (copied). Append it to ~/.ssh/authorized_keys on the server:\r\n$pub\r\n")
                    busy = false; if (promptAfter) prompt()
                }
            } catch (t: Throwable) {
                ui.post { print("Key generation failed: ${t.message}\r\n"); busy = false; if (promptAfter) prompt() }
            }
        }.start()
    }

    private fun connect(targetIn: String) {
        // A second connect must not leak the first session: two reader threads would both write to the emulator.
        runCatching { channel?.disconnect() }; channel = null
        runCatching { session?.disconnect() }; session = null
        connected = false
        // target: user@host[:port] ; bare host/IP uses DEFAULT user part if known
        var target = targetIn
        if (!target.contains("@")) {
            val u = vault.lastTarget()?.substringBefore("@", "")
            if (u.isNullOrEmpty()) {
                print("Need a user: ssh user@${target}\r\n"); prompt(); return
            }
            target = "$u@$target"
        }
        val st = SshTarget.parse(target)
        if (st == null) { print("${SshTarget.USAGE}\r\n"); prompt(); return }
        val user = st.user
        val host = st.host
        val port = st.port
        val hostPort = st.hostPort
        busy = true
        print("Connecting to $user@$hostPort ...\r\n")
        android.util.Log.i("KeyPort", "ssh: connecting")
        val cols = emu?.mColumns ?: 80
        val rows = emu?.mRows ?: 24
        Thread {
            try {
                if (!vault.hasKey()) {
                    ui.post { print("No key yet, generating...\r\n") }
                    vault.generate()
                }
                val priv = vault.privateKeyBytes()!!
                val jsch = JSch()
                jsch.addIdentity("keyport", priv, vault.publicKey()?.toByteArray(), null)
                val s = jsch.getSession(user, host, port)
                jsch.hostKeyRepository = HostPin(vault, hostPort, jsch) { fp -> ui.post { print("New host key pinned: $fp\r\n") } }
                s.setConfig("StrictHostKeyChecking", "yes")
                s.setConfig("PreferredAuthentications", "publickey")
                s.setServerAliveInterval(20000)
                session = s
                s.connect(15000)
                val ch = s.openChannel("shell") as ChannelShell
                ch.setPtyType("xterm-256color")
                ch.setPtySize(cols, rows, 0, 0)
                ch.connect(10000)
                channel = ch
                vault.saveTarget("$user@$hostPort")
                android.util.Log.i("KeyPort", "ssh: shell open")
                ui.post { connected = true; busy = false; title = "$user@$hostPort"; print("Connected.\r\n") }
                val inp = ch.inputStream
                val buf = ByteArray(8192)
                while (true) {
                    val n = inp.read(buf)
                    if (n < 0) break
                    val chunk = buf.copyOf(n)
                    synchronized(inbox) { inbox.add(chunk); if (inboxPosted) return@synchronized; inboxPosted = true
                        ui.post {
                            val all = synchronized(inbox) { val l = ArrayList(inbox); inbox.clear(); inboxPosted = false; l }
                            for (c in all) emu?.append(c, c.size)
                            top = 0; invalidate()
                            onOutput?.invoke()
                        } }
                }
            } catch (t: Throwable) {
                ui.post {
                    val m = t.message ?: t.javaClass.simpleName
                    android.util.Log.e("KeyPort", "ssh: failed: ${t.javaClass.simpleName}")
                    print("\u001b[31mFailed: $m\u001b[0m\r\n")
                    if (m.contains("changed", true)) print("\u001b[31mHOST KEY CHANGED for $hostPort. Refusing to connect. If you reinstalled the server, run: forget\u001b[0m\r\n")
                    if (m.contains("Auth", true)) print("Server rejected the key. Run 'key' and add it to authorized_keys.\r\n")
                }
            }
            ui.post {
                val was = connected
                connected = false; busy = false; title = "local"
                runCatching { channel?.disconnect(); session?.disconnect() }
                channel = null; session = null
                if (was) {
                    reconnectTarget = vault.lastTarget()
                    print("\r\n[connection closed]\r\n")
                    if (reconnectTarget != null) print("Press Enter to reconnect to $reconnectTarget\r\n")
                }
                prompt()
            }
        }.start()
    }

    /** Decoder for the link input stream: a letter can arrive split across two chunks. */
    private val linkUtf8 = LinkUtf8()

    /** Text a link chunk decoded to. The unit test that proves a letter split across two chunks survives reads it here. */
    internal var linkTextForTest: ((String) -> Unit)? = null

    /** Bytes from the paired terminal phone: into the shell (or the ssh channel) exactly like typed keys. */
    fun linkInput(b: ByteArray) {
        android.util.Log.i("KeyPort", "link-input starting=$starting shell=${shell != null} len=${b.size}")
        val t = linkUtf8.decode(b)
        linkTextForTest?.invoke(t)
        if (starting) { synchronized(startQueue) { startQueue.append(t) }; return }
        val sh = shell
        if (sh != null) { val now = early.offer(t); if (now != null) writeShell(sh, now) }
        else out.write(t)
    }

    /** A link session ended or a new one started: drop any half character the last one left behind. */
    fun linkInputReset() { linkUtf8.reset() }

    /** While a second screen is attached it owns the PTY size (it is the one showing the terminal). */
    fun linkResize(cols: Int, rows: Int) {
        runCatching { shell?.updateSize(cols, rows) }
    }

    /** A snapshot of the visible screen for the paired phone (text + cursor; colors in a later version). */
    fun linkScreen(): LinkProtocol.Screen {
        val e = emu
        val rows = e?.mRows ?: 24
        val cols = e?.mColumns ?: 80
        val lines = (0 until rows).map { y -> try { e!!.screen.getSelectedText(0, y, cols, y) ?: "" } catch (_: Throwable) { "" } }
        val cc = runCatching { e!!.cursorCol }.getOrDefault(0)
        val cr = runCatching { e!!.cursorRow }.getOrDefault(0)
        return LinkProtocol.Screen(cols, rows, cc, cr, title, lines)
    }

    /** Closes the SSH session. Called from Activity.onDestroy. */
    fun shutdown() {
        ui.removeCallbacks(applyResize)
        runCatching { shell?.finishIfRunning() }
        runCatching { channel?.disconnect(); session?.disconnect() }
        channel = null; session = null; connected = false
        io.shutdownNow()
    }
}
