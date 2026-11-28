package app.keyport.ide

import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.KeyEvent
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import io.github.rosemoe.sora.event.SelectionChangeEvent
import io.github.rosemoe.sora.widget.CodeEditor
import io.github.rosemoe.sora.widget.EditorSearcher

/**
 * KeyPort: keyboard-first native editor.
 *   Ctrl+O open     Ctrl+N new      Ctrl+S save (Ctrl+Shift+S save as)
 *   Ctrl+W close    Ctrl+Tab / Ctrl+Shift+Tab next / previous tab    Alt+1..9 jump to tab
 *   Ctrl+Alt+T cycle theme
 */
class MainActivity : ComponentActivity() {

    private val docs = mutableStateListOf<Doc>()
    private var active by mutableIntStateOf(0)
    private var cursorText by mutableStateOf("Ln 1, Col 1")
    private var themeName by mutableStateOf("darcula")
    private var editor: CodeEditor? = null
    private var workspace by mutableStateOf<Workspace?>(null)
    private var sidebar by mutableStateOf(false)

    private enum class Focus { EDITOR, TREE, PALETTE, FIND, GOTO, TERMINAL }
    private var focus by mutableStateOf(Focus.EDITOR)
    private var query by mutableStateOf("")
    private var paletteSel by mutableIntStateOf(0)
    private var matches by mutableStateOf<List<Entry>>(emptyList())
    private class PRow(val label: String, val stay: Boolean = false, val run: () -> Unit)
    private enum class PalMode { FILES, COMMANDS, SEARCH, REMOTE }
    private val remoteFs by lazy { RemoteFs(vault) }
    private var remoteList: List<RemoteEntry> = emptyList()
    private var palMode by mutableStateOf(PalMode.FILES)
    private var palRows by mutableStateOf<List<PRow>>(emptyList())
    private var palInfo by mutableStateOf("")
    private var searchedQuery = ""
    private class Cmd(val name: String, val keys: String, val run: () -> Unit)
    private val commands: List<Cmd> by lazy { listOf(
        Cmd("File: Save", "Ctrl+S") { save(false) },
        Cmd("File: Save As", "Ctrl+Shift+S") { save(true) },
        Cmd("File: Open File", "Ctrl+O") { openLauncher.launch(arrayOf("*/*")) },
        Cmd("File: Open Folder", "Ctrl+Shift+O") { folderLauncher.launch(null) },
        Cmd("File: New File", "Ctrl+N") { newDoc() },
        Cmd("File: Close Tab", "Ctrl+W") { closeActive() },
        Cmd("View: Toggle Sidebar", "Ctrl+B") { toggleSidebar() },
        Cmd("View: Toggle Terminal", "Ctrl+`") { toggleTerminal() },
        Cmd("View: Cycle Color Theme", "Ctrl+Alt+T") { cycleTheme() },
        Cmd("Go: Quick Open File", "Ctrl+P") { openPalette(PalMode.FILES) },
        Cmd("Go: Go to Line", "Ctrl+G") { gotoText = ""; focus = Focus.GOTO },
        Cmd("Remote: Browse Server Files (SFTP)", "Ctrl+Shift+R") { openPalette(PalMode.REMOTE) },
        Cmd("Search: Find", "Ctrl+F") { openFind(false) },
        Cmd("Search: Replace", "Ctrl+H") { openFind(true) },
        Cmd("Search: Find in Files", "Ctrl+Shift+F") { openPalette(PalMode.SEARCH) },
        Cmd("Edit: Toggle Line Comment", "Ctrl+/") { editOp { EditOps.toggleComment(it, docs.getOrNull(active)?.scope) } },
        Cmd("Edit: Duplicate Line", "Shift+Alt+Down") { editOp { EditOps.duplicate(it) } },
        Cmd("Edit: Delete Line", "Ctrl+Shift+K") { editOp { EditOps.deleteLines(it) } },
        Cmd("Edit: Move Line Up", "Alt+Up") { editOp { EditOps.moveLines(it, -1) } },
        Cmd("Edit: Move Line Down", "Alt+Down") { editOp { EditOps.moveLines(it, 1) } },
        Cmd("Edit: Select Next Occurrence", "Ctrl+D") { editOp { EditOps.selectNext(it) } },
        Cmd("Edit: Select Line", "Ctrl+L") { editOp { EditOps.selectLine(it) } },
        Cmd("View: Toggle Word Wrap", "Alt+Z") { toggleWrap() },
        Cmd("View: Zoom In", "Ctrl+=") { zoom(2f) },
        Cmd("View: Zoom Out", "Ctrl+-") { zoom(-2f) },
        Cmd("Edit: Indent", "Ctrl+]") { editOp { EditOps.indent(it, false) } },
        Cmd("Edit: Outdent", "Ctrl+[") { editOp { EditOps.indent(it, true) } },
    ) }

