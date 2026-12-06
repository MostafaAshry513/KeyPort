package app.keyport.ide

import android.view.KeyEvent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * The HEAD side of a working-tree diff. Every case is an answer the pane can show: a text, a path git has never
 * seen, a blob git calls binary, or a reason there is no git here. The pane never shows an empty diff for a failure.
 */
sealed class DiffBase {
    class Text(val text: String) : DiffBase()
    object NotInHead : DiffBase()
    object Binary : DiffBase()
    class Unavailable(val reason: String) : DiffBase()
}

/**
 * State of the read-only diff pane: the rows for one file, where the view is scrolled, and the keys that move it.
 *
 * [head] runs off the UI thread and returns the text git has in HEAD for [path]; [buffer] is the live editor text,
 * so a refresh always diffs what is on screen against HEAD. Keys: j/k or up/down scroll, PgUp/PgDn, Home/End,
 * h/l or left/right pan a line wider than the screen, n next change, N previous change, Ctrl+R re-reads HEAD,
 * Esc or q closes.
 */
class DiffViewState(
    val title: String,
    val path: String?,
    private val head: () -> DiffBase,
    private val buffer: () -> String,
    private val context: Int = WorkingDiffBuilder.DEFAULT_CONTEXT,
) {
    var diff by mutableStateOf<WorkingDiff?>(null)
        private set
    var status by mutableStateOf("Reading HEAD...")
        private set
    var top by mutableIntStateOf(0)
    var col by mutableIntStateOf(0)   // horizontal pan in characters, for a line wider than the screen
    var rows by mutableIntStateOf(30)
    var closeRequested by mutableStateOf(false)
    private var gen = 0

    // One worker for this pane, not one thread per reload. reload() runs on open, on every save and on every change
    // the pane follows, so a raw Thread per call left a thread running for each refresh - a leak in the app, and in
    // the tests a thread that outlived the case that started it. A single thread serialises the scans and the handle
    // lets a new reload cancel the one it supersedes; the gen counter stays as the belt, cancellation is the brace.
    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "kp-diff") }

    // Every write to diff/status happens on this thread's looper, never on the worker: an off-thread write to Compose
    // state leaves the composition unable to settle (docs/arm-z6.md, docs/arm-fixmain.md). The app already follows
    // this rule everywhere else - TerminalPane.kt:35 and MainActivity's five sites all post their writes back.
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    private var job: java.util.concurrent.Future<*>? = null

    init { reload() }

    /** Stop the worker. Called when the pane closes, so a closed pane leaves nothing running. */
    fun dispose() {
        job?.cancel(true)
        job = null
        worker.shutdownNow()
        main.removeCallbacksAndMessages(null)
    }

    /** Re-read HEAD and rebuild the rows. Keeps the scroll position so a save does not jump the view. */
    fun reload() {
        val g = ++gen
        // This write is only safe because every reload() entry point is main-thread: init (the single construction
        // site), onSaved (inside runOnUiThread) and Ctrl+R in handleKey. A caller from a worker re-opens the defect
        // the worker publish above exists to close.
        status = "Reading HEAD..."
        job?.cancel(true)
        job = worker.submit(Runnable {
            val base = try { head() } catch (e: Throwable) { DiffBase.Unavailable(e.message ?: "cannot read HEAD") }
            if (g != gen) return@Runnable
            var newDiff: WorkingDiff? = null
            var newStatus = ""
            when (base) {
                is DiffBase.Unavailable -> {
                    newDiff = null
                    newStatus = base.reason
                }
                DiffBase.Binary -> {
                    newDiff = WorkingDiff(emptyList(), binary = true, note = "Binary file: no text diff")
                    newStatus = "Binary file: no text diff"
                }
                else -> {
                    val d = WorkingDiffBuilder.build(if (base is DiffBase.Text) base.text else null, buffer(), context)
                    if (g != gen) return@Runnable
                    newDiff = d
                    newStatus = when {
                        d.binary -> d.note
                        d.empty -> d.note
                        else -> "${d.added} added, ${d.removed} removed" + (if (d.newFile) "  (new file)" else "")
                    }
                }
            }
            // Publish on the main thread, never from this worker. An off-thread assignment to Compose state leaves
            // the composition unable to settle: measured in docs/arm-z6.md, where the same six diffs on the same
            // executor idled at 0.058s landing in a plain field and hung at 60.07s landing in mutableStateOf. The
            // work and the thread are unchanged; the thread the result is published on is the fix.
            main.post(Runnable {
                if (g != gen) return@Runnable
                diff = newDiff
                status = newStatus
                clampTop()
            })
        })
    }

    /** Called when the file was just saved: the buffer is what is on disk now, so the diff must be rebuilt. */
    fun onSaved(savedPath: String?) {
        if (savedPath != null && savedPath == path) reload()
    }

    private fun clampTop() {
        val n = diff?.rows?.size ?: 0
        top = top.coerceIn(0, maxOf(0, n - 1))
    }

    /**
     * Scrolling stops at the top of the last full window, so the last screen is always full: neither End nor a page
     * step can park the pane with blank rows above the footer. A change jump ([jump]) is not a scroll: it has to be
     * able to put the row of a change at the top of the view even when that change sits inside the final window.
     */
    private fun scrollTo(row: Int) {
        val n = diff?.rows?.size ?: 0
        val last = maxOf(0, n - rows.coerceAtLeast(1))
        // A change jump can sit below the last full window, and a downward scroll must never walk the view back up:
        // j right after such a jump steps one row down instead of clamping back to n - rows. Upward keeps 0..n-1.
        top = if (row > top) maxOf(top, minOf(row, last)) else row.coerceIn(0, maxOf(0, n - 1))
    }

    fun jump(row: Int) {
        top = row
        clampTop()
    }

    /** How far the widest row can be panned, so h/l never walks past the end of the longest line. */
    fun maxCol(): Int = maxOf(0, (diff?.rows?.maxOfOrNull { it.text.length } ?: 0) - 8)

    /** True when the key was consumed; Esc with nothing to cancel sets [closeRequested]. */
    fun handleKey(e: KeyEvent): Boolean {
        if (e.action != KeyEvent.ACTION_DOWN) return true
        if (e.isCtrlPressed && e.keyCode == KeyEvent.KEYCODE_R) { reload(); return true }
        val page = maxOf(1, rows - 2)
        when (e.keyCode) {
            KeyEvent.KEYCODE_ESCAPE -> closeRequested = true
            KeyEvent.KEYCODE_Q -> if (!e.isCtrlPressed && !e.isAltPressed) closeRequested = true
            // j and k step one row directly, not through the scroll clamp: after a change jump the view can sit below
            // the last full window, where the clamp holds the view still instead of stepping it down one row.
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> top = minOf(top + 1, maxOf(0, (diff?.rows?.size ?: 1) - 1))
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> top = maxOf(0, top - 1)
            KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_SPACE -> scrollTo(top + page)
            KeyEvent.KEYCODE_PAGE_UP -> scrollTo(top - page)
            KeyEvent.KEYCODE_MOVE_HOME -> scrollTo(0)
            KeyEvent.KEYCODE_MOVE_END -> scrollTo((diff?.rows?.size ?: 1) - rows)
            KeyEvent.KEYCODE_L, KeyEvent.KEYCODE_DPAD_RIGHT -> col = (col + 8).coerceAtMost(maxCol())
            KeyEvent.KEYCODE_H, KeyEvent.KEYCODE_DPAD_LEFT -> col = (col - 8).coerceAtLeast(0)
            KeyEvent.KEYCODE_N -> diff?.nextChange(top, forward = !e.isShiftPressed)?.let { jump(it) }
        }
        return true
    }
}

