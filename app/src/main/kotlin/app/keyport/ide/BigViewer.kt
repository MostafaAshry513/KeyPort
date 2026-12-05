package app.keyport.ide

import android.view.KeyEvent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File

/**
 * Read-only windowed viewer for files too big to load into the editor (over 8 MB).
 * Only the visible lines are read, through [LargeFileIndex]. Keys: arrows, PgUp/PgDn, Home/End (first/last line),
 * Ctrl+G go to line, "/" or Ctrl+F find (case-insensitive), "n" next match, Esc/q close.
 */
class BigViewerState(val title: String, val file: File) {
    var index by mutableStateOf<LargeFileIndex?>(null)
    var error by mutableStateOf<String?>(null)
    var top by mutableIntStateOf(0)
    var rows by mutableIntStateOf(30)
    var prompt by mutableStateOf<String?>(null)   // null = none, "g" = go to line, "f" = find
    var input by mutableStateOf("")
    var status by mutableStateOf("Indexing...")
    private var lastQuery = ""

    init {
        Thread {
            try {
                val idx = LargeFileIndex.build(file)
                index = idx
                status = "${idx.lineCount} lines"
            } catch (e: Throwable) { error = e.message ?: "cannot read file" }
        }.start()
    }

    private fun clampTop() {
        val n = index?.lineCount ?: 0
        top = top.coerceIn(0, maxOf(0, n - 1))
    }

    fun jump(line: Int) { top = line; clampTop() }

    @Volatile private var findGen = 0

    private fun find(from: Int) {
        val idx = index ?: return
        status = "Searching..."
        val q = lastQuery
        val g = ++findGen
        Thread {
            val hit = try { idx.find(q, from) } catch (_: Throwable) { null }
            if (g != findGen) return@Thread   // a newer keypress started another search; this result is stale
            if (hit != null) { top = hit; status = "match at line ${hit + 1}   (n = next)" } else status = "no match for \"$q\""
        }.start()
    }

    /** Returns true when the key was consumed; Esc with nothing to cancel sets [closeRequested]. */
    var closeRequested by mutableStateOf(false)

    fun handleKey(e: KeyEvent): Boolean {
        if (e.action != KeyEvent.ACTION_DOWN) return true
        val p = prompt
        if (p != null) {
            when (e.keyCode) {
                KeyEvent.KEYCODE_ESCAPE -> prompt = null
                KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                    if (p == "g") input.toIntOrNull()?.let { jump(it - 1) }
                    else if (input.isNotEmpty()) { lastQuery = input; find(top + 1) }
                    prompt = null
                }
                KeyEvent.KEYCODE_DEL -> input = TextOps.dropLastCodePoint(input)
                else -> {
                    val c = e.unicodeChar
                    if (c >= 32 && !e.isCtrlPressed && (p == "f" || c.toChar().isDigit())) input += String(Character.toChars(c))
                }
            }
            return true
        }
        val page = maxOf(1, rows - 2)
        when (e.keyCode) {
            KeyEvent.KEYCODE_ESCAPE -> closeRequested = true
            KeyEvent.KEYCODE_Q -> if (!e.isCtrlPressed && !e.isAltPressed) closeRequested = true
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> jump(top + 1)
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> jump(top - 1)
            KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_SPACE -> jump(top + page)
            KeyEvent.KEYCODE_PAGE_UP -> jump(top - page)
            KeyEvent.KEYCODE_MOVE_HOME -> jump(0)
            KeyEvent.KEYCODE_MOVE_END -> jump((index?.lineCount ?: 1) - page)
            KeyEvent.KEYCODE_G -> if (e.isCtrlPressed || !e.isShiftPressed) { prompt = "g"; input = "" }
            KeyEvent.KEYCODE_F -> if (e.isCtrlPressed) { prompt = "f"; input = "" }
            KeyEvent.KEYCODE_SLASH -> { prompt = "f"; input = "" }
            KeyEvent.KEYCODE_N -> if (lastQuery.isNotEmpty()) find(top + 1)
        }
        return true
    }
}

/**
 * The row height and the window a big-file view gets for a list of [listPx] pixels. The row comes from sp, so it
 * follows the system font scale, and is rounded down to whole pixels so a row box never crosses the list bottom. The
 * window is then as many whole rows as fit, which is what keeps the last line whole instead of clipped.
 */