    // Find / replace / go to line
    private var findText by mutableStateOf("")
    private var replText by mutableStateOf("")
    private var replMode by mutableStateOf(false)
    private var inReplField by mutableStateOf(false)
    private var caseSens by mutableStateOf(false)
    private var useRegex by mutableStateOf(false)
    private var findInfo by mutableStateOf("")
    private var gotoText by mutableStateOf("")
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())

    private var fontSize = 14f
    private var wrap = false
    private var termOpen by mutableStateOf(false)
    private var term: TerminalPane? = null
    private val vault by lazy { SshVault(this) }

    private val prefs by lazy { getSharedPreferences("keyport", Context.MODE_PRIVATE) }

    private val openLauncher =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            uris.forEach { openUri(it) }
        }

    private val folderLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            if (uri != null) openFolder(uri, remember = true)
        }

    private val saveAsLauncher =
        registerForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri ->
            val doc = docs.getOrNull(active)
            if (uri != null && doc != null) {
                doc.uri = uri
                doc.name = displayName(uri)
                write(doc)
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        fontSize = prefs.getFloat("font", 14f)
        themeName = prefs.getString("theme", "darcula") ?: "darcula"
        Syntax.init(this, themeName)
        PythonRuntime.start(this)
        restoreSession()
        if (docs.isEmpty()) newDoc()
        prefs.getString("tree", null)?.let { runCatching { openFolder(Uri.parse(it), remember = false) } }

        setContent {
            MaterialTheme(colorScheme = darkColorScheme()) {
                val bg = Color(0xFF1E1F22)
                Box(Modifier.fillMaxSize().background(bg).statusBarsPadding().navigationBarsPadding()) {
                    Row(Modifier.fillMaxSize()) {
                        val ws = workspace
                        if (sidebar) Sidebar(ws)
                        Column(Modifier.weight(1f)) {
                            TabBar()
                            val doc = docs.getOrNull(active)
                            AndroidView(
                                modifier = Modifier.weight(1f).fillMaxWidth(),
                                factory = { ctx ->
                                    CodeEditor(ctx).also { ed ->
                                        ed.setTextSize(fontSize)
                                        ed.tabWidth = 4
                                        ed.props.stickyScroll = true
                                        ed.isHighlightCurrentLine = true
                                        ed.isWordwrap = wrap
                                        ed.typefaceText = Typeface.MONOSPACE
                                        ed.colorScheme = Syntax.colorScheme()
                                        ed.subscribeAlways(SelectionChangeEvent::class.java) { ev ->
                                            cursorText = "Ln ${ev.left.line + 1}, Col ${ev.left.column + 1}"
                                        }
                                        editor = ed
                                    }
                                },
                                update = { ed ->
                                    if (doc != null && ed.tag !== doc) {
                                        ed.tag = doc
                                        ed.setText(doc.content)
                                        ed.setEditorLanguage(Syntax.language(doc.scope))
                                        if (focus == Focus.EDITOR) ed.requestFocus()
                                    }
                                },
                            )
                            if (termOpen) {
                                AndroidView(
                                    modifier = Modifier.fillMaxWidth().weight(0.9f),
                                    factory = { ctx -> TerminalPane(ctx, vault).also { term = it } },
                                )
                            }
                            if (focus == Focus.FIND) FindBar()
                            if (focus == Focus.GOTO) {
                                Text(
                                    text = "Go to line: $gotoText\u2588   (Enter go, Esc cancel)",
                                    color = Color.White, fontSize = 13.sp, fontFamily = FontFamily.Monospace,
                                    modifier = Modifier.fillMaxWidth().background(Color(0xFF393B40)).padding(8.dp),
                                )
                            }
                            Text(
                                text = "${Syntax.languageName(doc?.scope)}   $cursorText   $themeName   " +
                                    "Ctrl+P files  Ctrl+Shift+P commands  Ctrl+F find  Ctrl+G line  Ctrl+B tree  Ctrl+` terminal",
                                color = Color(0xFFB0B3B8),
                                fontSize = 11.sp,
                                modifier = Modifier.fillMaxWidth().background(Color(0xFF2B2D30))
                                    .padding(horizontal = 8.dp, vertical = 4.dp),
                                maxLines = 1,
                            )
                        }
                    }
                    if (focus == Focus.PALETTE) Palette()
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun Sidebar(ws: Workspace?) {
        Column(Modifier.width(220.dp).fillMaxSize().background(Color(0xFF2B2D30))) {
            Text(
                text = (ws?.name ?: "No folder") + if (focus == Focus.TREE) "  \u25C0" else "",
                color = Color.White, fontSize = 12.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth().background(Color(0xFF393B40)).padding(8.dp),
            )
            if (ws == null) {
                Text("Ctrl+Shift+O to open a folder", color = Color(0xFF9DA0A8), fontSize = 12.sp, modifier = Modifier.padding(8.dp))
                return
            }
            val state = rememberLazyListState()
            LaunchedEffect(ws.selected) { if (ws.rows.isNotEmpty()) state.animateScrollToItem((ws.selected - 3).coerceAtLeast(0)) }
            LazyColumn(state = state) {
                itemsIndexed(ws.rows) { i, row ->
                    val sel = i == ws.selected && focus == Focus.TREE
                    Text(
                        text = (if (row.entry.isDir) (if (row.expanded) "\u25BE " else "\u25B8 ") else "   ") + row.entry.name,
                        color = if (row.entry.isDir) Color(0xFFDFE1E5) else Color(0xFFB0B3B8),
                        fontSize = 13.sp, maxLines = 1,
                        modifier = Modifier.fillMaxWidth()
                            .background(if (sel) Color(0xFF2E436E) else Color.Transparent)
                            .padding(start = (8 + row.depth * 12).dp, top = 3.dp, bottom = 3.dp, end = 4.dp),
                    )
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun FindBar() {
        val hi = Color.White
        val lo = Color(0xFF9DA0A8)
        Column(Modifier.fillMaxWidth().background(Color(0xFF393B40)).padding(8.dp)) {
            Text(
                text = "Find: $findText" + (if (!inReplField) "\u2588" else "") + "   $findInfo   " +
                    (if (caseSens) "[Aa]" else "[aa]") + (if (useRegex) " [.*]" else " [  ]"),
                color = if (!inReplField) hi else lo, fontSize = 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
            )
            if (replMode) {
                Text(
                    text = "Repl: $replText" + (if (inReplField) "\u2588" else ""),
                    color = if (inReplField) hi else lo, fontSize = 13.sp, fontFamily = FontFamily.Monospace, maxLines = 1,
                )
            }
            Text(
                text = "Enter next  Shift+Enter prev  Alt+C case  Alt+R regex" +
                    (if (replMode) "  Tab field  Enter(repl) replace  Ctrl+Enter all" else "  Ctrl+H replace"),
                color = lo, fontSize = 10.sp, maxLines = 1,
            )
        }
    }

    @androidx.compose.runtime.Composable
    private fun Palette() {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = 48.dp).width(420.dp).background(Color(0xFF2B2D30))) {
                Text(
                    text = (when (palMode) { PalMode.COMMANDS -> "> "; PalMode.SEARCH -> "/ "; PalMode.REMOTE -> "sftp "; else -> "" }) + query + "\u2588",
                    color = Color.White, fontFamily = FontFamily.Monospace, fontSize = 15.sp,
                    modifier = Modifier.fillMaxWidth().background(Color(0xFF393B40)).padding(10.dp),
                )
                val ws = workspace
                val hint = when {
                    palMode == PalMode.SEARCH -> if (palInfo.isEmpty()) "Type text, Enter to search all files" else palInfo
                    palMode == PalMode.FILES && ws == null -> "No folder open. Ctrl+Shift+O"
                    palMode == PalMode.FILES && matches.isEmpty() -> if (ws?.scanning == true) "Scanning..." else "No match"
                    palMode == PalMode.REMOTE -> palInfo
                    palMode == PalMode.COMMANDS && palRows.isEmpty() -> "No command"
                    else -> ""
                }
                if (hint.isNotEmpty()) Text(hint, color = Color(0xFF9DA0A8), fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                palRows.forEachIndexed { i, r ->
                    Text(
                        text = r.label, fontSize = 13.sp, maxLines = 1,
                        color = if (i == paletteSel) Color.White else Color(0xFFB0B3B8),
                        modifier = Modifier.fillMaxWidth()
                            .background(if (i == paletteSel) Color(0xFF2E436E) else Color.Transparent)
                            .padding(horizontal = 10.dp, vertical = 5.dp),
                    )
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun TabBar() {
        Row(
            Modifier.fillMaxWidth().background(Color(0xFF2B2D30)).horizontalScroll(rememberScrollState()),
        ) {
            docs.forEachIndexed { i, d ->
                val isActive = i == active
                Text(
                    text = (if (d.dirty) "\u25CF " else "") + d.name,
                    color = if (isActive) Color.White else Color(0xFF9DA0A8),
                    fontSize = 13.sp,
                    maxLines = 1,
                    modifier = Modifier
                        .background(if (isActive) Color(0xFF1E1F22) else Color(0xFF2B2D30))
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
        }
    }

    // Keyboard-first: shortcuts are handled before any view sees the key.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_GRAVE && event.isCtrlPressed) {
            if (event.action == KeyEvent.ACTION_DOWN) toggleTerminal()
            return true
        }
        if (focus == Focus.TERMINAL) {
            if (event.action == KeyEvent.ACTION_DOWN) term?.onKey(event)
            return true
        }
        if (focus == Focus.PALETTE) {
            if (event.action == KeyEvent.ACTION_DOWN) paletteKey(event)
            return true
        }
        if (focus == Focus.FIND || focus == Focus.GOTO) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                if (barKey(event)) return true
            } else if (!event.isCtrlPressed) {
                return true
            }
        }
        if (event.action == KeyEvent.ACTION_DOWN) {
            val ctrl = event.isCtrlPressed
            val alt = event.isAltPressed
            val shift = event.isShiftPressed
            if (ctrl && !alt) {
                when (event.keyCode) {
                    KeyEvent.KEYCODE_O -> {
                        if (shift) folderLauncher.launch(null) else openLauncher.launch(arrayOf("*/*"))
                        return true
                    }
                    KeyEvent.KEYCODE_P -> { openPalette(if (shift) PalMode.COMMANDS else PalMode.FILES); return true }
                    KeyEvent.KEYCODE_D -> if (focus == Focus.EDITOR) { editOp { EditOps.selectNext(it) }; return true }
                    KeyEvent.KEYCODE_L -> if (focus == Focus.EDITOR) { editOp { EditOps.selectLine(it) }; return true }
                    KeyEvent.KEYCODE_EQUALS, KeyEvent.KEYCODE_PLUS, KeyEvent.KEYCODE_NUMPAD_ADD -> { zoom(2f); return true }
                    KeyEvent.KEYCODE_MINUS, KeyEvent.KEYCODE_NUMPAD_SUBTRACT -> { zoom(-2f); return true }
                    KeyEvent.KEYCODE_R -> if (shift && focus == Focus.EDITOR) { openPalette(PalMode.REMOTE); return true }
                    KeyEvent.KEYCODE_F -> { if (shift) openPalette(PalMode.SEARCH) else openFind(false); return true }
                    KeyEvent.KEYCODE_SLASH -> if (focus == Focus.EDITOR) { editOp { EditOps.toggleComment(it, docs.getOrNull(active)?.scope) }; return true }
                    KeyEvent.KEYCODE_K -> if (shift && focus == Focus.EDITOR) { editOp { EditOps.deleteLines(it) }; return true }
                    KeyEvent.KEYCODE_RIGHT_BRACKET -> if (focus == Focus.EDITOR) { editOp { EditOps.indent(it, false) }; return true }
                    KeyEvent.KEYCODE_LEFT_BRACKET -> if (focus == Focus.EDITOR) { editOp { EditOps.indent(it, true) }; return true }
                    KeyEvent.KEYCODE_H -> { openFind(true); return true }
                    KeyEvent.KEYCODE_G -> { gotoText = ""; focus = Focus.GOTO; return true }
                    KeyEvent.KEYCODE_B -> { toggleSidebar(); return true }
                    KeyEvent.KEYCODE_E -> if (shift) { focusTree(); return true }
                    KeyEvent.KEYCODE_N -> { newDoc(); return true }
                    KeyEvent.KEYCODE_S -> { save(shift); return true }
                    KeyEvent.KEYCODE_W -> { closeActive(); return true }
                    KeyEvent.KEYCODE_TAB -> { switchBy(if (shift) -1 else 1); return true }
                }
            }
            if (alt && !ctrl && focus == Focus.EDITOR) {
                when (event.keyCode) {
                    KeyEvent.KEYCODE_Z -> { toggleWrap(); return true }
                    KeyEvent.KEYCODE_DPAD_UP -> { if (shift) editOp { EditOps.duplicate(it) } else editOp { EditOps.moveLines(it, -1) }; return true }
                    KeyEvent.KEYCODE_DPAD_DOWN -> { if (shift) editOp { EditOps.duplicate(it) } else editOp { EditOps.moveLines(it, 1) }; return true }
                }
            }
            if (ctrl && alt && event.keyCode == KeyEvent.KEYCODE_T) { cycleTheme(); return true }
            if (alt && !ctrl && event.keyCode in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9) {
                val idx = event.keyCode - KeyEvent.KEYCODE_1
                if (idx < docs.size) { active = idx }
                return true
            }
            if (focus == Focus.TREE) { treeKey(event); return true }
        }
        if (focus == Focus.TREE) return true
        return super.dispatchKeyEvent(event)
    }

    private fun goFocus(f: Focus) {
        focus = f
        if (f == Focus.EDITOR) editor?.requestFocus()
    }

    private fun toggleTerminal() {
        if (focus == Focus.TERMINAL) { goFocus(Focus.EDITOR); return }
        termOpen = true
        focus = Focus.TERMINAL
    }

    private fun toggleSidebar() {
        sidebar = !sidebar
        if (!sidebar && focus == Focus.TREE) goFocus(Focus.EDITOR)
    }

    private fun focusTree() {
        sidebar = true
        if (workspace == null) folderLauncher.launch(null) else goFocus(Focus.TREE)
    }

    private fun openFolder(uri: Uri, remember: Boolean) {
        try {
            contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: SecurityException) {
        }
        val ws = Workspace(this, uri)
        ws.loadRoot()
        workspace = ws
        sidebar = true
        if (remember) {
            prefs.edit().putString("tree", uri.toString()).apply()
            goFocus(Focus.TREE)
        }
    }

    private fun treeKey(event: KeyEvent) {
        val ws = workspace ?: run { goFocus(Focus.EDITOR); return }
        if (event.isCtrlPressed || event.isAltPressed) return
        val i = ws.selected
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> ws.selected = (i + 1).coerceAtMost(ws.rows.size - 1)
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> ws.selected = (i - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_DPAD_RIGHT -> ws.expand(i)
            KeyEvent.KEYCODE_DPAD_LEFT -> {
                val row = ws.rows.getOrNull(i)
                if (row != null && row.entry.isDir && row.expanded) ws.collapse(i)
                else ws.parentOf(i).let { if (it >= 0) ws.selected = it }
            }
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_SPACE -> {
                val row = ws.rows.getOrNull(i) ?: return
                if (row.entry.isDir) ws.toggle(i) else { openUri(row.entry.uri); goFocus(Focus.EDITOR) }
            }
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> goFocus(Focus.EDITOR)
        }
    }

    private fun openFind(replace: Boolean) {
        val ed = editor ?: return
        replMode = replace
        inReplField = false
        val c = ed.cursor
        if (c.isSelected) {
            val sel = ed.text.substring(c.left, c.right)
            if (sel.isNotEmpty() && !sel.contains('\n')) findText = sel
        }
        focus = Focus.FIND
        runSearch(jump = true)
    }

    private fun closeBar() {
        runCatching { editor?.searcher?.stopSearch() }
        findInfo = ""
        goFocus(Focus.EDITOR)
    }

    private fun runSearch(jump: Boolean) {
        val ed = editor ?: return
        if (findText.isEmpty()) {
            runCatching { ed.searcher.stopSearch() }
            findInfo = ""
            return
        }
        try {
            val type = if (useRegex) EditorSearcher.SearchOptions.TYPE_REGULAR_EXPRESSION
            else EditorSearcher.SearchOptions.TYPE_NORMAL
            ed.searcher.search(findText, EditorSearcher.SearchOptions(type, !caseSens))
        } catch (e: Exception) {
            findInfo = "bad pattern"
            return
        }
        handler.postDelayed({
            if (focus != Focus.FIND) return@postDelayed
            if (jump) runCatching { ed.searcher.gotoNext() }
            refreshInfo()
        }, 150)
    }

    private fun refreshInfo() {
        val ed = editor ?: return
        findInfo = runCatching {
            val n = ed.searcher.matchedPositionCount
            if (n == 0) "no matches" else "${ed.searcher.currentMatchedPositionIndex + 1}/$n"
        }.getOrDefault("")
    }

    /** Key handling while the find or go-to bar is open. True when consumed. */
    private fun barKey(event: KeyEvent): Boolean {
        val ctrl = event.isCtrlPressed
        val alt = event.isAltPressed
        val shift = event.isShiftPressed
        val k = event.keyCode
        if (focus == Focus.GOTO) {
            when (k) {
                KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> goFocus(Focus.EDITOR)
                KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                    val n = gotoText.toIntOrNull()
                    goFocus(Focus.EDITOR)
                    if (n != null) editor?.let { it.jumpToLine((n - 1).coerceIn(0, it.text.lineCount - 1)) }
                }
                KeyEvent.KEYCODE_DEL -> gotoText = gotoText.dropLast(1)
                else -> if (!ctrl && !alt) {
                    val c = event.unicodeChar
                    if (c in '0'.code..'9'.code) gotoText += c.toChar() else return true
                } else return false
            }
            return true
        }
        // FIND
        if (ctrl && k == KeyEvent.KEYCODE_ENTER) {
            if (replMode) runCatching { editor?.searcher?.replaceAll(replText) { refreshInfo() } }
            return true
        }
        if (alt && k == KeyEvent.KEYCODE_C) { caseSens = !caseSens; runSearch(false); return true }
        if (alt && k == KeyEvent.KEYCODE_R) { useRegex = !useRegex; runSearch(false); return true }
        if (ctrl) return when (k) {
            KeyEvent.KEYCODE_F -> { replMode = false; inReplField = false; true }
            KeyEvent.KEYCODE_H -> { replMode = true; true }
            else -> false // other shortcuts (save, tabs, ...) keep working
        }
        when (k) {
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> closeBar()
            KeyEvent.KEYCODE_TAB -> if (replMode) inReplField = !inReplField
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                val s = editor?.searcher ?: return true
                runCatching {
                    if (inReplField) { s.replaceCurrentMatch(replText); s.gotoNext() }
                    else if (shift) s.gotoPrevious() else s.gotoNext()
                }
                handler.postDelayed({ refreshInfo() }, 100)
            }
            KeyEvent.KEYCODE_DEL -> {
                if (inReplField) replText = replText.dropLast(1) else { findText = findText.dropLast(1); runSearch(true) }
            }
            else -> if (!alt) {
                val c = event.unicodeChar
                if (c > 31 && c != 127) {
                    if (inReplField) replText += c.toChar() else { findText += c.toChar(); runSearch(true) }
                }
            }
        }
        return true
    }

    private fun zoom(d: Float) {
        fontSize = (fontSize + d).coerceIn(8f, 40f)
        editor?.setTextSize(fontSize)
        prefs.edit().putFloat("font", fontSize).apply()
    }

    private fun toggleWrap() {
        wrap = !wrap
        editor?.isWordwrap = wrap
        toast(if (wrap) "Word wrap on" else "Word wrap off")
    }

    private fun editOp(f: (CodeEditor) -> Unit) {
        editor?.let { f(it) }
    }

    private fun openPalette(mode: PalMode = PalMode.FILES) {
        query = ""
        paletteSel = 0
        palMode = mode
        palInfo = ""
        searchedQuery = ""
        palRows = emptyList()
        updateMatches()
        focus = Focus.PALETTE
        if (mode == PalMode.REMOTE) remoteCd(remoteFs.cwd.ifEmpty { null })
    }

    private fun updateMatches() {
        when (palMode) {
            PalMode.FILES -> {
                val ws = workspace
                matches = if (ws == null) emptyList() else ws.files
                    .mapNotNull { e -> Workspace.fuzzy(query, e)?.let { e to it } }
                    .sortedBy { it.second }.take(8).map { it.first }
                palRows = matches.map { e -> PRow(e.path) { openUri(e.uri) } }
            }
            PalMode.COMMANDS -> {
                val q = query.lowercase().replace(" ", "")
                palRows = commands.filter { c ->
                    var i = 0
                    val n = c.name.lowercase()
                    for (ch in n) if (i < q.length && ch == q[i]) i++
                    i == q.length
                }.take(10).map { c -> PRow(c.name + "    " + c.keys) { c.run() } }
            }
            PalMode.SEARCH -> {}
            PalMode.REMOTE -> {
                val q = query.lowercase()
                val base = remoteFs.cwd
                val up = PRow("../", true) { remoteCd(parentOf(base)) }
                palRows = listOf(up) + remoteList.filter { q.isEmpty() || it.name.lowercase().contains(q) }.take(30).map { e ->
                    val full = (if (base.endsWith("/")) base else "$base/") + e.name
                    if (e.isDir) PRow(e.name + "/", true) { remoteCd(full) } else PRow(e.name) { openRemote(full) }
                }
            }
        }
        paletteSel = paletteSel.coerceIn(0, (palRows.size - 1).coerceAtLeast(0))
    }

    private fun parentOf(p: String): String? =
        if (p == "/" || p.isEmpty()) "/" else p.trimEnd('/').substringBeforeLast('/').ifEmpty { "/" }

    private fun remoteCd(path: String?) {
        palInfo = "Connecting..."
        Thread {
            try {
                val target = path ?: remoteFs.canon(".")
                val list = remoteFs.list(target)
                remoteFs.cwd = target
                runOnUiThread {
                    remoteList = list; query = ""; paletteSel = 0
                    palInfo = "${remoteFs.target ?: ""}  $target"
                    updateMatches()
                }
            } catch (e: Throwable) {
                runOnUiThread { palInfo = "Failed: ${e.message}"; remoteList = emptyList(); palRows = emptyList() }
            }
        }.start()
    }

    private fun openRemote(path: String) {
        val ex = docs.indexOfFirst { it.remote == path }
        if (ex >= 0) { active = ex; return }
        toast("Downloading...")
        Thread {
            try {
                val text = remoteFs.read(path)
                runOnUiThread {
                    val first = docs.singleOrNull()
                    if (first != null && first.uri == null && first.remote == null && !first.dirty && first.content.length == 0) docs.clear()
                    docs.add(Doc(null, path.substringAfterLast('/'), text).also { it.remote = path })
                    active = docs.size - 1
                }
            } catch (e: Throwable) {
                runOnUiThread { toast("Open failed: ${e.message}") }
            }
        }.start()
    }

    private fun runSearch() {
        val ws = workspace ?: run { palInfo = "No folder open"; return }
        val q = query
        if (q.isEmpty()) return
        searchedQuery = q
        palInfo = "Searching..."
        palRows = emptyList()
        Thread {
            val hits = ArrayList<PRow>()
            val files = ws.files
            for (e in files) {
                if (hits.size >= 60) break
                try {
                    val text = contentResolver.openInputStream(e.uri)?.use { it.readBytes() } ?: continue
                    if (text.size > 1_000_000 || text.take(2000).any { it == 0.toByte() }) continue
                    val lines = String(text).split("\n")
                    for ((i, l) in lines.withIndex()) {
                        if (l.contains(q, ignoreCase = true)) {
                            val ln = i + 1
                            hits.add(PRow("${e.path}:$ln  ${l.trim().take(80)}") { openAt(e.uri, ln) })
                            if (hits.size >= 60) break
                        }
                    }
                } catch (_: Exception) {
                }
            }
            runOnUiThread {
                if (searchedQuery == q) {
                    palRows = hits
                    paletteSel = 0
                    palInfo = if (hits.isEmpty()) "No results in ${files.size} files" else "${hits.size} results"
                }
            }
        }.start()
    }

    private fun openAt(uri: Uri, line: Int) {
        openUri(uri)
        handler.postDelayed({
            editor?.let { it.jumpToLine((line - 1).coerceIn(0, it.text.lineCount - 1)) }
        }, 300)
    }

    private fun paletteKey(event: KeyEvent) {
        val last = (palRows.size - 1).coerceAtLeast(0)
        when (event.keyCode) {
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> goFocus(Focus.EDITOR)
            KeyEvent.KEYCODE_P -> if (event.isCtrlPressed) goFocus(Focus.EDITOR) else typeChar(event)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                if (palMode == PalMode.SEARCH && query != searchedQuery) { runSearch(); return }
                val r = palRows.getOrNull(paletteSel)
                if (r != null && r.stay) { r.run(); return }
                goFocus(Focus.EDITOR)
                r?.run?.invoke()
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> paletteSel = (paletteSel + 1).coerceAtMost(last)
            KeyEvent.KEYCODE_DPAD_UP -> paletteSel = (paletteSel - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_N -> if (event.isCtrlPressed) paletteSel = (paletteSel + 1).coerceAtMost(last) else typeChar(event)
            KeyEvent.KEYCODE_DEL -> { query = query.dropLast(1); updateMatches() }
            else -> typeChar(event)
        }
    }

    private fun typeChar(event: KeyEvent) {
        if (event.isCtrlPressed || event.isAltPressed) return
        val c = event.unicodeChar
        if (c > 31 && c != 127) { query += c.toChar(); updateMatches() }
    }

    private fun newDoc() {
        docs.add(Doc(null, "untitled.txt", ""))
        active = docs.size - 1
    }

    private fun switchBy(delta: Int) {
        if (docs.size < 2) return
        active = (active + delta + docs.size) % docs.size
    }

    private fun cycleTheme() {
        val next = Syntax.themes[(Syntax.themes.indexOf(themeName) + 1) % Syntax.themes.size]
        themeName = next
        Syntax.setTheme(next)
        editor?.let { ed ->
            ed.colorScheme = Syntax.colorScheme()
            val doc = docs.getOrNull(active)
            if (doc != null) ed.setEditorLanguage(Syntax.language(doc.scope))
        }
        prefs.edit().putString("theme", next).apply()
    }

    private fun closeActive() {
        val doc = docs.getOrNull(active) ?: return
        if (doc.dirty && !doc.closeArmed) {
            doc.closeArmed = true
            toast("Unsaved changes. Ctrl+S to save, or Ctrl+W again to discard.")
            return
        }
        docs.removeAt(active)
        if (docs.isEmpty()) newDoc()
        active = active.coerceAtMost(docs.size - 1)
        editor?.tag = null // force reload of the new active doc
    }

    private fun openUri(uri: Uri) {
        val existing = docs.indexOfFirst { it.uri == uri }
        if (existing >= 0) { active = existing; return }
        try {
            try {
                contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            } catch (_: SecurityException) {
            }
            val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                ?: error("cannot open file")
            // Replace an untouched empty untitled tab instead of stacking tabs.
            val first = docs.singleOrNull()
            if (first != null && first.uri == null && !first.dirty && first.content.length == 0) docs.clear()
            docs.add(Doc(uri, displayName(uri), text))
            active = docs.size - 1
        } catch (e: Exception) {
            toast("Open failed: ${e.message}")
        }
    }

    private fun save(saveAs: Boolean) {
        val doc = docs.getOrNull(active) ?: return
        val rp = doc.remote
        if (rp != null && !saveAs) {
            Thread {
                try {
                    remoteFs.write(rp, doc.content.toString())
                    runOnUiThread { doc.dirty = false; doc.closeArmed = false; toast("Uploaded ${doc.name}") }
                } catch (e: Throwable) {
                    runOnUiThread { toast("Upload failed: ${e.message}") }
                }
            }.start()
            return
        }
        if (doc.uri == null || saveAs) saveAsLauncher.launch(doc.name) else write(doc)
    }

    private fun write(doc: Doc) {
        val uri = doc.uri ?: return
        try {
            contentResolver.openOutputStream(uri, "wt")?.bufferedWriter()?.use { it.write(doc.content.toString()) }
                ?: error("cannot open file for writing")
            doc.dirty = false
            doc.closeArmed = false
            toast("Saved ${doc.name}")
            // Extension may have changed (save as): re-apply language.
            editor?.let { it.setEditorLanguage(Syntax.language(doc.scope)) }
        } catch (e: Exception) {
            toast("Save failed: ${e.message}")
        }
    }

    private fun restoreSession() {
        val saved = prefs.getString("open", null)?.split("\n")?.filter { it.isNotBlank() } ?: return
        for (s in saved) {
            val uri = Uri.parse(s)
            try {
                val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() } ?: continue
                docs.add(Doc(uri, displayName(uri), text))
            } catch (_: Exception) {
            }
        }
        active = prefs.getInt("active", 0).coerceIn(0, (docs.size - 1).coerceAtLeast(0))
    }

    override fun onPause() {
        super.onPause()
        prefs.edit()
            .putString("open", docs.mapNotNull { it.uri?.toString() }.joinToString("\n"))
            .putInt("active", active)
            .apply()
    }

    private fun displayName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        } ?: (uri.lastPathSegment ?: "file")

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()
}