/** Full-screen read-only working-tree diff: line numbers on both sides, +/- markers, and the change the view is on. */
object DiffView {
    private val addFg = Color(0xFF3FB950)
    private val delFg = Color(0xFFE5484D)
    private val addBg = Color(0x143FB950)
    private val delBg = Color(0x14E5484D)
    private val curAccent = Color(0xFF3574F0)   // the change the view is on, same blue the app uses for focus

    @Composable
    fun Content(s: DiffViewState, onClose: () -> Unit = {}) {
        BoxWithConstraints(Modifier.fillMaxSize().background(Pal.bg)) {
            // Row geometry comes from sp, never a fixed dp: 12.sp text in a 16.sp line box inside an 18.sp row, so
            // the descenders of g, p and y fit, and the row grows with the system font scale instead of clipping.
            val density = LocalDensity.current
            val lineH = with(density) { 18.sp.toDp() }
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().background(Pal.panel).padding(start = 8.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "${s.title}   working tree vs HEAD   ${s.status}",
                        color = Pal.hi, fontSize = 12.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f).padding(vertical = 8.dp),
                    )
                    KpIconButton(KpIcons.CLOSE, 18.dp, "Close diff", Modifier) { onClose() }   // on-screen exit, same as Esc
                }
                val d = s.diff
                if (d == null) {
                    Text(s.status, color = Pal.dim, fontSize = 12.sp, fontFamily = FontFamily.Monospace, modifier = Modifier.padding(12.dp))
                } else if (d.rows.isEmpty()) {
                    Text(d.note.ifEmpty { "No changes vs HEAD" }, color = Pal.dim, fontSize = 12.sp, fontFamily = FontFamily.Monospace, modifier = Modifier.padding(12.dp))
                } else {
                    val width = d.rows.maxOf { maxOf(it.oldLine ?: 0, it.newLine ?: 0) }.toString().length.coerceAtLeast(3)
                    // The list owns its height (weight 1f), so the row window comes from that height. An allowance
                    // in fixed dp for the header and footer stops fitting as soon as the text grows with the system
                    // font scale, and the last row ends up cut in half by the footer.
                    BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                        // Whole-pixel rows: 18.sp is a fractional number of pixels at most densities, so a window
                        // of floor(dp height / dp row) rows stacks fractional heights, the last row runs past the
                        // list edge and the footer slices its glyphs. One floor for the row height and one for how
                        // many fit leaves the remainder blank at the bottom instead of cutting a row.
                        val listPx = with(density) { maxHeight.toPx() }.toInt()
                        val rowPx = with(density) { lineH.toPx() }.toInt().coerceAtLeast(1)
                        val rowH = with(density) { rowPx.toDp() }
                        val rows = maxOf(1, listPx / rowPx)
                        SideEffect { s.rows = rows }
                        val first = s.top.coerceIn(0, maxOf(0, d.rows.size - 1))
                        val last = (first + rows).coerceAtMost(d.rows.size)
                        val pan = s.col.coerceIn(0, s.maxCol())
                        val block = d.blockAt(first)
                        Column(Modifier.fillMaxSize()) {
                            for (i in first until last) {
                                val r = d.rows[i]
                                val fg = when (r.kind) {
                                    DiffKind.ADDED -> addFg
                                    DiffKind.REMOVED -> delFg
                                    DiffKind.NOTE -> Pal.dim
                                    else -> Pal.text2
                                }
                                Row(
                                    Modifier.fillMaxWidth().height(rowH)
                                        .background(
                                            when (r.kind) {
                                                DiffKind.ADDED -> addBg
                                                DiffKind.REMOVED -> delBg
                                                else -> Color.Transparent
                                            },
                                        ),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    // A thin accent on the left edge of the change the view is on, so n and N show where
                                    // they landed instead of leaving the reader to compare two frames.
                                    Box(Modifier.width(2.dp).fillMaxHeight().background(if (block != null && i in block.rows) curAccent else Color.Transparent))
                                    Text((r.oldLine?.toString() ?: "").padStart(width), color = Pal.dim, fontSize = 11.sp, fontFamily = FontFamily.Monospace,
                                        textAlign = TextAlign.End, maxLines = 1, modifier = Modifier.width((width * 7 + 10).dp))
                                    Text((r.newLine?.toString() ?: "").padStart(width), color = Pal.dim, fontSize = 11.sp, fontFamily = FontFamily.Monospace,
                                        textAlign = TextAlign.End, maxLines = 1, modifier = Modifier.width((width * 7 + 10).dp))
                                    Text(r.marker.toString(), color = fg, fontSize = 12.sp, fontFamily = FontFamily.Monospace,
                                        textAlign = TextAlign.Center, maxLines = 1, modifier = Modifier.width(12.dp))
                                    Text(if (pan > 0) r.text.drop(pan) else r.text, color = fg, fontSize = 12.sp, lineHeight = 16.sp, fontFamily = FontFamily.Monospace,
                                        maxLines = 1, softWrap = false, modifier = Modifier.weight(1f).padding(start = 4.dp))
                                }
                            }
                        }
                    }
                }
                // The body already shows the note when there are no rows to draw (a binary file); the footer carries
                // it only when rows are drawn, where the note is the truncation warning.
                val note = if (d != null && d.rows.isNotEmpty()) d.note else ""
                val pos = d?.blockAt(s.top)
                Text(
                    (if (pos != null) "change ${pos.index}/${pos.count}   " else "") + (if (note.isNotEmpty()) "$note   " else "") + "j/k PgUp/PgDn Home/End  h/l pan  n next change  N previous  Ctrl+R refresh  Esc close",
                    color = Pal.hi, fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp),
                )
            }
        }
    }
}