internal object BigViewerGeometry {
    const val LINE_SP = 16f

    /** The row height in whole pixels for a screen [density] at font scale [fontScale]. */
    fun rowPx(density: Float, fontScale: Float): Int = (LINE_SP * density * fontScale).toInt().coerceAtLeast(1)

    /** How many whole rows fit in [listPx] pixels of list, never fewer than five so a tiny window still shows text. */
    fun rows(listPx: Int, rowPx: Int): Int = maxOf(5, listPx / rowPx.coerceAtLeast(1))
}

object BigViewer {
    @Composable
    fun Content(s: BigViewerState, onClose: () -> Unit = {}) {
        BoxWithConstraints(Modifier.fillMaxSize().background(Pal.bg)) {
            // The row has to follow the system font scale and be a whole number of pixels, and the window has to be
            // the list height divided by that row height, or the last line is clipped at a scale above 1.0.
            val density = LocalDensity.current
            val rowPx = BigViewerGeometry.rowPx(density.density, density.fontScale)
            val rowH = with(density) { rowPx.toDp() }
            val idx = s.index
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().background(Pal.panel).padding(start = 8.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "${s.title}   read-only viewer (file is too big to edit)   ${s.status}",
                        color = Pal.hi, fontSize = 12.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f).padding(vertical = 8.dp),
                    )
                    KpIconButton(KpIcons.CLOSE, 18.dp, "Close viewer", Modifier) { onClose() }   // on-screen exit, same as Esc
                }
                val err = s.error
                when {
                    err != null -> Text("Cannot open: $err", color = Color(0xFFFF6B68), modifier = Modifier.padding(12.dp))
                    idx == null -> Text("Indexing the file...", color = Color.LightGray, modifier = Modifier.padding(12.dp))
                    else -> {
                        // The list's height comes from layout, never from subtracting a constant for the header and
                        // footer: such an allowance is only right at one font scale, and under-subtracting it makes the
                        // window taller than the list, which clips the last line exactly as a fixed dp row did.
                        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                        val listPx = with(density) { maxHeight.toPx() }.toInt()
                        val rows = BigViewerGeometry.rows(listPx, rowPx)
                        SideEffect {
                            s.rows = rows
                            android.util.Log.i("KeyPortViewer",
                                "window listPx=$listPx rowPx=$rowPx rows=$rows density=${density.density} fontScale=${density.fontScale}")
                        }
                        val lines = remember(s.top, rows, idx) { try { idx.readLines(s.top, rows, 400) } catch (_: Throwable) { emptyList() } }
                        val width = idx.lineCount.toString().length
                        Column(
                            Modifier.fillMaxSize().padding(horizontal = 6.dp).onGloballyPositioned { c ->
                                android.util.Log.i("KeyPortViewer",
                                    "listbox top=${c.positionInRoot().y} heightPx=${c.size.height} density=${density.density} fontScale=${density.fontScale}")
                            },
                        ) {
                            lines.forEachIndexed { i, l ->
                                Text(
                                    (s.top + i + 1).toString().padStart(width) + "  " + l,
                                    color = Color(0xFFBCBEC4), fontSize = 12.sp, fontFamily = FontFamily.Monospace,
                                    maxLines = 1, softWrap = false, modifier = Modifier.height(rowH),
                                )
                            }
                        }
                        }
                    }
                }
                val p = s.prompt
                Text(
                    if (p == "g") "Go to line: ${s.input}\u2588  (Enter, Esc)" else if (p == "f") "Find: ${s.input}\u2588  (Enter, Esc)"
                    else "Up/Down PgUp/PgDn Home/End  Ctrl+G line  / find  n next  Esc close",
                    color = Pal.hi, fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
                    // footerbox is the outer box, the node the background paints; the text sits 8 dp inside it.
                    modifier = Modifier.fillMaxWidth().background(Pal.line)
                        .onGloballyPositioned { c ->
                            android.util.Log.i("KeyPortViewer",
                                "footerbox top=${c.positionInParent().y} heightPx=${c.size.height} density=${density.density} fontScale=${density.fontScale}")
                        }
                        .padding(8.dp)
                        .onGloballyPositioned { c ->
                            android.util.Log.i("KeyPortViewer",
                                "footer top=${c.positionInParent().y} heightPx=${c.size.height} density=${density.density} fontScale=${density.fontScale}")
                        },
                )
            }
        }
    }
}
