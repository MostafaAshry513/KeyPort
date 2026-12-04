package app.keyport.ide

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Empty-state content: the shortcuts a new user should know. Keyboard first. */
object Welcome {
    val shortcuts: List<Pair<String, String>> = listOf(
        "Ctrl+P" to "Open file by name",
        "Ctrl+Shift+P" to "Command palette (every command)",
        "Ctrl+F / Ctrl+H" to "Find / replace",
        "Ctrl+Shift+F" to "Find in all files",
        "Ctrl+G" to "Go to line",
        "Ctrl+Shift+[ / ]" to "Fold / unfold block",
        "Ctrl+\\" to "Split the editor",
        "Ctrl+`" to "Terminal (SSH to your server)",
        "F5" to "Run the file on the server",
        "F9 / Ctrl+F5" to "Breakpoint / debug with pdb",
        "Ctrl+B" to "File tree",
        "Ctrl+E" to "Recent files",
        "Remote menu" to "Join as Guest (use this phone as a second terminal)",
    )

    /** The panel shows on an untouched untitled tab. */
    fun shouldShow(untitled: Boolean, remote: Boolean, special: Boolean, dirty: Boolean, empty: Boolean) =
        untitled && !remote && !special && !dirty && empty
}

private val panelBg = Color(0xFF1E1F22)
private val dim = Color(0xFF9DA0A8)

