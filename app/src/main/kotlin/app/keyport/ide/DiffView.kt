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
 * State of the diff pane: the rows for one file, where the view is scrolled, and the keys that move it.
 *
 * [head] runs off the UI thread and returns the base text for [path] (HEAD for a read-only pane, the index when the
 * pane stages hunks); [buffer] is the other side, the live editor text or the file on disk. Keys: j/k or up/down
 * scroll, PgUp/PgDn, Home/End, h/l or left/right pan a line wider than the screen, n next change, N previous change,
 * Ctrl+R re-reads the base, Esc or q closes. When [applyBlock] is set, Enter stages (or unstages) the change block
 * under the view, which is the whole point of the pane R11a opens from the git panel.
 */
class DiffViewState(
    val title: String,
    val path: String?,
    private val head: () -> DiffBase,
    private val buffer: () -> String,
    private val context: Int = WorkingDiffBuilder.DEFAULT_CONTEXT,
    /** Stages or unstages the change block anchored at a new-file line, and returns what git said. Null: read-only. */
    private val applyBlock: ((anchorNewLine: Int) -> String)? = null,
    /** The verb Enter performs, for the footer: "stage" or "unstage". */
    private val applyVerb: String = "stage",
    /**
     * Discards the change block anchored at a new-file line, and returns what git said. Null when this pane has no
     * discard route: a staged pane must not offer it, because throwing a change away there would mean something else.
     */
    private val discardBlock: ((anchorNewLine: Int) -> String)? = null,
    /**
     * The file a discard DELETES rather than reverts - a new file, where there is no committed version to go back to.
     * The footer names it, because "D again discards this hunk" is the wrong sentence for a key that removes the file
     * the user just wrote.
     */
    private val discardLabel: String? = null,
    /**
     * Stages only the marked lines, and returns what git said. Null when this pane has no line-level route, which is
     * every pane but the one that stages: an unstage pane marks nothing, so it never reaches here.
     */
    private val applyLines: ((added: Set<Int>, removed: Set<Int>) -> String)? = null,
) {
    var diff by mutableStateOf<WorkingDiff?>(null)
        private set
    var status by mutableStateOf("Reading HEAD...")
        private set
    var top by mutableIntStateOf(0)
    var col by mutableIntStateOf(0)   // horizontal pan in characters, for a line wider than the screen
    var rows by mutableIntStateOf(30)
    var closeRequested by mutableStateOf(false)
    /** What the last Enter did, in the footer: git's own words when it refused, so a no-op never looks like success. */
    var message by mutableStateOf("")
        private set
    /**
     * The lines marked with m, by the number the pane draws beside them: added lines by their new-file number, removed
     * lines by their old-file number. Two sets rather than one, because those numbers are from different files and a
     * removed line 4 and an added line 4 are different lines.
     */
    var markedAdded by mutableStateOf<Set<Int>>(emptySet())
        private set
    var markedRemoved by mutableStateOf<Set<Int>>(emptySet())
        private set
    val markCount: Int get() = markedAdded.size + markedRemoved.size
    /** True when m does something here, so the footer only offers the key where it works. */
    val applyLinesVisible: Boolean get() = applyLines != null
    /** The footer's Enter hint, empty for a read-only pane. */
    val applyHint: String
        get() = when {
            applyBlock == null && applyLines == null -> ""
            applyLines != null && markCount > 0 -> "Enter ${applyVerb}s the $markCount marked line(s)"
            applyLines != null -> "Enter ${applyVerb}s this hunk   m marks a line"
            discardBlock == null -> "Enter ${applyVerb}s this hunk"
            else -> "Enter ${applyVerb}s this hunk   D discards it"
        }
    private var gen = 0
    private val discardGate = DiscardGate()

    // One worker for this pane, not one thread per reload. reload() runs on open, on every save and on every change
    // the pane follows, so a raw Thread per call left a thread running for each refresh - a leak in the app, and in
    // the tests a thread that outlived the case that started it. A single thread serialises the scans and the handle
    // lets a new reload cancel the one it supersedes; the gen counter stays as the belt, cancellation is the brace.
    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "kp-diff") }
    private var job: java.util.concurrent.Future<*>? = null

    init { reload() }

    /** Stop the worker. Called when the pane closes, so a closed pane leaves nothing running. */
    fun dispose() {
        job?.cancel(true)
        job = null
        worker.shutdownNow()
    }

    /** Re-read HEAD and rebuild the rows. Keeps the scroll position so a save does not jump the view. */
    fun reload() {
        val g = ++gen
        status = "Reading HEAD..."
        job?.cancel(true)
        job = worker.submit(Runnable {
            val base = try { head() } catch (e: Throwable) { DiffBase.Unavailable(e.message ?: "cannot read HEAD") }
            if (g != gen) return@Runnable
            when (base) {
                is DiffBase.Unavailable -> {
                    diff = null
                    status = base.reason
                }
                DiffBase.Binary -> {
                    diff = WorkingDiff(emptyList(), binary = true, note = "Binary file: no text diff")
                    status = "Binary file: no text diff"
                }
                else -> {
                    val d = WorkingDiffBuilder.build(if (base is DiffBase.Text) base.text else null, buffer(), context)
                    if (g != gen) return@Runnable
                    diff = d
                    status = when {
                        d.binary -> d.note
                        d.empty -> d.note
                        else -> "${d.added} added, ${d.removed} removed" + (if (d.newFile) "  (new file)" else "")
                    }
                }
            }
            clampTop()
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

    /**
     * Enter: hand the change block under the view to [applyBlock] and re-read the base, so the pane shows what is
     * left. With the view on context between two blocks there is nothing to apply, and the footer says so rather
     * than acting on the nearest change.
     *
     * [applyBlock] runs off the UI thread: it shells out over SSH, and the pane already reads its base on a thread,
     * so a slow server must not freeze the frame the reader is looking at.
     */
    /**
     * D throws the block under the view away. Two presses: the first only arms it and says so, because a discard
     * cannot be undone and a phone keyboard sends a stray key easily. A press on another block re-arms that block.
     */
    private fun discardCurrentBlock() {
        val discard = discardBlock ?: return
        val d = diff ?: return
        val b = d.blockAt(top)
        if (b == null) { message = "put the view on a change (n / N) to discard it"; return }
        val line = d.anchorOf(b)
        if (!discardGate.press(line)) {
            message = if (discardLabel != null) "D again DELETES $discardLabel - there is no committed version" else discardGate.prompt(line)
            return
        }
        message = if (discardLabel != null) "deleting $discardLabel..." else "discarding..."
        Thread {
            val out = try { discard(line) } catch (e: Throwable) { e.message ?: "failed" }
            message = applyResultMessage("discard", out) + (discardLabel?.let { " - $it" } ?: "")
            reload()
        }.start()
    }

    /**
     * m marks the changed line under the view and steps down one row, so a run of lines is marked by holding the same
     * key along it. A row that is not a changed line has nothing to mark and says so instead of marking its neighbour.
     */
    fun toggleMark() {
        if (applyLines == null) return
        val r = diff?.rows?.getOrNull(top)?.takeIf { it.changed }
        if (r == null) { message = "put the view on a changed line to mark it"; return }
        val n = r.newLine
        val o = r.oldLine
        if (n != null) markedAdded = if (n in markedAdded) markedAdded - n else markedAdded + n
        else if (o != null) markedRemoved = if (o in markedRemoved) markedRemoved - o else markedRemoved + o
        top = minOf(top + 1, maxOf(0, (diff?.rows?.size ?: 1) - 1))
        message = if (markCount == 0) "nothing marked" else "$markCount line(s) marked - Enter stages them"
    }

    /**
     * Enter with marks stages those lines and nothing else. The marks are cleared before the reload: the numbers they
     * hold describe the diff that was just changed, and a mark left behind would point at whatever line took its place.
     */
    private fun applyMarkedLines() {
        val apply = applyLines ?: return
        val add = markedAdded
        val del = markedRemoved
        message = "staging ${markCount} line(s)..."
        Thread {
            val out = try { apply(add, del) } catch (e: Throwable) { e.message ?: "failed" }
            message = applyResultMessage("stage", out)
            markedAdded = emptySet()
            markedRemoved = emptySet()
            reload()
        }.start()
    }

    private fun applyCurrentBlock() {
        val apply = applyBlock ?: return
        val d = diff ?: return
        val b = d.blockAt(top)
        if (b == null) { message = "put the view on a change (n / N) to ${applyVerb} it"; return }
        val line = d.anchorOf(b)
        message = "${applyVerb}ing..."
        Thread {
            val out = try { apply(line) } catch (e: Throwable) { e.message ?: "failed" }
            message = applyResultMessage(applyVerb, out)
            reload()
        }.start()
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
            KeyEvent.KEYCODE_D -> if (!e.isCtrlPressed && !e.isAltPressed) discardCurrentBlock()
            // m marks a line for a line-level stage; it does nothing in a pane that cannot stage lines at all.
            KeyEvent.KEYCODE_M -> if (!e.isCtrlPressed && !e.isAltPressed) toggleMark()
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER ->
                if (applyLines != null && markCount > 0) applyMarkedLines() else applyCurrentBlock()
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
                                    // A marked line shows '*' where its +/- was: the mark is the thing the next Enter
                                    // acts on, and it has to be visible without scrolling to a counter.
                                    val marked = (r.newLine != null && r.newLine in s.markedAdded) ||
                                        (r.oldLine != null && r.oldLine in s.markedRemoved)
                                    Text(if (marked) "*" else r.marker.toString(), color = if (marked) curAccent else fg,
                                        fontSize = 12.sp, fontFamily = FontFamily.Monospace,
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
                    (if (pos != null) "change ${pos.index}/${pos.count}   " else "") + (if (note.isNotEmpty()) "$note   " else "") +
                        (if (s.applyHint.isNotEmpty()) "${s.applyHint}   " else "") + (if (s.message.isNotEmpty()) "${s.message}   " else "") +
                        "j/k PgUp/PgDn Home/End  h/l pan  n next change  N previous  " +
                        (if (s.applyLinesVisible) "m mark  " else "") + "Ctrl+R refresh  Esc close",
                    color = Pal.hi, fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp),
                )
            }
        }
    }
}