@Composable
private fun WelcomeShortcuts(modifier: Modifier = Modifier, keyWidth: Dp = 128.dp, stacked: Boolean = false, onRun: (String) -> Unit = {}) {
    Column(modifier) {
        Text("KeyPort", color = Color.White, fontSize = 18.sp)
        Text("Start typing, or:", color = dim, fontSize = 12.sp, modifier = Modifier.padding(bottom = 6.dp))
        for ((k, d) in Welcome.shortcuts) {
            if (stacked) Column(Modifier.fillMaxWidth().clickable { onRun(k) }.padding(vertical = 4.dp)) {
                Text(k, color = Color(0xFF6C9EF8), fontSize = 12.sp, fontFamily = FontFamily.Monospace)
                Text(d, color = Color(0xFFB0B3B8), fontSize = 12.sp)
            } else Row(Modifier.fillMaxWidth().clickable { onRun(k) }.padding(vertical = 4.dp)) {
                Text(k, color = Color(0xFF6C9EF8), fontSize = 12.sp, fontFamily = FontFamily.Monospace, modifier = Modifier.width(keyWidth))
                Text(d, color = Color(0xFFB0B3B8), fontSize = 12.sp, modifier = Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun WelcomeRecent(recent: List<String>, titleTopPad: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier) {
    Column(modifier) {
        Text("Recent files", color = Color.White, fontSize = 14.sp, modifier = Modifier.padding(bottom = 4.dp, top = titleTopPad))
        if (recent.isEmpty()) Text("None yet. Ctrl+O opens a file, Ctrl+Shift+O a folder.", color = dim, fontSize = 12.sp)
        for (r in recent) Text(r, color = Color(0xFFB0B3B8), fontSize = 12.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (recent.isNotEmpty()) Text("Ctrl+E to open one", color = dim, fontSize = 11.sp, modifier = Modifier.padding(top = 4.dp))
    }
}

@Composable
private fun WelcomeNever(onNever: () -> Unit, modifier: Modifier = Modifier) {
    Text("Don't show this again", color = Color(0xFF6C9BEF), fontSize = 12.sp,
        modifier = modifier.clickable { onNever() }.padding(vertical = 8.dp))
}

@Composable
fun WelcomePanel(recent: List<String>, modifier: Modifier = Modifier, onNever: (() -> Unit)? = null, onRun: (String) -> Unit = {}) {
    BoxWithConstraints(modifier.background(panelBg)) {
        val narrow = maxWidth < 600.dp
        val stackKeys = maxWidth < 380.dp
        if (narrow) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp)) {
                if (onNever != null) WelcomeNever(onNever, Modifier.padding(bottom = 4.dp))
                WelcomeShortcuts(Modifier.fillMaxWidth(), keyWidth = 150.dp, stacked = stackKeys, onRun = onRun)
                androidx.compose.foundation.layout.Spacer(androidx.compose.ui.Modifier.height(12.dp))
                WelcomeRecent(recent, 0.dp, Modifier.fillMaxWidth())
            }
        } else {
            Row(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                WelcomeShortcuts(Modifier.weight(1.4f), onRun = onRun)
                Column(Modifier.weight(1f)) { if (onNever != null) WelcomeNever(onNever); WelcomeRecent(recent, 8.dp, Modifier.fillMaxWidth()) }
            }
        }
    }
}

/**
 * Palette box. Sizes itself from the space it is given (not the screen), so it also fits above a soft keyboard.
 * Rows scroll and the selected row is kept in view using the measured row height.
 */
@Composable
/** Highlight behind a bar field whose whole text is selected (Ctrl+A). */
private val BarSel = Color(0xFF2E436E)

fun PaletteView(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
        val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
        val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
        val scroll = rememberScrollState()
        var viewH by remember { mutableIntStateOf(0) }
        var rowH by remember { mutableIntStateOf(0) }
        LaunchedEffect(selected, viewH, rowH) {
            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
            val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
            if (target != scroll.value) scroll.scrollTo(target)
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Color(0xFF2B2D30))) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Color(0xFF393B40)), verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (headerPrefix.isNotEmpty()) Text(
                            headerPrefix, color = Color.White, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                        // The field text carries the selection highlight; the block caret stays outside it so a
                        // selected field still shows where typing will land.
                        Text(
                            headerText, color = Color.White, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                            modifier = Modifier.background(if (headerSel) BarSel else Color.Transparent),
                        )
                        Text(
                            "\u2588", color = Color.White, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                    }
                    if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
                }
                if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
                    labels.forEachIndexed { i, l ->
                        Text(
                            l, fontSize = 13.sp, maxLines = 1,
                            color = if (i == selected) Color.White else Color(0xFFB0B3B8),
                            modifier = Modifier.fillMaxWidth()
                                .clickable { onRowTap(i) }
                                .onSizeChanged { if (i == 0) rowH = it.height }
                                .background(if (i == selected) Color(0xFF2E436E) else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }
    }
}

/** File tab strip. Each tab is tappable; the active tab is scrolled into view. */
@Composable
fun TabStrip(names: List<String>, dirty: List<Boolean>, active: Int, compact: Boolean, onSelect: (Int) -> Unit, onClose: (Int) -> Unit = {}) {
    val scroll = rememberScrollState()
    val xs = remember { androidx.compose.runtime.mutableStateMapOf<Int, Int>() }
    val ws = remember { androidx.compose.runtime.mutableStateMapOf<Int, Int>() }
    var viewW by remember { mutableIntStateOf(0) }
    val x = xs[active]; val w = ws[active]
    LaunchedEffect(active, names.size, x, w, viewW) {
        if (x == null || w == null || viewW == 0) return@LaunchedEffect
        val left = scroll.value
        val right = left + viewW
        when {
            x < left -> scroll.animateScrollTo(x)
            x + w > right -> scroll.animateScrollTo(x + w - viewW)
        }
    }
    Row(Modifier.fillMaxWidth().onSizeChanged { viewW = it.width }.background(Color(0xFF2B2D30)).horizontalScroll(scroll)) {
        names.forEachIndexed { i, n ->
            val isActive = i == active
            Row(
                Modifier.onGloballyPositioned { c -> xs[i] = c.positionInParent().x.toInt(); ws[i] = c.size.width }
                    .background(if (isActive) Color(0xFF1E1F22) else Color(0xFF2B2D30))
                    .clickable { onSelect(i) }
                    .padding(start = 12.dp, end = 2.dp, top = if (compact) 4.dp else 8.dp, bottom = if (compact) 4.dp else 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(text = (if (dirty.getOrNull(i) == true) "\u25CF " else "") + n, color = if (isActive) Color.White else Color(0xFF9DA0A8), fontSize = 13.sp, maxLines = 1,
                    modifier = Modifier.semantics { if (dirty.getOrNull(i) == true) stateDescription = "unsaved" })
                Box(
                    Modifier.clickable { onClose(i) }
                        .semantics { contentDescription = "Close tab $n" }
                        .heightIn(min = 40.dp).widthIn(min = 40.dp),
                    contentAlignment = androidx.compose.ui.Alignment.Center,
                ) { KpIcon(KpIcons.CLOSE, Color(0xFF9DA0A8), 14.dp) }
            }
        }
    }
}

/** Find / replace bar. [compact] (short windows) uses one tight row per field and no hint line. */
@Composable
fun FindBarView(find: String, cursorInFind: Boolean, info: String, caseSens: Boolean, regex: Boolean, repl: String?, compact: Boolean, findSel: Boolean = false, replSel: Boolean = false, onClose: (() -> Unit)? = null) {
    val hi = Color.White
    val lo = Color(0xFF9DA0A8)
    val pad = if (compact) 3.dp else 8.dp
    Box(Modifier.fillMaxWidth().background(Color(0xFF393B40))) {
    if (onClose != null) {
        if (compact) Box(Modifier.align(Alignment.TopEnd).padding(end = 4.dp).size(26.dp).clickable { onClose() }.semantics { contentDescription = "Close find" }, contentAlignment = Alignment.Center) { KpIcon(KpIcons.CLOSE, Color(0xFFDFE1E5), 14.dp) }
        else KpIconButton(KpIcons.CLOSE, 16.dp, "Close find", Modifier.align(Alignment.TopEnd).padding(end = 4.dp, top = 2.dp)) { onClose() }
    }
    Column(Modifier.fillMaxWidth().padding(start = 8.dp, end = if (onClose != null) 52.dp else 8.dp, top = pad, bottom = pad)) {
        androidx.compose.foundation.layout.Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "Find: ", color = if (cursorInFind) hi else lo, fontSize = if (compact) 12.sp else 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
            )
            Text(
                text = find, color = if (cursorInFind) hi else lo, fontSize = if (compact) 12.sp else 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
                modifier = Modifier.background(if (findSel) BarSel else Color.Transparent),
            )
            Text(
                text = (if (cursorInFind) "\u2588" else "") + "   $info   " + (if (caseSens) "[Aa]" else "[aa]") + (if (regex) " [.*]" else " [  ]"),
                color = if (cursorInFind) hi else lo, fontSize = if (compact) 12.sp else 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
            )
        }
        if (repl != null) androidx.compose.foundation.layout.Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "Repl: ", color = if (!cursorInFind) hi else lo, fontSize = if (compact) 12.sp else 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
            )
            Text(
                text = repl, color = if (!cursorInFind) hi else lo, fontSize = if (compact) 12.sp else 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
                modifier = Modifier.background(if (replSel) BarSel else Color.Transparent),
            )
            if (!cursorInFind) Text(
                text = "\u2588", color = hi, fontSize = if (compact) 12.sp else 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
            )
        }
        if (!compact) Text(
            text = "Enter next  Shift+Enter prev  Alt+C case  Alt+R regex" + (if (repl != null) "  Tab field  Enter(repl) replace  Ctrl+Enter all" else "  Ctrl+H replace"),
            color = lo, fontSize = 10.sp, maxLines = 1,
        )
    }
    }
}
