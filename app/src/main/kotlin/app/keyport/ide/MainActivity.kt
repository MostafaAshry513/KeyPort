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
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.clickable
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.semantics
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
    /** Tabs closed since this session started, so Ctrl+Shift+T can put one back. */
    private val closedTabs = ClosedTabs()
    /** The tab File: Revert File to Saved warned about, and the edit count it warned at (see Revert.stillArmed). */
    private var revertArmDoc: Doc? = null
    private var revertArmEdits = -1
    private var active by mutableIntStateOf(0)
    private var cursorText by mutableStateOf("Ln 1, Col 1")
    private fun statusText(ed: KpEditor): String {
        val c = ed.cursor
        return "Ln ${c.leftLine + 1}, Col ${c.leftColumn + 1}" + (if (c.isSelected) " (${c.right - c.left} selected)" else "") + (if (ed.extras.isNotEmpty()) " [${ed.extras.size + 1} carets]" else "")
    }
    /**
     * The per-pane caret read: one line, from the app's own numbers, carrying BOTH panes' carets.
     *
     * It exists because the buffer alone cannot separate the two ways a split can put a character in the wrong place:
     * one caret shared by two views, and a Ctrl+1 that never returned focus, both leave the same buffer. With this
     * line a reader sees both numbers at once, so a shared caret reads as both panes at one column and a pane that
     * never took focus reads as its numbers not moving while the other pane's do. Logged only while a split is up,
     * once the caret settles, so a burst of selection events costs one line.
     */
    private val caretReadPending = java.util.concurrent.atomic.AtomicBoolean(false)

    private fun caretRead(ed: KpEditor) {
        if (!splitActive()) return
        if (!caretReadPending.compareAndSet(false, true)) return
        ed.postDelayed({
            caretReadPending.set(false)
            val l = ed1
            val r = ed2
            if (l == null || r == null || !splitActive()) return@postDelayed
            fun one(e: CodeEditor, tag: String): String {
                val c = e.cursor
                return "pane=$tag ln=${c.leftLine + 1} col=${c.leftColumn + 1} sel=${c.left}-${c.right}"
            }
            android.util.Log.i("KeyPort", "caret " + one(l, "L") + " | " + one(r, "R"))
        }, 400)
    }

    private var crumbs by mutableStateOf("")
    private var crumbKey = ""
    private var crumbSyms: List<Symbol> = emptyList()

    private var crumbDoc: Doc? = null
    private val crumbTask = Runnable {
        val doc = docs.getOrNull(active)
        if (doc == null || doc.content.length > 100_000) { crumbs = ""; return@Runnable }
        crumbKey = System.identityHashCode(doc).toString() + ":" + edits
        crumbDoc = doc
        crumbSyms = runCatching { SymbolOutline.extract(doc.content.toString(), doc.name) }.getOrDefault(emptyList())
        crumbs = Breadcrumb.label(crumbSyms, editor?.cursor?.leftLine ?: doc.caretLine)
    }

    /** Breadcrumb for [line]. Caret moves reuse the cached outline; after edits or a tab switch the outline is rebuilt 400 ms after the last change, and stale crumbs from another file are cleared at once. */
    private fun updateCrumbs(line: Int) {
        val doc = docs.getOrNull(active) ?: run { crumbs = ""; return }
        if (doc.content.length > 100_000) { crumbs = ""; return }
        val key = System.identityHashCode(doc).toString() + ":" + edits
        if (key == crumbKey && crumbDoc === doc) { crumbs = Breadcrumb.label(crumbSyms, line); return }
        if (crumbDoc !== doc) crumbs = ""
        handler.removeCallbacks(crumbTask)
        handler.postDelayed(crumbTask, 400)
    }

    private fun foldLayout(): FoldingLayout? {
        val l = editor?.layout as? FoldingLayout
        if (l == null) toast("Turn off word wrap (Alt+Z) to fold")
        return l
    }

    private fun docRanges(): List<FoldRange> = paneRanges(editor as? CodeEditor)

    /** Foldable blocks of the document shown in [ed] (not docs[active], which can be the other pane). */
    private fun paneRanges(ed: CodeEditor?): List<FoldRange> {
        val doc = (ed?.tag as? Doc) ?: docs.getOrNull(active) ?: return emptyList()
        val text = if (ed != null && ed.tag === doc) ed.text.toString() else doc.content.toString()
        return FoldRanges.forFile(doc.name, text.lines())
    }

    /** Ctrl+Shift+[ : fold the innermost block around the caret that is not folded yet. */
    private fun foldHere() {
        val ed = editor ?: return
        val l = foldLayout() ?: return
        val line = ed.cursor.leftLine
        val r = docRanges().filter { it.startLine <= line && line <= it.endLine && !l.isFoldedStart(it.startLine) }
            .maxByOrNull { it.startLine }
        if (r == null) { say("fold.none", "No block to fold here"); return }
        if (!l.fold(r.startLine, r.endLine)) { toast("Already folded"); return }
        if (line > r.startLine) ed.setSelection(r.startLine, ed.text.getColumnCount(r.startLine), false)
    }

    /** Ctrl+Shift+] : unfold the fold on the caret line. */
    private fun unfoldHere() {
        val ed = editor ?: return
        val l = foldLayout() ?: return
        if (!l.unfoldAt(ed.cursor.leftLine)) say("fold.nothing", "Nothing folded on this line")
    }

    private fun foldAllBlocks() {
        val ed = editor ?: return
        val l = foldLayout() ?: return
        val rs = docRanges()
        val top = rs.filter { r -> rs.none { o -> o !== r && o.startLine <= r.startLine && r.endLine <= o.endLine && (o.startLine != r.startLine || o.endLine != r.endLine) } }
        var n = 0
        for (r in top) if (l.fold(r.startLine, r.endLine)) n++
        val cl = ed.cursor.leftLine
        if (l.isHidden(cl)) { val r = l.ranges.first { cl > it.startLine && cl <= it.endLine }; ed.setSelection(r.startLine, ed.text.getColumnCount(r.startLine), false) }
        toast("Folded $n blocks")
    }

    private fun unfoldAllBlocks() { foldLayout()?.unfoldAll() }

    /** Selects the innermost block around the selection; running it again grows to the parent block. */
    private fun selectBlock() {
        val doc = docs.getOrNull(active) ?: return
        val ed = editor ?: return
        val lines = doc.content.toString().lines()
        val a = ed.cursor.leftLine
        val b = ed.cursor.rightLine
        val ranges = FoldRanges.forFile(doc.name, lines).filter { it.startLine <= a && b <= it.endLine }
        val r = ranges.filter { it.startLine < a || it.endLine > b || (ed.cursor.leftColumn > 0 || ed.cursor.rightColumn < lines[b].length) }
            .maxByOrNull { it.startLine } ?: ranges.maxByOrNull { it.startLine }
        if (r == null) { say("block.none", "No enclosing block"); return }
        runCatching { ed.setSelectionRegion(r.startLine, 0, r.endLine, lines[r.endLine].length) }
    }

    private fun foldCurrent(): String {
        val doc = docs.getOrNull(active) ?: return ""
        val line = editor?.cursor?.leftLine ?: 0
        val lines = doc.content.toString().lines()
        val r = FoldRanges.forFile(doc.name, lines).filter { it.startLine <= line && line <= it.endLine }.maxByOrNull { it.startLine }
        return if (r == null) "" else "${r.startLine + 1}-${r.endLine + 1}"
    }

    private var themeName by mutableStateOf("darcula")
    private var showWelcomeOn by mutableStateOf(true)
    /** F2 previews the rename plan and waits for a second Enter. Off unless settings.json asks for it; see Settings.renamePreview. */
    private var renamePreviewOn by mutableStateOf(false)
    private var ed1: CodeEditor? = null
    private var ed2: CodeEditor? = null
    private var otherDoc by mutableStateOf<Doc?>(null)
    private var focusRight by mutableStateOf(false)
    private fun splitActive() = otherDoc.let { it != null && docs.contains(it) }
    private val editor: CodeEditor? get() = if (focusRight && splitActive() && ed2 != null) ed2 else ed1
    private var workspace by mutableStateOf<Workspace?>(null)
    private var sidebar by mutableStateOf(false)
    private var sidePanel by mutableStateOf(SidePanel.EXPLORER)
    private var linkTick by mutableStateOf(0)
    private var gitTick by mutableStateOf(0)

    /** A tap on a Welcome row runs that shortcut's command, the same one the menu bar and the palette run. */
    private fun runWelcomeShortcut(key: String) {
        when (key) {
            "Ctrl+Shift+O" -> runCmdId("File: Open Folder")
            "Ctrl+P" -> runCmdId("Go: Quick Open File")
            "Ctrl+Shift+P" -> openPalette(PalMode.COMMANDS)
            "Ctrl+F / Ctrl+H" -> runCmdId("Search: Find")
            "Ctrl+Shift+F" -> runCmdId("Search: Find in Files")
            "Ctrl+G" -> runCmdId("Go: Go to Line")
            "Ctrl+Shift+[ / ]" -> runCmdId("Fold: Fold Block At Caret")
            "Ctrl+\\" -> runCmdId("View: Split Editor / Close Split")
            "Ctrl+`" -> runCmdId("View: Toggle Terminal")
            "F5" -> runCmdId("Run: Run Current File (server terminal)")
            "F9 / Ctrl+F5" -> runCmdId("Debug: Toggle Breakpoint")
            "Ctrl+B" -> runCmdId("View: Toggle Sidebar")
            "Ctrl+E" -> runCmdId("Go: Recent Files")
            "Remote menu" -> runCmdId("Remote: Join as Guest")
            else -> { }
        }
    }

    /** Activity bar: switch the side panel (and open the sidebar when hidden). */
    private fun showSidePanel(p: SidePanel) {
        sidePanel = p
        sidebar = true
        // The icon rail is on screen beside the Welcome page, so a tap on the Explorer icon there has to land
        // somewhere: without this it flipped a flag whose drawer the page suppresses (see clearWelcomeForTree).
        if (p == SidePanel.EXPLORER) clearWelcomeForTree()
        panelNote = ""
        // Cleared on a panel switch rather than in panelBegin(), because a write to this state during composition would
        // be undone by the panel that owns it after composition and put the two in a recomposition loop.
        panelBusy = false
        if (p == SidePanel.EXPLORER) goFocus(Focus.TREE) else { panelSel = 0; goFocus(Focus.PANEL) }
    }

    private enum class Focus { EDITOR, TREE, PALETTE, FIND, GOTO, TERMINAL, PANEL }
    private var focus by mutableStateOf(Focus.EDITOR)
    private var query by mutableStateOf("")
    /** The whole palette query is selected (Ctrl+A): typing, Backspace or a paste replaces it. */
    private var querySelected by mutableStateOf(false)
    private var paletteSel by mutableIntStateOf(0)
    // Keyboard selection inside the Search / Git / Run / Devices panels. Rows register their action in composition order.
    private var panelSel by mutableIntStateOf(0)
    private val panelActs = ArrayList<() -> Unit>()
    /** Each row's label, by the same index: the log line names the row a key acted on, not just its number. */
    private val panelLabels = ArrayList<String>()
    /** Last row count the panel logged, so the line is written when the rows change rather than every recomposition. */
    private var panelRowsLogged = -1
    /** The directory the last row-set line named, so a tree that is captured without the row count moving still gets a line. */
    private var panelDirLogged: String? = null
    /**
     * Each row's stable identity, by the same index, and the identity of the row the selection is on.
     *
     * AN INDEX IS NOT A ROW. A reload that replaces the list with the same number of rows - one file staged and another
     * appearing, a status that re-sorts - leaves panelSel pointing at the same slot and a different file, which is
     * quieter than pointing past the end: the highlight is on a row, Enter acts, and it acts on the wrong one. The
     * selection is therefore kept by identity and re-placed when the rows change.
     */
    private val panelKeys = ArrayList<String?>()
    private var panelSelKey: String? = null
    /** The Ctrl+Enter action of each panel row, by the same index: R11a opens a file's hunks from the git panel. */
    private val panelAltActs = ArrayList<(() -> Unit)?>()
    private var panelCount = 0
    /**
     * TRUE WHILE A PANEL'S OWN DATA IS STILL BEING READ. The Git panel sets it while the index read is in flight, so a
     * key that has nowhere to go can say which state it landed in instead of doing nothing. A key that is silently
     * eaten is indistinguishable from a dead row: the entry arm's Ctrl+Enter was swallowed for twenty seconds because
     * Refresh was the only row and Refresh has no second action, and nothing on screen said so.
     */
    private var panelBusy by mutableStateOf(false)
    /** Why the last key did nothing, shown in the panel; cleared as soon as a key does something. */
    private var panelNote by mutableStateOf("")
    /**
     * THE DIRECTORY THE GIT PANEL'S ROWS WERE READ FROM, NAMED ON THE PANEL ITSELF.
     *
     * Every git call in the panel goes through `git`, which is `GitRemote { remoteFs.exec(it) }` - one construction, over
     * SSH - so the rows are always the SERVER's tree. A local folder can be open in the editor at the same time, and
     * nothing on screen said which tree the panel was describing: a user could stage or commit against the server while
     * looking at their own project, and only find out afterwards. This is the state the header reads, set at the moment
     * of the read rather than read from remoteFs.cwd at draw time, so the path shown is the one those rows came from and
     * cannot disagree with them.
     */
    private var panelGitDir by mutableStateOf("")
    /**
     * THE ROW COUNT IS DECIDED BY THE BODY, NOT BY THE ROWS, AND THAT IS THE WHOLE POINT OF PASSING THE INDEX IN.
     *
     * Each panel body reads this as `PanelRow(panelCount++, ...)`, so the index is assigned by the scope that always
     * runs when a panel is composed, and never by a row's own recomposition. Before this the counter lived inside
     * PanelRow (`val idx = panelCount++`), and because a row reads panelSel and focus in its own body it recomposes
     * independently of the panel body that resets the count here. That produced the defect in BOTH directions, and both
     * were seen on the device:
     *
     *   row runs, body skipped  -> the same row registers again at a new index: "panel rows=1" at 06:54:53 became
     *                              "panel rows=2 [Refresh, Refresh]" at 06:54:58 with one Refresh on screen.
     *   body runs, row skipped  -> the count is reset here and the skipped row registers nothing: "panel rows=0 []"
     *                              with a row still drawn, and every key then answered "This panel has no rows to act on".
     *
     * An index computed at the call site cannot fail either way: a body pass counts every row it declares, whether or
     * not Compose re-runs that row, and a row that recomposes on its own never touches the counter.
     */
    private fun panelBegin() { panelCount = 0 }
    private fun panelVisible() = sidebar && sidePanel != SidePanel.EXPLORER
    private fun panelKey(event: KeyEvent) {
        val n = panelActs.size.coerceAtMost(panelCount)
        val before = panelSel
        // THE SELECTION IS LOGGED, BECAUSE NO DUMP CAN CARRY IT. No dump in this app has ever held a selected="true"
        // node - dev E's own comment in the row script says so - so a row that needs to know which row Enter acted on
        // has to read it here. One line per key: the index it moved from and to, the row count, the row's own label,
        // and what the key did. Without it every report of "Enter did nothing" is a guess about which row was selected.
        fun log(did: String) {
            android.util.Log.i("KeyPort", "panel key code=${event.keyCode} ctrl=${event.isCtrlPressed} " +
                "sel=$before->$panelSel of $n '${panelLabels.getOrNull(panelSel) ?: ""}' -> $did")
        }
        // Ctrl+Enter is the row's second action (the git panel opens the file's hunks with it), so it is read
        // before the bail-out that hands every other Ctrl chord back to the activity.
        if (event.isCtrlPressed && (event.keyCode == KeyEvent.KEYCODE_ENTER || event.keyCode == KeyEvent.KEYCODE_NUMPAD_ENTER)) {
            val alt = if (panelSel < n) panelAltActs.getOrNull(panelSel) else null
            if (alt != null) { panelNote = ""; alt.invoke(); log("alt") }
            else { panelSay(if (panelBusy) panelBusyNote() else "Ctrl+Enter: the selected row has no second action"); log("none") }
            return
        }
        if (event.isCtrlPressed || event.isAltPressed) { log("ignored"); return }
        if (n == 0) {
            if (event.keyCode == KeyEvent.KEYCODE_ESCAPE || event.keyCode == KeyEvent.KEYCODE_BACK) goFocus(Focus.EDITOR)
            else panelSay(if (panelBusy) panelBusyNote() else "This panel has no rows to act on")
            log("none")
            return
        }
        panelSel = panelSel.coerceIn(0, n - 1)
        var did = "none"
        fun settle() { panelSelKey = panelKeys.getOrNull(panelSel) }
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> {
                val was = panelSel
                panelSel = (panelSel + 1).coerceAtMost(n - 1)
                // A MOVE THAT COULD NOT MOVE IS THE OTHER SILENT SWALLOW. It happens while a panel is reading, when the
                // rows that would have received the selection are not on screen yet.
                if (panelSel == was && panelBusy) panelSay(panelBusyNote()) else if (panelSel != was) panelNote = ""
                did = if (panelSel == was) "no-move" else "move"
                settle()
            }
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> {
                val was = panelSel
                panelSel = (panelSel - 1).coerceAtLeast(0)
                if (panelSel == was && panelBusy) panelSay(panelBusyNote()) else if (panelSel != was) panelNote = ""
                did = if (panelSel == was) "no-move" else "move"
                settle()
            }
            KeyEvent.KEYCODE_MOVE_HOME -> { panelSel = 0; panelNote = ""; did = "home"; settle() }
            KeyEvent.KEYCODE_MOVE_END -> { panelSel = (n - 1).coerceAtLeast(0); panelNote = ""; did = "end"; settle() }
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_SPACE ->
                if (panelSel < n) { panelNote = ""; settle(); panelActs[panelSel].invoke(); did = "act" }
                else { panelSay(if (panelBusy) panelBusyNote() else "Nothing selected to act on"); did = "none" }
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> { panelNote = ""; goFocus(Focus.EDITOR); did = "close" }
            else -> did = "other"
        }
        log(did)
    }
    private fun panelSay(note: String) { panelNote = note }
    private fun panelBusyNote() = "Still reading this panel's data: the rows that take this key are not on screen yet"
    private var matches by mutableStateOf<List<Entry>>(emptyList())
    private enum class SidePanel { EXPLORER, SEARCH, GIT, RUN, DEVICES }

private class PRow(val label: String, val stay: Boolean = false, val alt: (() -> Unit)? = null, val run: () -> Unit)

/** One definition in the project index: what to show, where it is, and the file it came from. */
private class ProjectSymbol(val name: String, val kind: String, val path: String, val uri: Uri, val line: Int)
    private enum class PalMode { FILES, COMMANDS, SEARCH, REMOTE, INPUT, RFILES, RGREP, GIT, PROBLEMS, SYMBOLS, LIST }
    private var listAll: List<PRow> = emptyList()
    private var preview by mutableStateOf<MdDisplay?>(null)
    // Parses and flattens off the UI thread; the lambda is the hop back to it.
    private val previewLoader = MdPreview.Loader(
        mainPost = { runOnUiThread(it) },
        // THE GRAMMAR IS READ HERE; THE WORK HAPPENS ON THE LOADER'S THREAD. A fenced block is tokenized once per block,
        // before anything is drawn, and each slice carries the runs that fall inside it. Doing this in the pane put the
        // whole block on the frame, once per visible slice.
        tokenize = { language, code ->
            val ctx = this@MainActivity.applicationContext
            val grammar = if (ctx == null) null else MdCodeHighlight.grammarFor(ctx, language)
            if (grammar == null) emptyList() else MdCodeTokenizer.tokenize(grammar, code).spans
        },
    )
    /**
     * The document the pane is drawing. Two features read it: a tick refuses when the editor has moved to another
     * tab, and closing the pane records the position against this document rather than against the pane.
     *
     * It is declared once. The two branches that added it landed in the same batch and each carried its own copy,
     * so main had it twice - a conflicting declaration, which is a compile error rather than a shadowing bug.
     */
    private var previewDoc: Doc? = null
    /**
     * True while the preview is the one moving the caret.
     *
     * THE TWO DIRECTIONS FEED EACH OTHER OTHERWISE: the pane scrolls, the caret moves to follow it, that selection change
     * asks the pane to scroll to the caret, and the reader's scroll is yanked back to where it started. The flag says
     * which direction is driving, and it is cleared in the same call that sets it - the work between is synchronous.
     */
    private var caretFromPreview = false
    // Scroll handle for the preview's lazy list, which owns its own scroll state.
    private val previewCtl = MdPreviewView.Controller()
    /** where each document was last left in the pane: the tab remembers, so a second tab never inherits it */
    private val previewTop = HashMap<String, Int>()

    private fun previewKey(d: Doc): String = d.uri?.toString() ?: d.name

    /**
     * THE EDITOR UNDER THE PANE IS NOT READ ALOUD.
     *
     * The pane is drawn OVER the editor, not instead of it, so the editor stays attached - and an attached View
     * publishes its text to the accessibility tree whether or not anything covers it. Measured on 6fe4fbfb: with the
     * pane open the dump carried the CodeEditor node's whole raw document beside the pane's own nodes, so a screen
     * reader read the covered file from the top while the preview was the thing on screen.
     *
     * NOT A GLOBAL SETTING, AND NOT PERMANENT. The editor is hidden exactly while the pane is up and put back the
     * moment it closes: tools/qa/ux2_rows.sh finds the editor by its own content-desc to measure its bounds, so a node
     * left hidden would take every later row about the editor with it - a worse fault than the one being fixed. The
     * restore is the half that gets forgotten, so both halves are this one field and this one call, and the pane has
     * exactly two transitions to hang them on.
     */
    private var paneCoversEditor = false

    private fun editorA11yMode(): Int =
        if (paneCoversEditor) android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        else android.view.View.IMPORTANT_FOR_ACCESSIBILITY_AUTO

    /** Applied to an editor when it is created as well, so a pane that is already open covers the new view too. */
    private fun applyPaneCoversEditor(ed: CodeEditor) {
        ed.importantForAccessibility = editorA11yMode()
    }

    private fun setPaneCoversEditor(covered: Boolean) {
        paneCoversEditor = covered
        for (ed in listOfNotNull(ed1, ed2)) applyPaneCoversEditor(ed)
    }

    /** closes the pane, keeping the place it was left at for that document */
    private fun closePreview() {
        previewDoc?.let { previewTop[previewKey(it)] = previewCtl.top() }
        preview = null
        previewLoader.cancel()
        // THE RESTORE IS HERE AND NOWHERE ELSE, because this is the only place the pane closes.
        setPaneCoversEditor(false)
    }
    private var remoteTree by mutableStateOf<RemoteTree?>(null)
    private var showRemoteTree by mutableStateOf(false)
    private var bigViewer by mutableStateOf<BigViewerState?>(null)
    private var diffView by mutableStateOf<DiffViewState?>(null)
    private var snippetSession: SnippetSession? = null
    private var applyingSnippet = false
    private var problems by mutableStateOf<List<Diag>>(emptyList())
    /** The document [problems] describes. A tab switch does not re-check until the next edit, so the list
     *  outlives the document it came from; a key that stepped the caret by it would jump in a file it says
     *  nothing about. */
    private var problemsDoc: Doc? = null
    /** The problems that may be drawn for [doc]: the list is about the document it came from, or there is nothing to say. */
    private fun problemsFor(doc: Doc?): List<Diag> = ProblemCount.forDoc(problems, problemsDoc, doc)
    private val git by lazy { GitRemote { remoteFs.exec(it) } }

    /**
     * The same wrapper, running on this device instead of over SFTP.
     *
     * GitRemote takes the executor its owner supplies, so a local folder needs no second implementation of git - only a
     * second way to run the same commands. The shell is the terminal's own (LocalShell), so a Termux git and a system
     * git both resolve from PATH the way a user's would.
     */
    private val gitLocal by lazy { GitRemote { cmd -> LocalGit.run(localShell(), cmd) } }

    /** Asked once per process: a device does not gain or lose git while the app is open. */
    private val localGitInstalled by lazy { LocalGit.installed(localShell()) }

    /**
     * The open folder as a device path, or null when what is open is a server folder.
     *
     * The mapping is lspRootPath()'s: both questions are "where is this project on this device", and a second copy of
     * the answer is a second thing to keep in step with the tree URI.
     */
    private fun localFolderPath(): String? = lspRootPath()

    /**
     * The git that can see [dir]: the device's own for a local folder, the remote's otherwise.
     *
     * [localDir] is passed rather than looked up again because the panel's rows run on their own threads, and asking the
     * workspace a question from one of those is a state read whose answer can belong to a different composition than the
     * row that is acting. The panel already decided which folder it is showing; this only honours that decision.
     */
    private fun gitFor(dir: String, localDir: String?): GitRemote =
        if (!localDir.isNullOrEmpty() && dir == localDir) gitLocal else git

    /** The folder every git action names: the local one when a local folder is open, the server's cwd otherwise. */
    private fun gitDir(): String = LocalGit.dir(localFolderPath(), remoteFs.cwd)

    /** True when what is open is a folder on this device, which is the one case where git runs here. */
    private fun isLocalFolder(): Boolean = !localFolderPath().isNullOrEmpty()

    /** The shell git runs in: the terminal's own, resolved the same way the terminal resolves it. */
    /**
     * The shell git runs in: the terminal's own, resolved the same way the terminal resolves it.
     *
     * The lambda is passed in parentheses and not as a trailing lambda: [LocalShell.pickShell]'s last parameter is the
     * optional busybox path, so a trailing lambda lands on THAT and the call does not compile ("no value passed for
     * canExec", with the lambda read as String?). Every other call site in the tree is written this way.
     */
    private fun localShell(): String = LocalShell.pickShell({ java.io.File(it).canExecute() })

    /**
     * The wrapper for [gitDir], so the palette and the panels cannot act on a different folder than the one they show.
     *
     * It is the local wrapper whenever a local folder is open, not only when the path matches exactly: a panel can name a
     * subdirectory or a repo root below the open folder, and comparing paths there would hand that command to the server.
     */
    private fun gitNow(): GitRemote = if (isLocalFolder()) gitLocal else git

    /** A raw git command line (pull, push, rev-parse) run by whichever side owns the open folder. */
    private fun gitExec(cmd: String): String = if (isLocalFolder()) LocalGit.run(localShell(), cmd) else remoteFs.exec(cmd)

    /**
     * The device path behind [uri], or null when there is not one.
     *
     * A folder on the device is a Storage Access Framework tree, so the file's own path is not on the tab - only its
     * document id is. The two id shapes that carry a path are the same two [lspRootPath] already maps for the root, so
     * this reads a file's path the way the root's path is read; anything else (a cloud provider, a download id) has no
     * path to give, and null is that answer rather than a guess at one.
     */
    private fun devicePathOf(uri: android.net.Uri?): String? =
        LocalGit.devicePath(uri?.let { u -> runCatching { android.provider.DocumentsContract.getDocumentId(u) }.getOrNull() })

    /** The path git and its panes name for [doc]: the device's own when the folder is here, the server's otherwise. */
    private fun docGitPath(doc: Doc): String? = if (isLocalFolder()) devicePathOf(doc.uri) else doc.remote

    /**
     * ONE READ FOR EVERY GIT PANE, and a sentence naming which read failed when it does.
     *
     * Three panes (hunk diff, the hunk list, blame) need a file's text, and each used to reach for it in its own way.
     * A local folder makes that two reads with two failure modes, so it is one function: the device's own copy when the
     * folder is on the device, the server's otherwise. A failed read throws with the path and the reason, because the
     * panes already show a thrown message - and "nothing" is the one answer they must not give, since a pane that draws
     * no rows is indistinguishable from a file with no changes.
     */
    private fun gitRead(path: String, uri: String? = null): String = LocalRead.read(
        uri, path,
        { u -> contentResolver.openInputStream(android.net.Uri.parse(u))?.use { readLimited(it, 5_000_000) } },
        { p -> if (isLocalFolder()) java.io.File(p).readBytes() else remoteFs.read(p).toByteArray(Charsets.UTF_8) },
    )

    /**
     * The document uri of the tab whose git path is [path], when it has one.
     *
     * A tab opened from a granted folder carries the grant; a tab opened by path does not. Handing the uri to the read is
     * what makes a picker-granted folder readable without All-files access - the read the panes could not do before.
     */
    private fun uriFor(path: String): String? = docs.firstOrNull { docGitPath(it) == path }?.uri?.toString()
    private var hoverText by mutableStateOf("")
    private var sigText by mutableStateOf("")
    /** A message that has to outlive a toast: it goes on the status line, which persists and is in the a11y tree. */
    private var statusMsg by mutableStateOf("")

    /**
     * THE ONE MESSAGE THAT MUST OUTLIVE A KEYSTROKE. statusMsg is cleared by the next ACTION_DOWN in dispatchKeyEvent,
     * because a status message belongs to the last thing that happened and the next key is the user moving on. That rule
     * is wrong for exactly one message: the root switch says "Terminal restarted in /X", which is about the terminal the
     * user is already in, so their next key is a key IN that terminal. Cleared by a keystroke, it could only be read by
     * someone who stopped typing.
     *
     * So it is not a status message: it is cleared when it stops being true, which is the last terminal closing, the
     * project folder changing again, or another switch replacing it.
     */
    private var termNotice by mutableStateOf("")

    /**
     * Show [msg] on the status line until the user does something else. No timer: a message that vanishes on a
     * clock is a toast with a longer fuse, and any test that has to catch it inside that window is a flake.
     */
    private fun say(msg: String) {
        // A newer message is the newer news: the standing terminal notice gives way to it rather than masking it.
        termNotice = ""
        statusMsg = msg
    }

    /**
     * The same, with the id of the site that said it: a row asserts which command answered, and a wording change
     * does not break the row. Debug only, on the same channel as the language-server lines, so one filter sees both.
     */
    private fun say(id: String, msg: String) {
        termNotice = ""
        statusMsg = msg
        logSaid(id, msg)
    }

    /**
     * The log half of [say], on its own, for a message that has to be recorded under an id without taking the standing
     * notice down. A row should be able to assert which site spoke from the id rather than from the wording: the prose
     * of a notice is allowed to improve, and a row that quotes it reds on a better sentence, which reads as a product
     * gap and is not one.
     */
    private fun logSaid(id: String, msg: String) {
        if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, LspOutcome.status(id, msg))
    }

    /** The three git commands that answer "not in a repo" the same way. One message, one place. */
    private fun noRepo() = say("git.norepo", "Not in a git repo")
    private var sigSeq = 0
    @Volatile private var lsp: LspClient? = null
    @Volatile private var lspWarming = false              // local language server warm-up
    private val lspWarmingRemote = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()   // remote warm-ups, one per file
    private var gitRoot = ""
    private var filesSrc: List<Entry>? = null
    private var filePaths: List<String> = emptyList()
    private var inputPrompt = ""
    private var inputAction: (String) -> Unit = {}
    private var remoteAll: List<String> = emptyList()
    /**
     * THE AUTOSAVE MODE, NOT A BOOLEAN. settings.json has been able to say `"autosave": "afterDelay"` with an
     * `autosaveDelayMs` beside it since F17, and the activity kept one boolean and used it in exactly one place - the
     * save on leaving the foreground - so the delay was a setting with no reader. [AutoSave] holds the rule and
     * [autoSaveSoon] the timer; [autosave] stays the question the rest of the file asks, "does any mode save at all".
     */
    private var autosaveMode by mutableStateOf(AutosaveMode.OFF)
    /** The delay the AFTER_DELAY mode uses, mirroring settings.json's autosaveDelayMs and clamped by [AutoSave]. */
    private var autosaveDelayMs = 1000
    /**
     * WHETHER A DELAYED SAVE MAY UPLOAD A REMOTE TAB, and off unless the user turned it on by name.
     *
     * A refusal on the network costs more than a refusal on the disk - the server copy is the only copy, and the round
     * trip can fail for reasons that have nothing to do with the file - so this is not folded into the autosave mode.
     * The palette command `File: Toggle Auto Save on the Server (SFTP)` says in words what it turns on.
     */
    private var autosaveRemote = false
    /** Format the buffer with the file's formatter before the write. Off unless the user asks; Python only. */
    private var formatOnSave = false
    private val autosave get() = autosaveMode != AutosaveMode.OFF
    private val remoteFs by lazy { RemoteFs(vault) }
    private var remoteList: List<RemoteEntry> = emptyList()
    private var palMode by mutableStateOf(PalMode.FILES)
    private var palRows by mutableStateOf<List<PRow>>(emptyList())
    private var palInfo by mutableStateOf("")
    private var searchedQuery = ""
    /** Folder prefix the project search is limited to, or null for the whole workspace (Search: Find in Files in This File's Folder). */
    private var searchScope: String? = null
    /** File-name glob the project search is limited to, or null for every file (Search: Find in Files Matching a Pattern). */
    private var searchNameFilter: String? = null
    /** The labels of the last Find in Files run, so the results can be copied out (Search: Copy the Last Find-in-Files Results). */
    private var lastSearchLines: List<String> = emptyList()
    /** A palette row. [id] is the bindable command id; [keys] is the chord the row advertises. */
    private class Cmd(val name: String, val id: String? = null, val keys: String = "", val run: () -> Unit) {
        /**
         * THE TWO-ARGUMENT FORM THIS BRANCH'S ROWS USE: `Cmd("Edit: X", "")` says "no chord", `Cmd("Edit: X", "Ctrl+Y")`
         * says which one. Main's rows pass [id] and [keys] by name; both forms mean the same thing, and keeping this one is
         * what lets the merge keep both sides' rows without rewriting 256 of them.
         */
        constructor(name: String, keys: String, run: () -> Unit) : this(name, null, keys, run)
    }

    /**
     * THE CHORD A PALETTE ROW SHOWS, READ FROM THE LOADED KEYMAP WHEN THE ROW IS DRAWN.
     *
     * Two decisions are in this function and both are the point of it:
     *
     * A COMMAND WITH NO ID SHOWS NOTHING. Sixty-seven palette entries are labels and lambdas with no command id at
     * all, so nothing in the table can vouch for the chord they used to print. A blank cell is a gap a reader can see;
     * the old literal was a chord nothing had verified, which is how the palette came to advertise a chord the table
     * did not carry. The count of null ids is ratcheted by tools/qa/palette_ids_check.py, so the blank cells can only
     * get rarer.
     *
     * IT READS THE LOADED KEYMAP, NOT Keymap.DEFAULTS. A user who rebinds a command in keybindings.json, or removes a
     * default with "-id", would still be shown the shipped chord by DEFAULTS - the same lie in a new place. What the
     * row must promise is the chord that will actually run.
     */
    private fun chordSuffix(id: String?): String {
        val label = chordLabel(id)
        return if (label.isEmpty()) "" else "    " + label
    }

    /** Every chord the table holds for [id], as a reader writes it: "Ctrl+K Ctrl+T" for a sequence, "A, B" for two. */
    private fun chordLabel(id: String?): String {
        if (id == null) return ""
        return keymap.bindings.filter { it.command == id }.map { it.seq.toString() }.distinct()
            .joinToString(", ") { seq -> seq.split(' ').joinToString(" ") { prettyChord(it) } }
    }

    /** "ctrl+shift+p" -> "Ctrl+Shift+P". A two-chord sequence keeps its space, the way VS Code writes it. */
    private fun prettyChord(chord: String): String = chord.split('+').joinToString("+") { p ->
        when (p) {
            "ctrl" -> "Ctrl"; "shift" -> "Shift"; "alt" -> "Alt"; "meta" -> "Meta"
            "enter" -> "Enter"; "tab" -> "Tab"; "escape" -> "Esc"; "space" -> "Space"; "backslash" -> "\\"
            "plus" -> "="; "pageup" -> "PgUp"; "pagedown" -> "PgDn"
            "up" -> "Up"; "down" -> "Down"; "left" -> "Left"; "right" -> "Right"
            "home" -> "Home"; "end" -> "End"; "delete" -> "Del"; "insert" -> "Ins"
            else -> if (p.length == 1) p.uppercase() else p.replaceFirstChar { it.uppercase() }
        }
    }
    private val commands: List<Cmd> by lazy { listOf(
        Cmd("File: Save", id = "file.save", "Ctrl+S") { save(false) },
        Cmd("File: Save As", id = "file.saveAs", "Ctrl+Shift+S") { save(true) },
        Cmd("File: Open File", id = "file.open", "Ctrl+O") { launchFilePicker() },
        Cmd("File: Open Folder", id = "file.openFolder", "Ctrl+Shift+O") { launchFolderPicker(null) },
        Cmd("File: Open Subfolder", "") { subfolderPicker() },
        Cmd("File: Open Folder at Path", "") { openFolderAtPathPrompt() },
        Cmd("File: New File", id = "file.new", "Ctrl+N") { newDoc() },
        Cmd("File: Close File", id = "tab.close", "Ctrl+W") { closeActive() },
        Cmd("File: Close Other Tabs", id = "file.closeOthers", "Ctrl+Alt+W") { closeTabs(true) },
        Cmd("File: Close All Tabs", id = "file.closeAll", "") { closeTabs(false) },
        Cmd("File: Close Saved Tabs", "") { closeSavedTabs() },
        Cmd("File: Close Tabs to the Right", "") { closeTabsSide(true) },
        Cmd("File: Close Tabs to the Left", "") { closeTabsSide(false) },
        Cmd("File: Reopen Closed File", id = "file.reopenClosed", "Ctrl+Shift+T") { reopenClosed() },
        Cmd("File: Revert File to Saved", id = "file.revert", "") { revertActive() },
        Cmd("File: Save All", id = "file.saveAll", "Ctrl+Alt+S") { saveAll() },
        Cmd("File: New File in Explorer", "") { explorerCommand("file.explorerNewFile") },
        Cmd("File: New Folder in Explorer", "") { explorerCommand("file.explorerNewFolder") },
        Cmd("File: Rename Selected in Explorer", "") { explorerCommand("file.explorerRename") },
        Cmd("File: Delete Selected in Explorer", "") { explorerCommand("file.explorerDelete") },
        Cmd("File: Copy Explorer Path", "") { explorerCopySelectedPath() },
        Cmd("File: Refresh Explorer", "") { refreshExplorer() },
        Cmd("File: Collapse All Folders", "") { collapseExplorerAll() },
        Cmd("View: Toggle Sidebar", id = "view.toggleSidebar", "Ctrl+B") { toggleSidebar() },
        Cmd("View: Explorer Panel", id = "view.explorerPanel", "") { showSidePanel(SidePanel.EXPLORER) },
        Cmd("View: Explorer Tree", id = "view.explorerTree", "Ctrl+Shift+E") { focusTree() },
        Cmd("View: Search Panel", id = "view.searchPanel", "") { showSidePanel(SidePanel.SEARCH) },
        Cmd("View: Git Panel", id = "view.gitPanel", "") { showSidePanel(SidePanel.GIT) },
        Cmd("View: Run Panel", id = "view.runPanel", "") { showSidePanel(SidePanel.RUN) },
        Cmd("View: Devices Panel", id = "view.devicesPanel", "") { showSidePanel(SidePanel.DEVICES) },
        Cmd("View: Toggle Terminal", id = "view.toggleTerminal", "Ctrl+`") { toggleTerminal() },
        Cmd("View: Show / Hide Terminal Panel", id = "view.togglePanel", "Ctrl+J") { togglePanel() },
        Cmd("View: Cycle Color Theme", id = "view.cycleTheme", "Ctrl+Alt+T") { cycleTheme() },
        Cmd("View: Set the Color Theme...", "") { pickTheme() },
        Cmd("Go: Quick Open File", id = "palette.files", "Ctrl+P") { openPalette(PalMode.FILES) },
        Cmd("Go: Recent Files", id = "palette.recent", "Ctrl+E") { showRecentFiles() },
        Cmd("Go: Command Palette", id = "palette.commands", "Ctrl+Shift+P") { openPalette(PalMode.COMMANDS) },
        Cmd("Go: Next Tab", id = "tab.next", "Ctrl+Tab") { switchBy(1) },
        Cmd("Go: Previous Tab", id = "tab.prev", "Ctrl+Shift+Tab") { switchBy(-1) },
        Cmd("Remote: Join as Guest", "") { startActivity(Intent(this, LinkTerminalActivity::class.java)) },
        Cmd("Remote: Server Folder in Sidebar (toggle)", id = "remote.tree", "Alt+E") { toggleRemoteTree() },
        Cmd("Remote: New File in Server Tree", "") { remoteExplorerCommand("remote.treeNewFile") },
        Cmd("Remote: New Folder in Server Tree", "") { remoteExplorerCommand("remote.treeNewFolder") },
        Cmd("Remote: Rename Selected in Server Tree", "") { remoteExplorerCommand("remote.treeRename") },
        Cmd("Remote: Delete Selected in Server Tree", "") { remoteExplorerCommand("remote.treeDelete") },
        Cmd("Remote: Copy Server Tree Path", "") { remoteCopySelectedPath() },
        Cmd("Remote: Refresh Server Tree", "") { refreshServerTree() },
        Cmd("Remote: Collapse All Server Folders", "") { collapseServerTreeAll() },
        Cmd("Terminal: New Terminal", id = "terminal.new", "Ctrl+Shift+`") { newTerminal() },
        Cmd("View: Split Editor / Close Split", id = "view.split", "Ctrl+\\") { toggleSplit() },
        Cmd("View: Focus Left Pane", id = "view.focusLeft", "Ctrl+1") { focusPane(false) },
        Cmd("View: Focus Right Pane", id = "view.focusRight", "Ctrl+2") { focusPane(true) },
        Cmd("View: Open Menu Bar", id = "view.menuBar", "F10") { openMenuBar() },
        Cmd("View: Focus Next Part", id = "view.nextPart", "F6") { focusNextPart(1) },
        Cmd("View: Focus Previous Part", id = "view.prevPart", "Shift+F6") { focusNextPart(-1) },
        Cmd("Terminal: Close Terminal", id = "terminal.close", "Ctrl+Shift+W") { closeTerminal() },
        Cmd("Go: Recent Folders", "") { showRecentFolders() },
        Cmd("Go: Go to Line", id = "goto.line", "Ctrl+G") { gotoText = ""; focus = Focus.GOTO },
        Cmd("Go: Go to Line from Clipboard", "") { gotoLineFromClipboard() },
        Cmd("Go: Go to Line from Selection", "") { gotoLineFromSelection() },
        Cmd("Go: Next Blank Line", "") { gotoBlankLine(true) },
        Cmd("Go: Previous Blank Line", "") { gotoBlankLine(false) },
        Cmd("Go: Go to Start of File", "") { editOp { (it as? KpEditor)?.gotoFileStart() } },
        Cmd("Go: Go to End of File", "") { editOp { (it as? KpEditor)?.gotoFileEnd() } },
        Cmd("File: Copy Path", "") { copyDocPath(false) },
        Cmd("File: Copy Shell-Quoted Path", "") { copyShellPath() },
        Cmd("File: Copy as Markdown Link", "") { copyMarkdownLink() },
        Cmd("File: Copy This File's Folder", "") { copyThisFileFolder() },
        Cmd("File: Copy This File's URI", "") { copyThisFileUri() },
        Cmd("File: Copy the File's Statistics", id = "file.copyStats", "") { copyFileStatistics() },
        Cmd("File: Copy the Open Tabs", "") { copyOpenTabs() },
        Cmd("File: Copy This File's Name Without Extension", "") { copyThisFileStem() },
        Cmd("File: Copy the Selection's Line Range", "") { copySelectionRangeRef() },
        Cmd("File: Copy Relative Path", "") { copyDocPath(true) },
        Cmd("File: Copy File Name", "") { copyFileName() },
        Cmd("File: Copy Line Reference", "") { copyLineRef() },
        Cmd("File: Copy Folder Path", "") { copyFolderPath() },
        Cmd("File: Copy Folder Name", "") { copyFolderName() },
        Cmd("Remote: Browse Server Files (SFTP)", id = "remote.browse", "Ctrl+Shift+R") { openPalette(PalMode.REMOTE) },
        Cmd("Remote: Quick Open File", "Alt+P") { openPalette(PalMode.RFILES) },
        Cmd("Remote: Search in Files (grep)", "Alt+G") { openPalette(PalMode.RGREP) },
        Cmd("Remote: Disconnect SFTP", "") { remoteFs.close(); toast("SFTP closed") },
        Cmd("Remote: Pair Devices (room code)", "") { toggleLinkPairing() },
        Cmd("Remote: Linked Devices (view / access / kick)", "") { showLinkedDevices() },
        Cmd("Remote: Link Self-Test", "") { linkSelfTest() },
        Cmd("File: Toggle Auto Save (on focus loss)", "") { setAutoSaveMode(if (autosave) AutosaveMode.OFF else AutosaveMode.ON_FOCUS_CHANGE) },
        Cmd("File: Toggle Auto Save (after a delay)", "") { setAutoSaveMode(if (autosaveMode == AutosaveMode.AFTER_DELAY) AutosaveMode.OFF else AutosaveMode.AFTER_DELAY) },
        Cmd("File: Toggle Auto Save on the Server (SFTP)", "") { toggleAutoSaveRemote() },
        Cmd("File: Toggle Format on Save (Python)", "") { toggleFormatOnSave() },
        Cmd("Python: Hover Docs at Cursor (pylsp)", id = "lsp.hover", "Alt+H") { hoverAtCursor() },
        Cmd("Markdown: Preview", id = "markdown.preview", "Ctrl+Shift+V") { showPreview() },
        Cmd("Markdown: Copy HTML", "") { copyMarkdownHtml() },
        Cmd("Markdown: Copy Plain Text", "") { copyMarkdownPlain() },
        Cmd("Markdown: Copy Link Targets", "") { copyMarkdownLinkTargets() },
        Cmd("Markdown: Copy the Headings", "") { copyMarkdownHeadings() },
        Cmd("Markdown: Copy as a Quote", "") { copyMarkdownQuote() },
        Cmd("Markdown: Export HTML...", "") { exportMarkdownHtml() },
        Cmd("Markdown: Insert Table of Contents", "") { insertToc() },
        Cmd("Markdown: Rename Heading...", "") { renameHeading() },
        Cmd("Markdown: Check Links", "") { checkMarkdownLinks() },
        Cmd("Markdown: Insert Link...", "") { insertMarkdownLink() },
        Cmd("Markdown: Link Selection to Clipboard URL", "") { linkSelectionToClipboard() },
        Cmd("Markdown: Insert Image...", "") { insertMarkdownImage() },
        Cmd("Markdown: Insert Footnote...", "") { insertMarkdownFootnote() },
        Cmd("Markdown: Next Heading", "") { stepMarkdownHeading(true) },
        Cmd("Markdown: Previous Heading", "") { stepMarkdownHeading(false) },
        Cmd("Markdown: Select the Current Section", "") { selectMarkdownSection() },
        Cmd("Markdown: Continue Task List", "") { continueTaskList() },
        Cmd("Markdown: Make Task Item", "") { makeMarkdownTask() },
        Cmd("Markdown: Wrap in Code Block", "") { wrapMarkdownCodeBlock() },
        Cmd("Markdown: Wrap in Code Block with Language...", "") { wrapMarkdownCodeBlockWithLanguage() },
        Cmd("Markdown: Toggle Task Checkbox at Caret", "") { toggleTaskAtCaret() },
        Cmd("Markdown: Toggle Every Task in the Selection", "") { toggleTasksInSelection() },
        Cmd("Markdown: Insert a Task List...", "") { insertMarkdownTasks() },
        Cmd("Markdown: Insert a Horizontal Rule", "") { insertMarkdownRule() },
        Cmd("Markdown: Toggle Bold", "") { toggleMarkdownEmphasis("**", "markdown.bold", "bold") },
        Cmd("Markdown: Toggle Italic", "") { toggleMarkdownEmphasis("_", "markdown.italic", "italic") },
        Cmd("Markdown: Toggle Inline Code", "") { toggleMarkdownEmphasis("`", "markdown.inlineCode", "inline code") },
        Cmd("Markdown: Toggle Strikethrough", "") { toggleMarkdownEmphasis("~~", "markdown.strikethrough", "strikethrough") },
        Cmd("Markdown: Toggle Heading (H1/H2/H3)", "") { toggleMarkdownHeading() },
        Cmd("Markdown: Toggle List Marker (bullet/number/task)", "") { toggleMarkdownList() },
        Cmd("Markdown: Toggle Blockquote", "") { toggleMarkdownQuote() },
        Cmd("Markdown: Insert Table...", "") { insertMarkdownTable() },
        Cmd("Markdown: Convert Selection to Table", "") { markdownTableFromSelection() },
        Cmd("Markdown: Copy the Table as CSV", "") { copyMarkdownTableAsCsv() },
        Cmd("Markdown: Copy the Table as TSV", id = "markdown.tableToTsv", "") { copyMarkdownTableAsTsv() },
        Cmd("Python: Go to Definition", id = "lsp.gotoDefinition", "F12") { lspDefinition() },
        Cmd("Python: Go to Type Definition", id = "lsp.typeDefinition", "Ctrl+Shift+Y") { lspTypeDefinition() },
        Cmd("Python: Find References", id = "lsp.references", "Shift+F12") { lspReferences() },
        Cmd("Terminal: Next", "Ctrl+PgDn") { switchTerminal(1) },
        Cmd("Terminal: Previous", "Ctrl+PgUp") { switchTerminal(-1) },
        Cmd("View: Terminal Full Screen", "") {
            termFull = !termFull
            android.util.Log.i("KeyPort", "term.band full=$termFull")
            say("term.band", if (termFull) "Terminal takes the whole column" else "Terminal shares the column again")
        },
        Cmd("Terminal: Copy Output", "") { copyTerminalOutput() },
        Cmd("Terminal: Paste from Clipboard", "") { pasteIntoTerminal() },
        Cmd("Terminal: Find in Output", "") { findInTerminal() },
        Cmd("Terminal: Find Previous in Output", "") { findInTerminalPrev() },
        Cmd("Terminal: Interrupt (Ctrl+C)", "") { if (term?.interrupt() != true) say("terminal.interrupt", "No terminal to interrupt") },
        Cmd("Terminal: Send EOF (Ctrl+D)", "") { if (term?.sendEof() != true) say("terminal.eof", "No terminal to send EOF to") },
        Cmd("Terminal: Send Tab", "") { if (term?.sendTab() != true) say("terminal.tab", "No terminal to send Tab to") },
        Cmd("Terminal: Send Escape", "") { if (term?.sendEsc() != true) say("terminal.esc", "No terminal to send Escape to") },
        Cmd("Terminal: Cursor Up", "") { terminalCursor('U') },
        Cmd("Terminal: Cursor Down", "") { terminalCursor('D') },
        Cmd("Terminal: Cursor Left", "") { terminalCursor('L') },
        Cmd("Terminal: Cursor Right", "") { terminalCursor('R') },
        Cmd("Terminal: Home", "") { terminalEdge(false) },
        Cmd("Terminal: End", "") { terminalEdge(true) },
        Cmd("Terminal: Clear Screen (Ctrl+L)", "") { if (term?.sendClear() != true) say("terminal.clear", "No terminal to clear") },
        Cmd("Terminal: Delete Previous Word (Ctrl+W)", "") { if (term?.sendKillWord() != true) say("terminal.killWord", "No terminal to delete a word in") },
        Cmd("Terminal: Clear Input Line (Ctrl+U)", "") { if (term?.sendKillLine() != true) say("terminal.killLine", "No terminal to clear the input line in") },
        Cmd("Terminal: Delete to End of Line (Ctrl+K)", "") { if (term?.sendKillToEnd() != true) say("terminal.killToEnd", "No terminal to delete to the end of the line in") },
        Cmd("Terminal: Yank (Ctrl+Y)", "") { if (term?.sendYank() != true) say("terminal.yank", "No terminal to yank into") },
        Cmd("Terminal: Suspend the Foreground Job (Ctrl+Z)", "") { if (term?.sendSuspend() != true) say("terminal.suspend", "No terminal to suspend a job in") },
        Cmd("Terminal: Beginning of Line (Ctrl+A)", "") { if (term?.sendLineStart() != true) say("terminal.lineStart", "No terminal to move in") },
        Cmd("Terminal: End of Line (Ctrl+E)", "") { if (term?.sendLineEnd() != true) say("terminal.lineEnd", "No terminal to move in") },
        Cmd("Terminal: Run the Selected Text", "") { runSelectionInTerminal() },
        Cmd("Terminal: Scroll to the Top of the Scrollback", "") { if (term?.scrollToTop() != true) say("terminal.scrollTop", "No terminal to scroll") },
        Cmd("Terminal: Scroll to the Bottom", "") { if (term?.scrollToBottom() != true) say("terminal.scrollBottom", "No terminal to scroll") },
        Cmd("Terminal: Reverse History Search (Ctrl+R)", "") { if (term?.sendHistorySearch() != true) say("terminal.historySearch", "No terminal to search history in") },
        Cmd("Terminal: Copy mode", "Ctrl+Alt+M") { term?.let { it.startCopyMode(); termOpen = true; goFocus(Focus.TERMINAL) } },
        Cmd("Terminal: Show SSH Public Key", "") { if (term == null) newTerminal(); term?.let { it.showSshKey(); termOpen = true; goFocus(Focus.TERMINAL) } },
        Cmd("Terminal: SSH connect", "") { promptInput("ssh user@host[:port]") { t -> if (term == null) newTerminal(); term?.let { it.sshConnect(t.trim().removePrefix("ssh ").trim()); termOpen = true; goFocus(Focus.TERMINAL) } } },
        Cmd("Terminal: Local shell (new tab)", id = "terminal.new", "") { newTerminal() },
        Cmd("Python: Rename Symbol", id = "lsp.rename", "F2") { lspRename() },
        Cmd("Python: Quick Fix", id = "lsp.quickfix", "Ctrl+.") { lspQuickFix() },
        Cmd("Python: Format Document", id = "lsp.format", "Alt+Shift+F") { lspFormat() },
        Cmd("Python: Organize Imports", "") { organizeImports() },
        Cmd("Python: Run Nearest Test", "") { runNearestTest() },
        Cmd("Python: Run Test Class at Caret", "") { runTestClassAtCaret() },
        Cmd("Python: Run Tests in Current File", "") { runTestsInFile() },
        Cmd("Python: Insert Main Guard", "") { insertMainGuard() },
        Cmd("Python: Insert Shebang", "") { insertShebang() },
        Cmd("Python: Insert Docstring", "") { insertDocstring() },
        Cmd("Settings: Open Settings", id = "settings.ui", "") { showSettingsUi = true },
        Cmd("Settings: Show Welcome on launch (toggle)", "") { changeSettings { it.copy(showWelcome = !it.showWelcome) }; toast("Welcome on launch: " + (if (showWelcomeOn) "on" else "off")) },
        Cmd("File: Show Welcome", "") { showWelcomeTab() },
        Cmd("Preferences: Open Settings (JSON)", id = "settings.open", "Ctrl+,") { openSettings() },
        Cmd("Preferences: Open Keyboard Shortcuts (JSON)", id = "settings.keybindings", "Ctrl+K Ctrl+S") { openKeybindings() },
        Cmd("Preferences: Keyboard Shortcut Command Ids", id = "settings.defaultKeybindings", "") { showKeyList() },
        Cmd("Settings: Copy the Current Settings as Text", "") { copySettingsText() },
        Cmd("Settings: Copy the Keybindings as Text", "") { copyKeymapText() },
        Cmd("Settings: Copy the Command List as Text", "") { copyCommandList() },
        Cmd("Edit: Add Cursor Below", id = "edit.addCursorBelow", "Ctrl+Alt+Down") { (editor as? KpEditor)?.addCaretLine(true) },
        Cmd("Edit: Add Cursor Above", id = "edit.addCursorAbove", "Ctrl+Alt+Up") { (editor as? KpEditor)?.addCaretLine(false) },
        Cmd("Edit: Clear Extra Cursors", "") { (editor as? KpEditor)?.clearExtras() },
        Cmd("Edit: Add a Cursor on Each Selected Line", "") { addCaretPerLine() },
        Cmd("Go: Jump to Matching Bracket", id = "go.bracket", "Ctrl+Shift+\\") { jumpBracket() },
        Cmd("Edit: Select Enclosing Brackets (repeat to grow)", id = "go.encloseBrackets", "Ctrl+Alt+]") { selectEnclosingBrackets() },
        Cmd("Edit: Expand Selection (word, brackets, line, all)", "") { (editor as? KpEditor)?.expandSelection() },
        Cmd("Edit: Shrink Selection", "") { (editor as? KpEditor)?.shrinkSelection() },
        Cmd("Edit: Toggle Auto-Close Brackets", "") { toggleAutoBrackets() },
        Cmd("Edit: Insert Snippet...", "") { insertSnippetPalette() },
        Cmd("Edit: Next Snippet Field", "") { snippetFieldStep(false) },
        Cmd("Edit: Previous Snippet Field", "") { snippetFieldStep(true) },
        Cmd("Go: Outline (symbols)", id = "go.outline", "Alt+O") { outline() },
        Cmd("Edit: Line Endings -> LF", "") { setEol(LineEnding.LF) },
        Cmd("Edit: Line Endings -> CRLF", "") { setEol(LineEnding.CRLF) },
        Cmd("File: Reopen with Encoding UTF-8", "") { reopenAs("UTF-8") },
        Cmd("File: Reopen with Encoding UTF-16LE", "") { reopenAs("UTF-16LE") },
        Cmd("File: Reopen with Encoding UTF-16BE", "") { reopenAs("UTF-16BE") },
        Cmd("File: Reopen with Encoding UTF-32LE", "") { reopenAs("UTF-32LE") },
        Cmd("File: Reopen with Encoding UTF-32BE", "") { reopenAs("UTF-32BE") },
        Cmd("File: Reopen with Encoding Windows-1252", "") { reopenAs("windows-1252") },
        Cmd("File: Reopen with Encoding ISO-8859-1", "") { reopenAs("ISO-8859-1") },
        Cmd("View: Problems", id = "palette.problems", "Ctrl+Shift+M") { openPalette(PalMode.PROBLEMS) },
        Cmd("Problems: Copy as Text", "") { copyProblemsAsText() },
        Cmd("Go: Next Problem", id = "problems.next", "Alt+F8") { problemStep(true) },
        Cmd("Go: Previous Problem", id = "problems.prev", "Alt+Shift+F8") { problemStep(false) },
        Cmd("Go: Symbol in Project", id = "symbols.project", "Ctrl+T") { openPalette(PalMode.SYMBOLS) },
        Cmd("Git: Status / Changes", id = "git.status", "Ctrl+Shift+G") { openPalette(PalMode.GIT) },
        Cmd("Git: Commit All Tracked", "") { promptInput("Commit message") { m -> gitRun("Commit") { git.commit(remoteFs.cwd, m) } } },
        Cmd("Git: Fetch", "") { gitRun("Fetch") { git.fetch(remoteFs.cwd) } },
        Cmd("Git: Pull", "") { gitRun("Pull") { remoteFs.exec("git -C ${shq(remoteFs.cwd)} pull 2>&1") } },
        Cmd("Git: Push", "") { gitRun("Push") { remoteFs.exec("git -C ${shq(remoteFs.cwd)} push 2>&1") } },
        Cmd("Git: Log", "") { gitRun("Log") { git.log(remoteFs.cwd, 30).joinToString("\n") { "${it.hash.take(8)} ${it.date} ${it.author}: ${it.subject}" } } },
        Cmd("Git: Diff Current File", "") { docs.getOrNull(active)?.remote?.let { r -> gitRun("Diff") { git.diffFile(remoteFs.cwd, r) } } },
        Cmd("Git: Diff View (working tree vs HEAD)", id = "git.diff", "Alt+D") { openDiffView() },
        Cmd("Git: Commit Staged", "") { promptInput("Commit message (staged)") { m -> gitRun("Commit staged") { git.commitStaged(remoteFs.cwd, m) } } },
        Cmd("Git: Amend Last Commit...", "") { promptInput("Amend message") { m -> amendLast(m) } },
        Cmd("Git: Switch Branch...", "") { gitBranches() },
        Cmd("Git: New Branch...", "") { promptInput("New branch name") { n -> gitRun("New branch") { git.createBranch(remoteFs.cwd, n) } } },
        Cmd("Git: Delete Branch...", "") { gitDeleteBranch() },
        Cmd("Git: Undo Last Commit (keep changes)", "") { undoLastCommitRun() },
        Cmd("Git: Stash Changes", "") { gitRun("Stash") { git.stashPush(remoteFs.cwd) } },
        Cmd("Git: Stash Pop", "") { gitRun("Stash pop") { git.stashPop(remoteFs.cwd) } },
        Cmd("Git: Stash Apply (keep the stash)", "") { stashApplyRun() },
        Cmd("Git: Stash Drop...", "") { gitStashDrop() },
        Cmd("Go: Current Block Range", "") { val r = foldCurrent(); toast(if (r.isEmpty()) "No enclosing block" else "Block lines $r") },
        Cmd("Fold: Fold Block At Caret", "Ctrl+Shift+[") { foldHere() },
        Cmd("Fold: Unfold Block At Caret", "Ctrl+Shift+]") { unfoldHere() },
        Cmd("Fold: Fold All Blocks", "") { foldAllBlocks() },
        Cmd("Fold: Unfold All", "") { unfoldAllBlocks() },
        Cmd("Go: Select Current Block (repeat for the parent block)", id = "go.selectBlock", "") { selectBlock() },
        Cmd("Git: Stage All", "") { gitRun("Stage all") { git.stageAll(remoteFs.cwd) } },
        Cmd("Git: Unstage All", "") { gitRun("Unstage all") { git.unstageAll(remoteFs.cwd) } },
        Cmd("Git: Stage Current File", "") { gitStageCurrent(false) },
        Cmd("Git: Unstage Current File", "") { gitStageCurrent(true) },
        Cmd("Git: Discard Changes In Current File...", "") { gitDiscard() },
        Cmd("Git: Browse Log (Enter shows commit)", "") { gitLogList() },
        Cmd("Git: Stash List", "") { gitRun("Stash list") { git.stashList(remoteFs.cwd) } },
        Cmd("Git: Changed Lines In File", "") { gitHunks() },
        Cmd("Git: Blame Current Line", "") { gitBlame() },
        Cmd("Git: Toggle Gutter Marks", "") { toggleGitMarks() },
        Cmd("Search: Find", id = "find.open", "Ctrl+F") { openFind(false) },
        Cmd("Search: Replace", id = "find.replace", "Ctrl+H") { openFind(true) },
        Cmd("Search: Find from Clipboard", "") { findFromClipboard() },
        Cmd("Search: Replace with Clipboard", "") { replaceWithClipboard() },
        Cmd("Search: Replace All in Selection", "") { replaceAllInSelection() },
        Cmd("Search: Replace All in Selection (preview)", "") { replaceInSelectionPreview() },
        Cmd("Search: Find in Files from Clipboard", "") { searchInFilesFromClipboard() },
        Cmd("Search: Find in Files for the Selection", "") { searchInFilesForSelection() },
        Cmd("Search: Find in Files for the Word at the Caret", "") { searchInFilesForWord() },
        Cmd("Search: Find in Files for the Current Line", id = "search.forLine", "") { searchInFilesForLine() },
        Cmd("Search: Find References to This File", "") { searchFileReferences() },
        Cmd("Search: Copy the Last Find-in-Files Results", "") { copySearchResults() },
        Cmd("Search: Find in Files Again (last query)", "") { searchAgain() },
        Cmd("Search: Find in Selection...", "") { findInSelection() },
        Cmd("Search: Find Previous in Selection...", "") { findInSelectionPrev() },
        Cmd("Find: Toggle Case Sensitivity", "") { toggleFindCase() },
        Cmd("Find: Toggle Regex", "") { toggleFindRegex() },
        Cmd("Find: Toggle Whole Word", "") { toggleFindWholeWord() },
        Cmd("Find: Edit Replacement Text", "") { editFindReplacement() },
        Cmd("Search: Find in Files", id = "search.project", "Ctrl+Shift+F") { searchScope = null; searchNameFilter = null; openPalette(PalMode.SEARCH) },
        Cmd("Search: Find in Files in This File's Folder", "") { searchInThisFolder() },
        Cmd("Search: Find in Files Matching a Pattern...", "") { searchInFilesMatching() },
        Cmd("Search: Replace in Files in This File's Folder", "") { replaceInThisFolder() },
        Cmd("Tasks: Run Task...", id = "task.run", "") { showTasks() },
        Cmd("Run: Run Current File (server terminal)", id = "run.start", "F5") { runCurrentFile() },
        Cmd("Debug: Toggle Breakpoint", id = "debug.toggleBreakpoint", "F9") { toggleBreakpoint() },
        Cmd("Debug: Run Current File Under pdb", id = "debug.start", "Ctrl+F5") { debugCurrentFile() },
        Cmd("Debug: Next (n)", id = "debug.next", "") { pdbKey("n") },
        Cmd("Debug: Step Into (s)", id = "debug.step", "F11") { pdbKey("s") },
        Cmd("Debug: Step Out (return)", id = "debug.return", "Shift+F11") { pdbKey("r") },
        Cmd("Debug: Continue (c)", id = "debug.continue", "") { pdbKey("c") },
        Cmd("Debug: Stop (q)", id = "debug.quit", "") { pdbKey("q") },
        Cmd("Debug: Clear All Breakpoints", "") { docs.getOrNull(active)?.let { d -> d.breakpoints.clear(); saveBreakpoints(d) }; editor?.postInvalidate() },
        Cmd("Run: Rerun Last Task", id = "run.rerun", "Shift+F5") { rerunLast() },
        Cmd("Tasks: Edit tasks.json", id = "task.edit", "") { openTasksFile() },
        Cmd("Terminal: Go to Error Location in Output", id = "terminal.errors", "F8") { showTerminalErrors() },
        Cmd("Search: Replace in Files (folder)", id = "search.replaceInFiles", "Ctrl+Shift+H") { startReplace(false) },
        Cmd("Search: Replace in Files Again (last find/replace)", "") { repeatReplace() },
        // THE ROW CLEARS THE SCOPE TOO, because the command id does: a "find in this folder" scope left set would otherwise be
        // carried into a server-folder replace run from the palette, and the two routes to this command would mean different
        // things. The gate reader matches a palette row to its command by the lambda body exactly, which is how the difference
        // was found; the answer is to make the behaviour agree, not to loosen the match.
        Cmd("Remote: Replace in Files (server folder)", id = "remote.replaceInFiles", "") { searchScope = null; startReplace(true) },
        Cmd("Search: Undo Last Replace in Files", id = "search.undoReplace", "") { undoReplace() },
        Cmd("Edit: Toggle Line Comment", id = "edit.toggleComment", "Ctrl+/") { toggleCommentHere() },
        Cmd("Edit: Toggle Block Comment", id = "edit.toggleBlockComment", "Shift+Alt+A") { toggleBlockCommentHere() },
        Cmd("Edit: Duplicate Line", id = "edit.duplicateLine", "Shift+Alt+Down") { duplicateLine() },
        Cmd("Edit: Duplicate the Selected Lines", id = "edit.duplicateLines", "") { duplicateSelectedLines() },
        Cmd("Edit: Duplicate Selection", id = "edit.duplicateSelection", "Shift+Alt+D") { editOp { EditOps.duplicateSelection(it) } },
        Cmd("Edit: Duplicate the Selection N Times...", "") { duplicateSelectionNTimes() },
        Cmd("Edit: Delete Line", id = "edit.deleteLine", "Ctrl+Shift+K") { deleteLine() },
        Cmd("Edit: Move Line Up", id = "edit.moveLineUp", "Alt+Up") { moveLine(false) },
        Cmd("Edit: Move Line Down", id = "edit.moveLineDown", "Alt+Down") { moveLine(true) },
        Cmd("Edit: Delete Word Left", "") { editOp { (it as? KpEditor)?.deleteWord(true) } },
        Cmd("Edit: Delete Word Right", "") { editOp { (it as? KpEditor)?.deleteWord(false) } },
        Cmd("Edit: Delete to End of Line", "") { editOp { (it as? KpEditor)?.deleteToLineEnd() } },
        Cmd("Edit: Delete to Start of Line", "") { editOp { (it as? KpEditor)?.deleteToLineStart() } },
        Cmd("Edit: Delete to End of File", "") { editOp { (it as? KpEditor)?.deleteToFileEnd() } },
        Cmd("Edit: Delete to Start of File", "") { editOp { (it as? KpEditor)?.deleteToFileStart() } },
        Cmd("Edit: Select Next Occurrence", id = "edit.selectNext", "Ctrl+D") { (editor as? KpEditor)?.addNextOccurrence() },
        Cmd("Edit: Select All Occurrences", "") { selectAllOccurrences() },
        Cmd("Edit: Find the Next Occurrence of the Selection", "") { findNextOccurrence() },
        Cmd("Edit: Find the Previous Occurrence of the Selection", "") { findPrevOccurrence() },
        Cmd("Edit: Count the Occurrences of the Selection", "") { countOccurrences() },
        Cmd("Edit: Show the Character Codes of the Selection", "") { showCharCodes() },
        Cmd("Edit: Select Line", id = "edit.selectLine", "Ctrl+L") { editOp { EditOps.selectLine(it) } },
        Cmd("Edit: Select the Paragraph at the Caret", "") { selectParagraph() },
        Cmd("Edit: Select the Comment Block", id = "edit.selectCommentBlock", "") { selectCommentBlock() },
        Cmd("Edit: Select Whole Lines", "") { selectWholeLines() },
        Cmd("Edit: Select Whole Words", "") { selectWholeWords() },
        Cmd("Edit: Select Lines...", "") { selectLinesPrompt() },
        Cmd("Edit: Collapse the Selection to Its Start", "") { collapseSelection(true) },
        Cmd("Edit: Collapse the Selection to Its End", "") { collapseSelection(false) },
        Cmd("Edit: Insert a Rule Under This Line", "") { insertRuleUnder() },
        Cmd("Edit: Insert the File Name as a Comment", "") { insertNameComment() },
        Cmd("Edit: Extend the Selection by a Line", "") { extendSelectionLine() },
        Cmd("Edit: Shrink the Selection by a Line", "") { shrinkSelectionLine() },
        Cmd("Edit: Duplicate the Paragraph", "") { duplicateParagraph() },
        Cmd("Edit: Delete the Paragraph", "") { deleteParagraph() },
        Cmd("Edit: Move the Paragraph Up", "") { moveParagraph(true) },
        Cmd("Edit: Move the Paragraph Down", "") { moveParagraph(false) },
        Cmd("Go: Next Paragraph", "") { stepParagraph(true) },
        Cmd("Go: Previous Paragraph", "") { stepParagraph(false) },
        Cmd("Edit: Select to End of Line", "") { editOp { EditOps.selectToLineEnd(it) } },
        Cmd("Edit: Select to Start of Line", "") { editOp { EditOps.selectToLineStart(it) } },
        Cmd("Edit: Select to End of File", "") { editOp { EditOps.selectToFileEnd(it) } },
        Cmd("Edit: Select to Start of File", "") { editOp { EditOps.selectToFileStart(it) } },
        Cmd("Go: Go to Start of Line", "") { editOp { EditOps.moveToLineStart(it) } },
        Cmd("Go: Go to End of Line", "") { editOp { EditOps.moveToLineEnd(it) } },
        Cmd("Edit: Show Completions", "") { requestCompletions() },
        Cmd("View: Toggle Word Wrap", id = "view.toggleWrap", "Alt+Z") { toggleWrap() },
        Cmd("View: Toggle Line Numbers", "") { toggleLineNumbers() },
        Cmd("View: Zoom In", id = "view.zoomIn", "Ctrl+=") { zoom(2f) },
        Cmd("View: Zoom Out", id = "view.zoomOut", "Ctrl+-") { zoom(-2f) },
        Cmd("View: Reset Zoom", "") { resetZoom() },
        Cmd("View: Set the Font Size...", "") { setFontSize() },
        Cmd("Settings: Set the Line Spacing...", "") { setLineSpacing() },
        Cmd("Settings: Set the Tab Size...", "") { setTabSize() },
        Cmd("Settings: Set the Autosave Delay...", "") { setAutosaveDelay() },
        Cmd("Settings: Set the Autosave Mode...", "") { pickAutosaveMode() },
        Cmd("Settings: Toggle Insert Spaces (Tab Key)", "") { toggleInsertSpaces() },
        Cmd("Edit: Undo", id = "edit.undo", "Ctrl+Z") { editor?.undo() },
        Cmd("Edit: Redo", id = "edit.redo", "Ctrl+Shift+Z") { editor?.redo() },
        Cmd("Edit: Cut", id = "edit.cut", "Ctrl+X") { cutLineOrSelection() },
        Cmd("Edit: Copy", id = "edit.copy", "Ctrl+C") { copyLineOrSelection() },
        Cmd("Edit: Copy Line", "") { copyLineOrSelection() },
        Cmd("Edit: Copy Word at Caret", "") { copyWordAtCaret() },
        Cmd("Edit: Copy the Selection with Line Numbers", "") { copyNumberedSelection() },
        Cmd("Edit: Copy the Selection as a Code Block", "") { copySelectionAsCodeBlock() },
        Cmd("Edit: Copy the Selection as a Single Line", id = "edit.copyFlattened", "") { copySelectionFlat() },
        Cmd("Edit: Copy the TODO List", id = "edit.copyTodos", "") { copyTodoList() },
        Cmd("Go: Copy the Outline", "") { copyOutline() },
        Cmd("Go: Next Symbol", "") { stepSymbol(true) },
        Cmd("Go: Next Comment", id = "go.nextComment", "") { stepComment(true) },
        Cmd("Go: Next TODO / FIXME", id = "go.nextTodo", "") { stepTodo(true) },
        Cmd("Go: Previous TODO / FIXME", id = "go.prevTodo", "") { stepTodo(false) },
        Cmd("Go: Previous Comment", id = "go.prevComment", "") { stepComment(false) },
        Cmd("Go: Previous Symbol", "") { stepSymbol(false) },
        Cmd("Edit: Insert Current File Name", "") { insertFileInfo(false) },
        Cmd("Edit: Insert Current File Path", "") { insertFileInfo(true) },
        Cmd("Edit: Insert Date", "") { insertStamp(false) },
        Cmd("Edit: Insert Date and Time", "") { insertStamp(true) },
        Cmd("Edit: Select Word at Caret", "") { editOp { if (!EditOps.selectWordAt(it)) say("edit.selectWord", "No word at the caret") } },
        Cmd("Edit: Select to Matching Bracket", "") { editOp { if (!EditOps.selectToMatchingBracket(it)) say("edit.selectMatchingBracket", "No matching bracket at the caret") } },
        Cmd("Edit: Paste from Clipboard History", "") { pasteHistory() },
        Cmd("Find: Replace All (preview)", "") { replaceAllPreview() },
        Cmd("Edit: Cut Line", "") { cutLineOrSelection() },
        Cmd("Edit: Paste", id = "edit.paste", "Ctrl+V") { pasteIntoEditor(clipboardText()) },
        Cmd("Edit: Select All", id = "edit.selectAll", "Ctrl+A") { editor?.selectAll() },
        Cmd("Edit: Copy Line Up", id = "edit.duplicateUp", "Shift+Alt+Up") { editOp { EditOps.duplicateUp(it) } },
        Cmd("Edit: Insert Line Below", id = "edit.insertLineBelow", "Ctrl+Enter") { editOp { EditOps.insertLine(it, true) } },
        Cmd("Edit: Insert Line Above", id = "edit.insertLineAbove", "Ctrl+Shift+Enter") { editOp { EditOps.insertLine(it, false) } },
        Cmd("Edit: Join Lines", id = "edit.joinLines", "") { editOp { EditOps.joinLines(it) } },
        Cmd("Edit: Split Selection into Lines...", "") { splitSelectionIntoLines() },
        Cmd("Edit: Join Lines with a Separator...", "") { joinLinesWithSeparator() },
        Cmd("Edit: Join the Selected Lines as a Quoted List...", "") { joinLinesAsQuotedList() },
        Cmd("Edit: Flatten the Selection to One Line", "") { flattenSelection() },
        Cmd("Edit: Remove the Common Indentation", "") { removeCommonIndent() },
        Cmd("Edit: Wrap the Selection in Quotes...", "") { wrapSelectionInQuotes() },
        Cmd("Edit: Number the Selected Lines", "") { numberSelectedLines() },
        Cmd("Edit: Sort the Selected Words", "") { sortSelectedWords() },
        Cmd("Edit: Sort Lines Ascending", id = "edit.sortAsc", "") { editOp { EditOps.sortLines(it, false) } },
        Cmd("Edit: Sort Lines Descending", id = "edit.sortDesc", "") { editOp { EditOps.sortLines(it, true) } },
        Cmd("Edit: Sort Lines Numerically Ascending", "") { editOp { EditOps.sortLinesNumeric(it, false) } },
        Cmd("Edit: Sort Lines Numerically Descending", "") { editOp { EditOps.sortLinesNumeric(it, true) } },
        Cmd("Edit: Sort Lines by Length", "") { editOp { EditOps.sortLinesByLength(it) } },
        Cmd("Edit: Sort Lines by Length Descending", id = "edit.sortLengthDesc", "") { editOp { EditOps.sortLinesByLength(it, true) } },
        Cmd("Edit: Sort the Selected Lines by Their Last Word", id = "edit.sortByLastWord", "") { sortLinesByLastWord() },
        Cmd("Edit: Shuffle the Selected Lines", id = "edit.shuffleLines", "") { shuffleSelectedLines() },
        Cmd("Edit: Sort the Selected Lines by a Column...", id = "edit.sortByColumn", "") { sortLinesByColumn() },
        Cmd("Edit: Copy the Column...", id = "edit.copyColumn", "") { copyColumn() },
        Cmd("Edit: Filter the Selected Lines by a Column...", id = "edit.filterByColumn", "") { filterLinesByColumn() },
        Cmd("Edit: Remove Duplicate Rows by a Column...", id = "edit.dedupeByColumn", "") { dedupeRowsByColumn() },
        Cmd("Edit: Add a Row Number Column", id = "edit.rowNumberColumn", "") { addRowNumberColumn() },
        Cmd("Edit: Renumber the Rows...", id = "edit.renumberRows", "") { renumberRows() },
        Cmd("Edit: Sort Lines Naturally (numbers inside text)", "") { editOp { EditOps.sortLinesNatural(it) } },
        Cmd("Edit: Reverse Lines", "") { editOp { EditOps.reverseLines(it) } },
        Cmd("Edit: Remove Duplicate Lines", "") { editOp { val n = EditOps.removeDuplicateLines(it); toast(if (n == 0) "No duplicate lines" else "Removed $n duplicate line(s)") } },
        Cmd("Edit: Remove Blank Lines", "") { editOp { val n = EditOps.removeBlankLines(it); toast(if (n == 0) "No blank lines" else "Removed $n blank line(s)") } },
        Cmd("Edit: Collapse Blank Lines", "") { collapseBlankLines() },
        Cmd("Edit: Collapse Runs of Spaces", "") { collapseSpaces() },
        Cmd("Edit: Trim Blank Lines at the Edges", "") { trimEdgeBlankLines() },
        Cmd("Edit: Keep Only Lines Containing the Selection", "") { keepLinesContainingSelection() },
        Cmd("Edit: Remove Lines Containing the Selection", "") { dropLinesContainingSelection() },
        Cmd("Edit: Count Words and Characters", "") { countTextStats() },
        Cmd("Edit: Transform to Uppercase", id = "edit.upper", "") { editOp { EditOps.changeCase(it, true) } },
        Cmd("Edit: Transform to Lowercase", id = "edit.lower", "") { editOp { EditOps.changeCase(it, false) } },
        Cmd("Edit: Toggle Case", "") { editOp { EditOps.toggleCase(it) } },
        Cmd("Edit: Base64 Encode", "") { editOp { if (!EditOps.base64Encode(it)) say("edit.base64Encode", "No selection or word to encode") } },
        Cmd("Edit: Base64 Decode", "") { editOp { if (!EditOps.base64Decode(it)) say("edit.base64Decode", "Not valid Base64 text (UTF-8)") } },
        Cmd("Edit: URL Encode", "") { editOp { if (!EditOps.urlEncode(it)) say("edit.urlEncode", "No selection or word to encode") } },
        Cmd("Edit: URL Decode", "") { editOp { if (!EditOps.urlDecode(it)) say("edit.urlDecode", "Not valid URL percent-encoding (UTF-8)") } },
        Cmd("Edit: JSON Escape String", "") { editOp { if (!EditOps.jsonEscape(it)) say("edit.jsonEscape", "No selection or word to escape") } },
        Cmd("Edit: JSON Unescape String", "") { editOp { if (!EditOps.jsonUnescape(it)) say("edit.jsonUnescape", "Not valid JSON string escapes") } },
        Cmd("Edit: Capitalize Each Word", "") { editOp { EditOps.capitalizeWords(it) } },
        Cmd("Edit: Transform to camelCase", "") { transformCase("edit.toCamel", CaseConvert.Style.CAMEL) },
        Cmd("Edit: Transform to PascalCase", "") { transformCase("edit.toPascal", CaseConvert.Style.PASCAL) },
        Cmd("Edit: Transform to snake_case", "") { transformCase("edit.toSnake", CaseConvert.Style.SNAKE) },
        Cmd("Edit: Transform to kebab-case", "") { transformCase("edit.toKebab", CaseConvert.Style.KEBAB) },
        Cmd("Edit: Transform to CONSTANT_CASE", "") { transformCase("edit.toConstant", CaseConvert.Style.CONSTANT) },
        Cmd("Edit: Strip HTML Tags from the Selection", "") { stripHtmlFromSelection() },
        Cmd("Edit: Toggle Trailing Commas on the Selected Lines", "") { toggleTrailingCommas() },
        Cmd("Edit: Wrap the Selection in Brackets...", "") { wrapSelectionInBrackets() },
        Cmd("Edit: Insert a Table Row Below", "") { insertTableRowBelow() },
        Cmd("Edit: Insert a Table Row Above", id = "edit.tableRowAbove", "") { insertTableRowAbove() },
        Cmd("Edit: Insert a Table Column to the Right", "") { insertTableColumnRight() },
        Cmd("Edit: Insert a Table Column to the Left", id = "edit.tableColumnLeft", "") { insertTableColumnLeft() },
        Cmd("Edit: Transform to Sentence Case", "") { transformSentenceCase() },
        Cmd("Edit: Remove the Duplicate Words", "") { removeDuplicateWords() },
        Cmd("Edit: Delete the Table Row at the Caret", "") { deleteTableRowAtCaret() },
        Cmd("Edit: Delete the Table Column at the Caret", "") { deleteTableColumnAtCaret() },
        Cmd("Edit: Align the Table's Columns", id = "edit.alignTable", "") { alignTable() },
        Cmd("Edit: Straighten the Selection's Quotes", "") { straightenQuotes() },
        Cmd("Edit: Remove Invisible Characters", "") { stripInvisibleChars() },
        Cmd("Edit: Straighten the Selection's Dashes", "") { straightenDashes() },
        Cmd("Edit: Fold Fullwidth Characters", id = "edit.foldFullwidth", "") { foldFullwidth() },
        Cmd("Edit: Remove the List Markers", id = "edit.stripListMarkers", "") { stripListMarkers() },
        Cmd("Edit: Strip the Selection's Emphasis", id = "edit.stripEmphasis", "") { stripEmphasis() },
        Cmd("Edit: Reverse the Order of the Selected Words", "") { reverseSelectedWords() },
        Cmd("Edit: Trim the Selection's Edges", "") { trimSelectionEdges() },
        Cmd("Edit: Number the Selected Lines From...", "") { numberSelectedLinesFrom() },
        Cmd("Markdown: Convert Selection to a List", "") { markdownListFromSelection() },
        Cmd("Markdown: Convert Selection to a Table Row", id = "edit.tableRowFromSelection", "") { markdownTableRowFromSelection() },
        Cmd("Edit: Curly the Selection's Quotes", "") { curlyQuotes() },
        Cmd("Edit: Trim the Trailing Punctuation", "") { trimTrailingPunctuation() },
        Cmd("Edit: Strip ANSI Escape Codes", "") { editOp { val n = EditOps.stripAnsi(it); toast(if (n == 0) "No ANSI escape codes" else "Removed $n ANSI escape code(s)") } },
        Cmd("Edit: Format JSON", "") { editOp { if (EditOps.formatJson(it)) toast("Formatted JSON") else say("edit.formatJson", "Invalid JSON") } },
        Cmd("Edit: Wrap the Selected Lines as a JSON Array", "") { linesAsJsonArray() },
        Cmd("Edit: Unwrap a JSON Array into Lines", "") { jsonArrayToLines() },
        Cmd("Edit: Minify JSON", "") { editOp { if (EditOps.minifyJson(it)) toast("Minified JSON") else say("edit.minifyJson", "Invalid JSON") } },
        Cmd("Edit: Detect Indentation From This File", "") { detectIndentation() },
        Cmd("Edit: Convert Indentation to Spaces", "") { editOp { convertIndent(it, true) } },
        Cmd("Edit: Convert Indentation to Tabs", "") { editOp { convertIndent(it, false) } },
        Cmd("Edit: Convert Selection Indentation to Spaces", "") { editOp { convertIndent(it, true, true) } },
        Cmd("Edit: Convert Selection Indentation to Tabs", "") { editOp { convertIndent(it, false, true) } },
        Cmd("Edit: Trim Trailing Whitespace", id = "edit.trimTrailing", "") { editOp { val n = EditOps.trimTrailing(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") } },
        Cmd("Edit: Trim Trailing Whitespace in Selection", "") { editOp { val n = EditOps.trimTrailingSelection(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") } },
        Cmd("Edit: Toggle Final Newline", "") { editOp { toast(if (EditOps.toggleFinalNewline(it)) "Final newline removed" else "Final newline added") } },
        Cmd("Edit: Unwrap Surrounding Brackets or Quotes", "") { editOp { toast(if (EditOps.unwrapSurrounding(it)) "Removed the surrounding pair" else "No brackets or quotes around the selection") } },
        Cmd("Edit: Indent", id = "edit.indent", "Ctrl+]") { editOp { EditOps.indent(it, false) } },
        Cmd("Edit: Outdent", id = "edit.outdent", "Ctrl+[") { editOp { EditOps.indent(it, true) } },
    ) }

    // ---- Keymap (R08): user keybindings.json layered over the built-in shortcuts ----
    private val keysFile by lazy { java.io.File(filesDir, "keybindings.json") }
    private var keymap: Keymap = Keymap(Keymap.DEFAULTS)
    private var keyUser: KeymapDispatcher? = null
    private var keyRemoved: Set<KeyChord> = emptySet()
    private var keyPendingToast = 0L

    private val cmdIds: Map<String, () -> Unit> by lazy { mapOf(
        "file.save" to { save(false) }, "file.saveAs" to { save(true) }, "file.new" to { newDoc() }, "file.reopenClosed" to { reopenClosed() }, "file.closeOthers" to { closeTabs(true) }, "file.closeAll" to { closeTabs(false) }, "file.closeSaved" to { closeSavedTabs() }, "file.closeRight" to { closeTabsSide(true) }, "file.closeLeft" to { closeTabsSide(false) }, "file.explorerNewFile" to { explorerCommand("file.explorerNewFile") }, "file.explorerNewFolder" to { explorerCommand("file.explorerNewFolder") }, "file.explorerRename" to { explorerCommand("file.explorerRename") }, "file.explorerDelete" to { explorerCommand("file.explorerDelete") }, "file.explorerCopyPath" to { explorerCopySelectedPath() }, "file.explorerRefresh" to { refreshExplorer() }, "file.explorerCollapseAll" to { collapseExplorerAll() }, "file.revert" to { revertActive() }, "file.saveAll" to { saveAll() },
        "file.open" to { launchFilePicker() }, "file.openFolder" to { launchFolderPicker(null) },
        "tab.close" to { closeActive() }, "tab.next" to { switchBy(1) }, "tab.prev" to { switchBy(-1) },
        "palette.files" to { openPalette(PalMode.FILES) }, "palette.commands" to { openPalette(PalMode.COMMANDS) },
        "palette.recent" to { showRecentFiles() }, "palette.problems" to { openPalette(PalMode.PROBLEMS) },
        "find.open" to { openFind(false) }, "find.replace" to { openFind(true) }, "find.fromClipboard" to { findFromClipboard() }, "find.replaceFromClipboard" to { replaceWithClipboard() }, "find.replaceInSelection" to { replaceAllInSelection() }, "find.replaceInSelectionPreview" to { replaceInSelectionPreview() }, "search.fromClipboard" to { searchInFilesFromClipboard() }, "search.forSelection" to { searchInFilesForSelection() }, "search.forWord" to { searchInFilesForWord() }, "search.forLine" to { searchInFilesForLine() }, "search.fileRefs" to { searchFileReferences() }, "search.copyResults" to { copySearchResults() }, "search.again" to { searchAgain() }, "find.inSelection" to { findInSelection() }, "find.inSelectionPrev" to { findInSelectionPrev() }, "find.caseSensitive" to { toggleFindCase() }, "find.regex" to { toggleFindRegex() }, "find.wholeWord" to { toggleFindWholeWord() }, "find.editReplacement" to { editFindReplacement() },
        "search.project" to { searchScope = null; searchNameFilter = null; openPalette(PalMode.SEARCH) }, "search.inFolder" to { searchInThisFolder() }, "search.inPattern" to { searchInFilesMatching() }, "search.replaceInFolder" to { replaceInThisFolder() }, "run.start" to { runCurrentFile() }, "python.runTestsInFile" to { runTestsInFile() }, "python.runTestClass" to { runTestClassAtCaret() }, "python.insertMainGuard" to { insertMainGuard() }, "python.insertShebang" to { insertShebang() }, "debug.toggleBreakpoint" to { toggleBreakpoint() }, "debug.start" to { debugCurrentFile() }, "debug.next" to { pdbKey("n") }, "debug.step" to { pdbKey("s") }, "debug.return" to { pdbKey("r") }, "debug.continue" to { pdbKey("c") }, "debug.quit" to { pdbKey("q") }, "run.rerun" to { rerunLast() }, "task.run" to { showTasks() }, "task.edit" to { openTasksFile() }, "terminal.errors" to { showTerminalErrors() }, "problems.next" to { problemStep(true) }, "problems.copy" to { copyProblemsAsText() }, "problems.prev" to { problemStep(false) }, "symbols.project" to { openPalette(PalMode.SYMBOLS) }, "search.replaceInFiles" to { searchScope = null; startReplace(false) }, "search.undoReplace" to { undoReplace() }, "remote.replaceInFiles" to { searchScope = null; startReplace(true) }, "goto.line" to { gotoText = ""; focus = Focus.GOTO }, "goto.lineFromClipboard" to { gotoLineFromClipboard() }, "goto.lineFromSelection" to { gotoLineFromSelection() }, "goto.fileStart" to { editOp { (it as? KpEditor)?.gotoFileStart() } }, "goto.fileEnd" to { editOp { (it as? KpEditor)?.gotoFileEnd() } }, "go.nextBlankLine" to { gotoBlankLine(true) }, "go.prevBlankLine" to { gotoBlankLine(false) },
        "file.reopenUtf8" to { reopenAs("UTF-8") }, "file.reopenUtf16le" to { reopenAs("UTF-16LE") }, "file.reopenUtf16be" to { reopenAs("UTF-16BE") }, "file.reopenUtf32le" to { reopenAs("UTF-32LE") }, "file.reopenUtf32be" to { reopenAs("UTF-32BE") }, "file.reopenWin1252" to { reopenAs("windows-1252") }, "file.reopenLatin1" to { reopenAs("ISO-8859-1") },
        "file.copyPath" to { copyDocPath(false) }, "file.copyShellPath" to { copyShellPath() }, "file.copyMarkdownLink" to { copyMarkdownLink() }, "file.copyFileFolder" to { copyThisFileFolder() }, "file.copyStats" to { copyFileStatistics() }, "file.copyFileUri" to { copyThisFileUri() }, "file.copyTabs" to { copyOpenTabs() }, "file.copyFileStem" to { copyThisFileStem() }, "file.copyRangeRef" to { copySelectionRangeRef() }, "file.copyRelativePath" to { copyDocPath(true) },
        "file.copyFileName" to { copyFileName() },
        "file.copyLineRef" to { copyLineRef() },
        "file.copyFolderPath" to { copyFolderPath() },
        "file.copyFolderName" to { copyFolderName() },
        "edit.undo" to { editor?.undo() }, "edit.redo" to { editor?.redo() },
        "edit.cut" to { cutLineOrSelection() }, "edit.copy" to { copyLineOrSelection() },
        "edit.copyLine" to { copyLineOrSelection() }, "edit.copyWord" to { copyWordAtCaret() }, "edit.copyNumbered" to { copyNumberedSelection() }, "edit.copyFlattened" to { copySelectionFlat() }, "edit.copyTodos" to { copyTodoList() }, "edit.copyFence" to { copySelectionAsCodeBlock() }, "go.copyOutline" to { copyOutline() }, "go.nextSymbol" to { stepSymbol(true) }, "go.nextComment" to { stepComment(true) }, "go.nextTodo" to { stepTodo(true) }, "go.prevTodo" to { stepTodo(false) }, "go.prevComment" to { stepComment(false) }, "go.prevSymbol" to { stepSymbol(false) }, "edit.selectWord" to { editOp { if (!EditOps.selectWordAt(it)) say("edit.selectWord", "No word at the caret") } }, "edit.selectMatchingBracket" to { editOp { if (!EditOps.selectToMatchingBracket(it)) say("edit.selectMatchingBracket", "No matching bracket at the caret") } }, "edit.cutLine" to { cutLineOrSelection() },
        "edit.pasteHistory" to { pasteHistory() },
        "find.replacePreview" to { replaceAllPreview() }, "edit.paste" to { pasteIntoEditor(clipboardText()) },
        "edit.selectAll" to { editor?.selectAll() }, "edit.insertFileName" to { insertFileInfo(false) }, "edit.insertFilePath" to { insertFileInfo(true) }, "edit.insertDate" to { insertStamp(false) }, "edit.insertDateTime" to { insertStamp(true) },
        "edit.selectNext" to { (editor as? KpEditor)?.addNextOccurrence() },
        "edit.selectAllOccurrences" to { selectAllOccurrences() }, "edit.findNextSelection" to { findNextOccurrence() }, "edit.findPrevSelection" to { findPrevOccurrence() }, "edit.countOccurrences" to { countOccurrences() }, "edit.charCodes" to { showCharCodes() },
        "edit.expandSelection" to { (editor as? KpEditor)?.expandSelection() },
        "edit.shrinkSelection" to { (editor as? KpEditor)?.shrinkSelection() },
        "edit.addNextOccurrence" to { (editor as? KpEditor)?.addNextOccurrence() },
        "edit.addCursorBelow" to { (editor as? KpEditor)?.addCaretLine(true) },
        "edit.addCursorAbove" to { (editor as? KpEditor)?.addCaretLine(false) },
        "edit.clearCursors" to { (editor as? KpEditor)?.clearExtras() }, "edit.caretPerLine" to { addCaretPerLine() },
        "edit.selectLine" to { editOp { EditOps.selectLine(it) } }, "edit.selectCommentBlock" to { selectCommentBlock() }, "edit.selectParagraph" to { selectParagraph() }, "edit.selectWholeLines" to { selectWholeLines() }, "edit.selectWords" to { selectWholeWords() }, "edit.selectLines" to { selectLinesPrompt() }, "edit.collapseToStart" to { collapseSelection(true) }, "edit.collapseToEnd" to { collapseSelection(false) }, "edit.ruleUnder" to { insertRuleUnder() }, "edit.insertNameComment" to { insertNameComment() }, "edit.extendLine" to { extendSelectionLine() }, "edit.shrinkLine" to { shrinkSelectionLine() }, "edit.duplicateParagraph" to { duplicateParagraph() }, "edit.deleteParagraph" to { deleteParagraph() }, "edit.moveParagraphUp" to { moveParagraph(true) }, "edit.moveParagraphDown" to { moveParagraph(false) }, "go.nextParagraph" to { stepParagraph(true) }, "go.prevParagraph" to { stepParagraph(false) }, "edit.selectToLineEnd" to { editOp { EditOps.selectToLineEnd(it) } }, "edit.selectToLineStart" to { editOp { EditOps.selectToLineStart(it) } }, "edit.selectToFileEnd" to { editOp { EditOps.selectToFileEnd(it) } }, "edit.selectToFileStart" to { editOp { EditOps.selectToFileStart(it) } }, "go.lineStart" to { editOp { EditOps.moveToLineStart(it) } }, "go.lineEnd" to { editOp { EditOps.moveToLineEnd(it) } }, "edit.complete" to { requestCompletions() },
        "edit.toggleComment" to { toggleCommentHere() },
        "edit.insertSnippet" to { insertSnippetPalette() }, "edit.nextSnippetField" to { snippetFieldStep(false) }, "edit.prevSnippetField" to { snippetFieldStep(true) },
        "edit.toggleBlockComment" to { toggleBlockCommentHere() },
        "edit.deleteLine" to { deleteLine() },
        "edit.duplicateLines" to { duplicateSelectedLines() }, "edit.duplicateLine" to { duplicateLine() },
        "edit.duplicateSelection" to { editOp { EditOps.duplicateSelection(it) } }, "edit.duplicateNTimes" to { duplicateSelectionNTimes() },
        "edit.moveLineUp" to { moveLine(false) },
        "edit.moveLineDown" to { moveLine(true) },
        "edit.deleteWordLeft" to { editOp { (it as? KpEditor)?.deleteWord(true) } },
        "edit.deleteWordRight" to { editOp { (it as? KpEditor)?.deleteWord(false) } },
        "edit.deleteToLineEnd" to { editOp { (it as? KpEditor)?.deleteToLineEnd() } },
        "edit.deleteToLineStart" to { editOp { (it as? KpEditor)?.deleteToLineStart() } },
        "edit.deleteToFileEnd" to { editOp { (it as? KpEditor)?.deleteToFileEnd() } },
        "edit.deleteToFileStart" to { editOp { (it as? KpEditor)?.deleteToFileStart() } },
        "edit.duplicateUp" to { editOp { EditOps.duplicateUp(it) } },
        "edit.duplicateSelection" to { editOp { EditOps.duplicateSelection(it) } },
        "edit.insertLineBelow" to { editOp { EditOps.insertLine(it, true) } }, "edit.insertLineAbove" to { editOp { EditOps.insertLine(it, false) } },
        "edit.joinLines" to { editOp { EditOps.joinLines(it) } }, "edit.splitLines" to { splitSelectionIntoLines() }, "edit.joinWith" to { joinLinesWithSeparator() }, "edit.joinQuoted" to { joinLinesAsQuotedList() }, "edit.flatten" to { flattenSelection() }, "edit.dedentCommon" to { removeCommonIndent() }, "edit.wrapQuotes" to { wrapSelectionInQuotes() }, "edit.numberLines" to { numberSelectedLines() },
        "edit.sortWords" to { sortSelectedWords() }, "edit.sortAsc" to { editOp { EditOps.sortLines(it, false) } }, "edit.sortDesc" to { editOp { EditOps.sortLines(it, true) } }, "edit.sortNumAsc" to { editOp { EditOps.sortLinesNumeric(it, false) } }, "edit.sortNumDesc" to { editOp { EditOps.sortLinesNumeric(it, true) } }, "edit.sortLength" to { editOp { EditOps.sortLinesByLength(it) } }, "edit.sortLengthDesc" to { editOp { EditOps.sortLinesByLength(it, true) } }, "edit.sortByLastWord" to { sortLinesByLastWord() }, "edit.shuffleLines" to { shuffleSelectedLines() }, "edit.sortByColumn" to { sortLinesByColumn() }, "edit.copyColumn" to { copyColumn() }, "edit.filterByColumn" to { filterLinesByColumn() }, "edit.dedupeByColumn" to { dedupeRowsByColumn() }, "edit.rowNumberColumn" to { addRowNumberColumn() }, "edit.renumberRows" to { renumberRows() }, "edit.sortNatural" to { editOp { EditOps.sortLinesNatural(it) } }, "edit.reverseLines" to { editOp { EditOps.reverseLines(it) } }, "edit.removeDuplicateLines" to { editOp { val n = EditOps.removeDuplicateLines(it); toast(if (n == 0) "No duplicate lines" else "Removed $n duplicate line(s)") } }, "edit.removeBlankLines" to { editOp { val n = EditOps.removeBlankLines(it); toast(if (n == 0) "No blank lines" else "Removed $n blank line(s)") } }, "edit.collapseBlankLines" to { collapseBlankLines() }, "edit.collapseSpaces" to { collapseSpaces() }, "edit.trimEdges" to { trimEdgeBlankLines() }, "edit.filterLines" to { keepLinesContainingSelection() }, "edit.dropLines" to { dropLinesContainingSelection() }, "edit.countStats" to { countTextStats() },
        "edit.upper" to { editOp { EditOps.changeCase(it, true) } }, "edit.lower" to { editOp { EditOps.changeCase(it, false) } }, "edit.toggleCase" to { editOp { EditOps.toggleCase(it) } }, "edit.capitalizeWords" to { editOp { EditOps.capitalizeWords(it) } },
        "edit.toCamel" to { transformCase("edit.toCamel", CaseConvert.Style.CAMEL) }, "edit.toPascal" to { transformCase("edit.toPascal", CaseConvert.Style.PASCAL) }, "edit.toSnake" to { transformCase("edit.toSnake", CaseConvert.Style.SNAKE) }, "edit.toKebab" to { transformCase("edit.toKebab", CaseConvert.Style.KEBAB) }, "edit.toConstant" to { transformCase("edit.toConstant", CaseConvert.Style.CONSTANT) }, "edit.toSentence" to { transformSentenceCase() }, "edit.dedupeWords" to { removeDuplicateWords() }, "edit.tableRowDelete" to { deleteTableRowAtCaret() }, "edit.tableColumnDelete" to { deleteTableColumnAtCaret() }, "edit.alignTable" to { alignTable() }, "edit.straightQuotes" to { straightenQuotes() }, "edit.stripInvisible" to { stripInvisibleChars() }, "edit.straightDashes" to { straightenDashes() }, "edit.foldFullwidth" to { foldFullwidth() }, "edit.stripListMarkers" to { stripListMarkers() }, "edit.stripEmphasis" to { stripEmphasis() }, "edit.reverseWords" to { reverseSelectedWords() }, "edit.trimSelectionEdges" to { trimSelectionEdges() }, "edit.numberLinesFrom" to { numberSelectedLinesFrom() }, "markdown.listFromSelection" to { markdownListFromSelection() }, "edit.tableRowFromSelection" to { markdownTableRowFromSelection() }, "edit.curlyQuotes" to { curlyQuotes() }, "edit.trimTrailingPunct" to { trimTrailingPunctuation() }, "edit.base64Encode" to { editOp { if (!EditOps.base64Encode(it)) say("edit.base64Encode", "No selection or word to encode") } }, "edit.base64Decode" to { editOp { if (!EditOps.base64Decode(it)) say("edit.base64Decode", "Not valid Base64 text (UTF-8)") } }, "edit.urlEncode" to { editOp { if (!EditOps.urlEncode(it)) say("edit.urlEncode", "No selection or word to encode") } }, "edit.urlDecode" to { editOp { if (!EditOps.urlDecode(it)) say("edit.urlDecode", "Not valid URL percent-encoding (UTF-8)") } }, "edit.jsonEscape" to { editOp { if (!EditOps.jsonEscape(it)) say("edit.jsonEscape", "No selection or word to escape") } }, "edit.jsonUnescape" to { editOp { if (!EditOps.jsonUnescape(it)) say("edit.jsonUnescape", "Not valid JSON string escapes") } }, "edit.stripHtml" to { stripHtmlFromSelection() }, "edit.toggleTrailingComma" to { toggleTrailingCommas() }, "edit.wrapBrackets" to { wrapSelectionInBrackets() }, "edit.tableRowBelow" to { insertTableRowBelow() }, "edit.tableRowAbove" to { insertTableRowAbove() }, "edit.tableColumnRight" to { insertTableColumnRight() }, "edit.tableColumnLeft" to { insertTableColumnLeft() }, "edit.stripAnsi" to { editOp { val n = EditOps.stripAnsi(it); toast(if (n == 0) "No ANSI escape codes" else "Removed $n ANSI escape code(s)") } }, "edit.formatJson" to { editOp { if (EditOps.formatJson(it)) toast("Formatted JSON") else say("edit.formatJson", "Invalid JSON") } }, "edit.linesToJsonArray" to { linesAsJsonArray() }, "edit.jsonArrayToLines" to { jsonArrayToLines() }, "edit.minifyJson" to { editOp { if (EditOps.minifyJson(it)) toast("Minified JSON") else say("edit.minifyJson", "Invalid JSON") } },
        "edit.detectIndent" to { detectIndentation() },
        "edit.indentToSpaces" to { editOp { convertIndent(it, true) } },
        "edit.indentToTabs" to { editOp { convertIndent(it, false) } },
        "edit.indentSelectionToSpaces" to { editOp { convertIndent(it, true, true) } },
        "edit.indentSelectionToTabs" to { editOp { convertIndent(it, false, true) } },
        "edit.trimTrailing" to { editOp { val n = EditOps.trimTrailing(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") } }, "edit.trimTrailingSelection" to { editOp { val n = EditOps.trimTrailingSelection(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") } }, "edit.toggleFinalNewline" to { editOp { toast(if (EditOps.toggleFinalNewline(it)) "Final newline removed" else "Final newline added") } }, "edit.unwrap" to { editOp { toast(if (EditOps.unwrapSurrounding(it)) "Removed the surrounding pair" else "No brackets or quotes around the selection") } },
        "edit.indent" to { editOp { EditOps.indent(it, false) } }, "edit.outdent" to { editOp { EditOps.indent(it, true) } },
        "view.toggleSidebar" to { toggleSidebar() }, "view.toggleTerminal" to { toggleTerminal() },
        "view.explorerPanel" to { showSidePanel(SidePanel.EXPLORER) }, "view.searchPanel" to { showSidePanel(SidePanel.SEARCH) },
        "view.gitPanel" to { showSidePanel(SidePanel.GIT) }, "view.runPanel" to { showSidePanel(SidePanel.RUN) },
        "view.devicesPanel" to { showSidePanel(SidePanel.DEVICES) },
        "view.togglePanel" to { togglePanel() }, "view.toggleWrap" to { toggleWrap() }, "view.lineNumbers" to { toggleLineNumbers() },
        "view.zoomIn" to { zoom(2f) }, "view.zoomOut" to { zoom(-2f) }, "view.zoomReset" to { resetZoom() }, "view.fontSize" to { setFontSize() }, "settings.lineSpacing" to { setLineSpacing() }, "settings.tabSize" to { setTabSize() }, "settings.autosaveDelay" to { setAutosaveDelay() }, "settings.autosaveMode" to { pickAutosaveMode() }, "settings.toggleInsertSpaces" to { toggleInsertSpaces() }, "view.cycleTheme" to { cycleTheme() }, "view.theme" to { pickTheme() },
        "view.split" to { toggleSplit() }, "view.focusLeft" to { focusPane(false) }, "view.focusRight" to { focusPane(true) },
        "view.menuBar" to { openMenuBar() }, "view.nextPart" to { focusNextPart(1) }, "view.prevPart" to { focusNextPart(-1) },
        "view.explorerTree" to { focusTree() },
        "settings.open" to { openSettings() }, "settings.ui" to { showSettingsUi = true }, "settings.keybindings" to { openKeybindings() }, "settings.copyText" to { copySettingsText() }, "settings.copyKeys" to { copyKeymapText() }, "settings.copyCommands" to { copyCommandList() },
        "settings.defaultKeybindings" to { showKeyList() },
        "lsp.gotoDefinition" to { lspDefinition() }, "lsp.typeDefinition" to { lspTypeDefinition() }, "lsp.references" to { lspReferences() }, "lsp.rename" to { lspRename() }, "lsp.quickfix" to { lspQuickFix() },
        "lsp.format" to { lspFormat() }, "lsp.hover" to { hoverAtCursor() },
        "git.status" to { openPalette(PalMode.GIT) }, "git.diff" to { openDiffView() }, "git.stageCurrent" to { gitStageCurrent(false) }, "git.unstageCurrent" to { gitStageCurrent(true) }, "go.outline" to { outline() }, "go.selectBlock" to { selectBlock() }, "go.bracket" to { jumpBracket() }, "go.encloseBrackets" to { selectEnclosingBrackets() },
        "remote.tree" to { toggleRemoteTree() }, "remote.browse" to { openPalette(PalMode.REMOTE) }, "remote.treeNewFile" to { remoteExplorerCommand("remote.treeNewFile") }, "remote.treeNewFolder" to { remoteExplorerCommand("remote.treeNewFolder") }, "remote.treeRename" to { remoteExplorerCommand("remote.treeRename") }, "remote.treeDelete" to { remoteExplorerCommand("remote.treeDelete") }, "remote.treeCopyPath" to { remoteCopySelectedPath() }, "remote.treeRefresh" to { refreshServerTree() }, "remote.treeCollapseAll" to { collapseServerTreeAll() },
        "terminal.new" to { newTerminal() }, "terminal.close" to { closeTerminal() },
        "terminal.copyOutput" to { copyTerminalOutput() },
        "terminal.paste" to { pasteIntoTerminal() },
        "terminal.find" to { findInTerminal() }, "terminal.findPrev" to { findInTerminalPrev() },
        "terminal.interrupt" to { if (term?.interrupt() != true) say("terminal.interrupt", "No terminal to interrupt") }, "terminal.eof" to { if (term?.sendEof() != true) say("terminal.eof", "No terminal to send EOF to") }, "terminal.tab" to { if (term?.sendTab() != true) say("terminal.tab", "No terminal to send Tab to") }, "terminal.esc" to { if (term?.sendEsc() != true) say("terminal.esc", "No terminal to send Escape to") }, "terminal.up" to { terminalCursor('U') }, "terminal.down" to { terminalCursor('D') }, "terminal.left" to { terminalCursor('L') }, "terminal.right" to { terminalCursor('R') }, "terminal.home" to { terminalEdge(false) }, "terminal.end" to { terminalEdge(true) }, "terminal.clear" to { if (term?.sendClear() != true) say("terminal.clear", "No terminal to clear") }, "terminal.killWord" to { if (term?.sendKillWord() != true) say("terminal.killWord", "No terminal to delete a word in") }, "terminal.killLine" to { if (term?.sendKillLine() != true) say("terminal.killLine", "No terminal to clear the input line in") }, "terminal.killToEnd" to { if (term?.sendKillToEnd() != true) say("terminal.killToEnd", "No terminal to delete to the end of the line in") }, "terminal.yank" to { if (term?.sendYank() != true) say("terminal.yank", "No terminal to yank into") }, "terminal.suspend" to { if (term?.sendSuspend() != true) say("terminal.suspend", "No terminal to suspend a job in") }, "terminal.lineStart" to { if (term?.sendLineStart() != true) say("terminal.lineStart", "No terminal to move in") }, "terminal.lineEnd" to { if (term?.sendLineEnd() != true) say("terminal.lineEnd", "No terminal to move in") }, "terminal.runSelection" to { runSelectionInTerminal() }, "terminal.scrollTop" to { if (term?.scrollToTop() != true) say("terminal.scrollTop", "No terminal to scroll") }, "terminal.scrollBottom" to { if (term?.scrollToBottom() != true) say("terminal.scrollBottom", "No terminal to scroll") }, "terminal.historySearch" to { if (term?.sendHistorySearch() != true) say("terminal.historySearch", "No terminal to search history in") },
        "markdown.preview" to { showPreview() }, "markdown.copyPlain" to { copyMarkdownPlain() }, "markdown.copyLinks" to { copyMarkdownLinkTargets() }, "markdown.copyHeadings" to { copyMarkdownHeadings() }, "markdown.copyQuote" to { copyMarkdownQuote() }, "markdown.toggleTask" to { toggleTaskAtCaret() }, "markdown.toggleTasks" to { toggleTasksInSelection() }, "markdown.insertTasks" to { insertMarkdownTasks() }, "markdown.rule" to { insertMarkdownRule() }, "markdown.bold" to { toggleMarkdownEmphasis("**", "markdown.bold", "bold") }, "markdown.italic" to { toggleMarkdownEmphasis("_", "markdown.italic", "italic") }, "markdown.inlineCode" to { toggleMarkdownEmphasis("`", "markdown.inlineCode", "inline code") }, "markdown.strikethrough" to { toggleMarkdownEmphasis("~~", "markdown.strikethrough", "strikethrough") }, "markdown.heading" to { toggleMarkdownHeading() }, "markdown.list" to { toggleMarkdownList() }, "markdown.quote" to { toggleMarkdownQuote() }, "markdown.insertLink" to { insertMarkdownLink() }, "markdown.linkFromClipboard" to { linkSelectionToClipboard() }, "markdown.insertImage" to { insertMarkdownImage() }, "markdown.footnote" to { insertMarkdownFootnote() }, "markdown.nextHeading" to { stepMarkdownHeading(true) }, "markdown.prevHeading" to { stepMarkdownHeading(false) }, "markdown.selectSection" to { selectMarkdownSection() }, "markdown.nextTask" to { continueTaskList() }, "markdown.makeTask" to { makeMarkdownTask() }, "markdown.codeBlock" to { wrapMarkdownCodeBlock() }, "markdown.codeBlockLang" to { wrapMarkdownCodeBlockWithLanguage() }, "markdown.insertTable" to { insertMarkdownTable() }, "markdown.tableFromSelection" to { markdownTableFromSelection() }, "markdown.tableToCsv" to { copyMarkdownTableAsCsv() }, "markdown.tableToTsv" to { copyMarkdownTableAsTsv() },
    ) }

    private fun reloadKeymap() {
        val json = if (keysFile.exists()) keysFile.readText() else null
        val km = Keymap.load(json)
        keymap = km
        val dispatchable = km.bindings.filter { (it.user || it.seq.chords.size > 1) && !it.command.startsWith("-") && it.command in cmdIds }
            .map { if (!it.user && it.whenCtx == null) it.copy(whenCtx = "notTerminal") else it }
        keyUser = KeymapDispatcher(Keymap(dispatchable)) {
            buildSet {
                when (focus) { Focus.EDITOR -> add("editorFocus"); Focus.TERMINAL -> add("terminalFocus"); Focus.TREE -> add("treeFocus"); Focus.PALETTE -> add("paletteOpen"); else -> {} }
                if (focus != Focus.TERMINAL) add("notTerminal")
                if (splitActive()) add("splitActive")
            }
        }
        keyRemoved = Keymap.DEFAULTS.filter { d -> km.bindings.none { it.seq == d.seq } && d.seq.chords.size == 1 }.map { it.seq.chords[0] }.toSet()
        // HOW MANY BINDINGS THIS BUILD CARRIES, so a device row can check the table it was handed against the app that is
        // running. tools/qa/keymap_defaults.txt states the single-chord count it was generated with; a build whose own
        // count differs is a build whose table describes something else, and the row should refuse rather than press
        // chords against the wrong list.
        android.util.Log.i("KeyPort", "keymap defaults=" + km.bindings.size +
            " single=" + km.bindings.count { it.seq.chords.size == 1 } +
            " multi=" + km.bindings.count { it.seq.chords.size > 1 } +
            " dispatchable=" + dispatchable.size +
            // A COLLISION IN THE TABLE IS SAID OUT LOUD AT LOAD, BESIDE THE OTHER THREE COUNTS. findConflicts used to
            // report a default against a default only when their contexts were identical, so a global chord and an
            // editor-scoped one on the same key passed in silence while the global won everywhere and the other was
            // dead. Nothing in the app ever asked, so the shipped table could carry such a pair for as long as nobody
            // pressed the loser. The count is on this line because the keymap row already reads it: a build whose own
            // conflicts= is not zero is a build whose table answers one chord with two commands, and the first pair is
            // named so a reader does not have to search for it.
            " conflicts=" + km.conflicts.size +
            (km.conflicts.firstOrNull()?.let { " conflict-first=" + it.a.seq + ":" + it.a.command + "/" + it.b.command } ?: ""))
    }

    /** Returns true when the key was consumed by the keymap layer. [passThrough] is set when a removed default must reach the view unhandled. */
    /**
     * A KEY THAT IS TAKEN BEFORE THE SHORTCUTS SEE IT SAYS SO.
     *
     * Every block in [dispatchKeyEvent] above the explicit shortcut cases returns true for every key it is given -
     * bigViewer, diffView, an open menu bar, the markdown preview, a live pdb session - and a key eaten there is
     * indistinguishable from a key that never arrived: on 1e0de47b F5 did nothing at all and printed nothing, and no
     * reading of the dumps could say which of them took it. This line names the block, the key and where focus was, so
     * one press answers what a day of inference could not.
     */
    private fun keyEaten(block: String, event: KeyEvent) {
        android.util.Log.i("KeyPort", "key eaten block=$block code=${event.keyCode} action=${event.action} focus=$focus")
    }

    /**
     * SAYS WHICH COMMAND A HAND-WRITTEN CHORD BRANCH RAN, in the dispatcher's own field shape.
     * A default single-chord binding never reaches the keymap dispatcher (see reloadKeymap), so it is implemented by
     * hand in dispatchKeyEvent - and until now a hand branch said nothing about which command it ran. The three
     * readings are now distinguishable: `result=command:<id>` means the dispatcher ran it; `result=none` together with
     * `run=<id>` means a hand branch ran it; neither means the chord is dead. One line per branch, and no more: this
     * is a log line, not a status message, so nothing a user sees and no record a row counts changes.
     */
    private fun keyRan(id: String) { android.util.Log.i("KeyPort", "keymap run=$id") }

    /**
     * THE COMMAND RUNNER SAYS WHAT IT RAN, WHICHEVER DOOR ASKED IT.
     *
     * [runCmdId] is the door three list-shaped surfaces come through - a chord the keymap dispatches, the terminal's
     * surface route, the panel and the tree, and now the command palette's own Enter - and until this line none of them
     * could be told from the others, or from nothing at all. `keyRan` cannot carry it: KeymapDispatchTest reads every
     * literal inside `keyRan(...)` as a chord's witness, so a second shape in that call would be counted as one.
     *
     * THE FIELD IS `cmd-run=` AND NOT `run=`: a reader that greps for the chord witness must not find this one, and a
     * row that greps for this one must not be satisfied by a chord. The value is whatever the caller named the command -
     * a command id from the keymap, a palette label from the palette - because that is what the caller has.
     */
    private fun cmdRan(id: String) { android.util.Log.i("KeyPort", "keymap cmd-run=$id") }

    /**
     * A COMMAND A CHORD RAN SAYS SO, AND IT SAYS IT HERE RATHER THAN IN runCmdId.
     *
     * runCmdId is the door for three arrivals - the keymap's own dispatch, the Welcome page's shortcut rows, and
     * anything else that names a command id - so a witness written inside it cannot tell a reader which one fired, and
     * the comment there already records why it was left undone: KeymapDispatchTest finds a chord's witness by reading the
     * literals inside keyRan(...) calls, so a second shape in the same call would be read as a witness too.
     *
     * This is that shape, in the one place only a chord reaches, with a literal ("chord-run=") that no keyRan call
     * carries - so the test's population is unchanged and a row can read "keymap chord-run=<id>" and know the chord
     * reached its command. Ctrl+K Ctrl+S is the first row that needs it: the chord is bound (Settings.kt), the command
     * exists, the file opens, and until now nothing in the app said the chord had done anything at all.
     */
    private fun chordRan(id: String) { android.util.Log.i("KeyPort", "keymap chord-run=$id") }

    private fun keymapKey(event: KeyEvent, out: BooleanArray): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return false
        if (keyUser == null) reloadKeymap()
        val d = keyUser ?: return false
        val inp = KeyBridge.input(event) ?: run {
            android.util.Log.i("KeyPort", "keymap key=code:${event.keyCode} skipped=not-a-key-input")
            return false
        }
        if (!d.isPending && !(inp.ctrl || inp.alt || inp.meta || inp.key.startsWith("f") && inp.key.length > 1)) {
            android.util.Log.i("KeyPort", "keymap key=${inp.toChord()} skipped=not-a-chord-shape pending=${d.isPending}")
            return false
        }
        if (focus == Focus.PALETTE && d.isPending.not() && !inp.ctrl && !inp.alt) {
            android.util.Log.i("KeyPort", "keymap key=${inp.toChord()} skipped=palette-focus")
            return false
        }
        // THE DECISION, IN THE APP'S OWN LOG. A pending chord eats the next key whatever it is - an unbound f-key
        // included, which is the shape that was suspected here - and this line is the only way to see whether that
        // happened without reproducing it by hand.
        val r = d.dispatch(inp)
        android.util.Log.i("KeyPort", "keymap key=${inp.toChord()} pending=${d.isPending} result=" + when (r) {
            is DispatchResult.Command -> "command:" + r.id
            is DispatchResult.Pending -> "pending"
            is DispatchResult.Cancelled -> "cancelled"
            else -> "none"
        })
        when (r) {
            is DispatchResult.Command -> {
                keyPendingToast = 0
                chordRan(r.id)
                runCmdId(r.id)
                return true
            }
            is DispatchResult.Pending -> { toast("(" + r.chords.joinToString(" ") + ") waiting for the next key"); return true }
            is DispatchResult.Cancelled -> { toast(r.chords.joinToString(" ") + " is not a command"); return true }
            DispatchResult.None -> {
                if (inp.toChord() in keyRemoved) { out[0] = true; return true }
                return false
            }
        }
    }

    /**
     * THE PALETTE'S DOOR, AND THE ONE PLACE A COMMAND CAN RUN WITHOUT SAYING SO.
     *
     * Every hand branch in dispatchKeyEvent says `keyRan(<id>)`, and KeymapDispatchTest reads those literals to prove
     * each keymap row reaches its own command. This door has no such line, so a command that exists only in cmdIds -
     * no hand branch, no router row - is reachable from the palette and invisible to every row and to that test. The
     * keymap rows are covered without it, so this is not a defect in them; it is the hole a future row would fall into
     * if it asserted "every command in cmdIds can be seen running".
     *
     * The honest fix, if that row is ever written, is a witness here that says it came from the palette
     * (`keyRan(id, via = "palette")`-shaped, with the id as its own literal), NOT one that claims a key ran. Note that
     * KeymapDispatchTest finds a chord's witness by reading the string literals inside keyRan(...) calls, so a
     * via = "palette" literal in the same call would be read as a witness too - which is why this is recorded rather
     * than done: the witness and the test have to be designed together.
     */
    private fun runCmdId(id: String) {
        cmdRan(id)
        val f = cmdIds[id]
        if (f != null) f() else {
            val c = commands.firstOrNull { it.name.equals(id, ignoreCase = true) }
            if (c != null) c.run() else toast("Unknown command: $id")
        }
        // A COMMAND RUN FROM A CHORD MUST NOT LEAVE THE PALETTE HOLDING A KEYBOARD IT NO LONGER OWNS. While the palette
        // is open, Android focus sits on the IME bridge (the palette draws its query as text, it has no field), and the
        // bridge is re-attached only when `focus` changes - LaunchedEffect(focus) { syncImeFocus() }. A chord is let
        // through the keymap while focus is PALETTE on purpose (the skip at the palette branch covers plain keys, not
        // Ctrl/Alt chords), so a command that takes Android focus - opens a tab, jumps to a line, claims the terminal -
        // used to leave the palette drawn, `focus` still saying PALETTE, and the bridge unfocused: the keys went nowhere
        // and the screen still showed the palette, which reads as "focus stayed on the palette". This is the one place
        // every chord command returns through, so the invariant is restored here rather than by guessing which surface
        // the command meant to leave behind: if the state still says the palette owns the keyboard, re-attach the view
        // that state already claims. Nothing moves focus.
        //
        // The palette's own Enter and taps do not come through here - they call goFocus(palReturn) before the command
        // runs, so they leave focus on a surface that can take it. This covers the chord path, which had no such step.
        if (focus == Focus.PALETTE) syncImeFocus()
    }

    private fun openKeybindings() {
        docs.firstOrNull { it.isKeys }?.let { active = docs.indexOf(it); return }
        val text = if (keysFile.exists()) keysFile.readText() else "[\n]\n"
        docs.add(Doc(null, "keybindings.json", text).also { it.isKeys = true })
        active = docs.size - 1
        saveHot(false); persistOpen()
    }

    private fun saveKeys(doc: Doc) {
        val raw = doc.content.toString()
        val km = Keymap.load(raw)
        val fatal = km.issues.firstOrNull { it.index < 0 }
        if (fatal != null) { toast("Keybindings not saved: " + fatal.message); return }
        keysFile.writeText(raw)
        reloadKeymap()
        doc.dirty = false
        val unknown = km.bindings.firstOrNull { it.user && it.command !in cmdIds && commands.none { c -> c.name.equals(it.command, true) } }
        val msg = km.issues.firstOrNull()?.let { "entry ${it.index + 1}: ${it.message}" }
            ?: unknown?.let { "unknown command ${it.command}" }
            ?: Keymap.firstConflictMessage(km.conflicts)
        toast(if (msg == null) "Keybindings applied" else "Applied. $msg")
    }

    private fun showKeyList() {
        val sb = StringBuilder("// Command ids you can use in keybindings.json (read only)\n// {\"key\": \"ctrl+alt+x\", \"command\": \"edit.addCursorBelow\"}\n// \"-id\" as the command removes a default. \"when\": editorFocus | terminalFocus | treeFocus | paletteOpen | splitActive\n\n")
        val keyOf = Keymap.DEFAULTS.associate { it.command to it.seq.toString() }
        for (id in cmdIds.keys.sorted()) sb.append(id.padEnd(30)).append(keyOf[id] ?: "").append('\n')
        sb.append("\n// Palette commands can also be bound by their exact name, e.g. \"File: Save\".\n")
        val d = Doc(null, "keybindings-reference", sb.toString())
        d.readOnly = true
        docs.add(d)
        active = docs.size - 1
    }

    // ---- Tasks and run (R10) ----
    private val tasksFile by lazy { java.io.File(filesDir, "tasks.json") }
    private var lastRun: Pair<String, String>? = null // command, cwd
    private var lastRunCwd = ""
    /** True when [lastRun] was a local file, so Re-run sends it down the same path instead of demanding a server terminal. */
    private var lastRunLocal = false
    /** A local run waiting for the shell it started: the command, already resolved against its directory. */
    private var pendingRun: String? = null
    /** A global chord waiting for the file it was aimed at to open: run.start or debug.start from the tree's selection. */
    private var pendingRunCmd: String? = null

    /**
     * A RUN OF A LOCAL FILE STARTS THE LOCAL SHELL ITSELF, and that is the decision this function used to get wrong. The
     * old precondition was one line for both kinds of run - a terminal must already be connected or have a shell - and
     * a local script has no server in it at all: F5 on a file from the picker wrote the buffer, refused with "Terminal
     * not ready. For the server: palette > Terminal: SSH connect", and ran nothing. The refusal named an SSH connection
     * for a run that needs none, which sends a person looking for a server that is not in their way.
     *
     * So [local] says which run this is. A local run opens the pane - which is what composes it and starts the shell -
     * and leaves the command for the shell to take when it reports ready; the server path keeps its precondition,
     * because a server command really does need the SSH session that carries it.
     */
    private fun runInTerminal(command: String, cwdAbs: String, local: Boolean = false): Boolean {
        debugTerm = null   // debugRun sets it again after a successful start
        lastRun = command to cwdAbs
        lastRunCwd = cwdAbs
        lastRunLocal = local
        val full = Tasks.fullCommand(cwdAbs, command)
        val t = term
        if (t != null && t.sendCommand(full)) {
            termOpen = true
            goFocus(Focus.TERMINAL)
            return true
        }
        if (!local) { toast("Terminal not ready. For the server: palette > Terminal: SSH connect"); return false }
        // THE PANE MAY NOT EXIST AT ALL: F5 on a fresh install has never opened one. Creating it here is the same call
        // the link room and the palette use, and the shell starts as soon as the pane is laid out.
        if (term == null) { terms.add(newPane()); termIdx = 0 }
        pendingRun = full
        termOpen = true
        goFocus(Focus.TERMINAL)
        return true
    }

    private fun projectDir(): String = remoteFs.cwd.ifEmpty { "~" }

    private fun runCurrentFile() {
        // EVERY EXIT FROM A RUN SAYS WHICH ONE IT TOOK. A run that does nothing is the hardest thing to measure from
        // outside: on 1020445b F5 with a document on screen wrote nothing, said nothing, and left the status row exactly
        // as it was, so a hand reading of the device could not tell "the key never arrived" from "the run had no
        // document". The three refusals now speak on the said channel, which the rows already read, and the one that
        // proves a stale index names the index and the size it was stale against.
        val doc = docs.getOrNull(active)
        if (doc == null) { say("run.nodoc", "Run: no document at index $active of ${docs.size}"); return }
        val rp = doc.remote
        // THE STATE THE RUN ACTED ON, NAMED BEFORE ANY BRANCH IS TAKEN. Every exit below can say what it refused, but a
        // press that produces nothing at all still has to be readable: this line says which document, whether it carries
        // a remote path, whether it is dirty, and where it sits in the list - the four facts that decide which exit the
        // press will take. A row that reads it can tell a wrong document from a wrong key.
        //
        // IT IS A LOG LINE AND NOT A `say`, and that is the correction: `say` also sets statusMsg and emits a said
        // record, so this line painted the status row with the document's state before run.local replaced it, and made
        // one run produce two said records where there had been one - a row counting said lines per run would red on
        // the instrument rather than on the app. An instrument may not change what a person sees or how many records a
        // row can count. Same four facts, same KeyPort tag as dpad-key and keymap, and the said channel is untouched:
        // one run, one said line, still run.local.
        android.util.Log.i("KeyPort", "run.entry doc='${doc.name}' remote=${rp != null} dirty=${doc.dirty} index=$active of ${docs.size}")
        if (rp != null) {
            if (doc.dirty) { toast("Save first (Ctrl+S), the server copy is older"); return }
            val cmd = Tasks.runner(rp) ?: run { say("runner.none", "No runner for ${doc.name}. Add a task in tasks.json"); return }
            runInTerminal(cmd, rp.substringBeforeLast('/', "/").ifEmpty { "/" })
            return
        }
        // A LOCAL FILE RUNS IN THE LOCAL SHELL. It used to go to the server and nowhere else: with no SSH connection -
        // the default state of a fresh install - Run on a local script wrote nothing and toasted "Could not copy to
        // the server", so a script being edited on the phone could not be run at all. The buffer is written into the
        // shell's own HOME (filesDir, see LocalShell.env), the one directory the shell can read, and the command names
        // the shell the app actually ships: sh, which in this app is BusyBox ash.
        val fileName = runFileName(doc)
        if (Tasks.localRunner(fileName) == null) { say("runner.none", Tasks.localRunnerWhy(doc.name)); return }
        val dir = java.io.File(filesDir, "run").apply { mkdirs() }
        val dest = java.io.File(dir, fileName)
        try { dest.writeText(doc.content.toString()) }
        catch (e: Throwable) { say("run.writefail", "Could not write ${dest.name}: ${e.message}"); return }
        val cmd = Tasks.localRunner(dest.absolutePath) ?: run { say("runner.none", Tasks.localRunnerWhy(doc.name)); return }
        // THE BUFFER IS ON DISK AND THE COMMAND IS ABOUT TO GO. A row can tell a run that never wrote from one that
        // wrote and never reached a shell, which are two different defects that looked identical from a dump.
        say("run.local", "Run ${doc.name} as ${dest.name}")
        runInTerminal(cmd, dir.absolutePath, local = true)
    }

    // ---- Debug basics (R14): pdb in the server terminal ----
    /**
     * BREAKPOINTS OUTLIVE THE TAB. They are stored per document (Breakpoints in Persist.kt) when a press changes them,
     * and asked for once when a Doc is first activated - so closing a tab, reopening a folder or restarting the app no
     * longer loses them, and a breakpoint whose file has moved on is dropped rather than left on a line that is no
     * longer the user's. Both outcomes say so on the log, because "my breakpoints vanished" needs a reading that says
     * whether they were restored, dropped, or never stored.
     */
    private fun loadBreakpoints(d: Doc) {
        if (d.bpLoaded) return
        d.bpLoaded = true
        val k = Breakpoints.key(d.uri?.toString(), d.remote) ?: return
        val all = Breakpoints.decode(prefs.getString("breakpoints", null))
        val e = all[k] ?: return
        // A REMOTE TAB HAS NO BYTE BASELINE OF ITS OWN (its staleness is the server mtime), so it never claims one
        // here: an unknown hash keeps the lines instead of dropping them on a comparison that was never made.
        val diskHash = if (d.remote != null) null else d.contentHash
        val lines = Breakpoints.restore(e, diskHash)
        if (lines == null) {
            all.remove(k)
            prefs.edit().putString("breakpoints", Breakpoints.encode(all)).apply()
            android.util.Log.i("KeyPort", "bp dropped file='${d.name}' why=changed-on-disk stored=${e.hash ?: "unknown"} disk=${diskHash ?: "unknown"}")
            return
        }
        d.breakpoints.addAll(lines)
        android.util.Log.i("KeyPort", "bp restored file='${d.name}' lines=${lines.size}")
    }

    private fun saveBreakpoints(d: Doc) {
        val k = Breakpoints.key(d.uri?.toString(), d.remote) ?: return
        val all = Breakpoints.decode(prefs.getString("breakpoints", null))
        val hash = if (d.remote != null) null else d.contentHash
        if (d.breakpoints.isEmpty()) all.remove(k) else Breakpoints.put(all, k, hash, d.breakpoints)
        prefs.edit().putString("breakpoints", Breakpoints.encode(all)).apply()
    }

    private fun toggleBreakpoint() {
        // THE MARK IS A PIXEL AND THE TOAST FADES. F9's keycode arrives (code=139 on the device) and the gutter mark
        // was unprovable: once the toast was gone, a row had nothing to read that said a breakpoint had been set. One
        // line per press, in the shape the rest of this log uses: the line number as the toast says it (1-based) and
        // set or cleared, never any file text. The three refusals name themselves for the same reason.
        val doc = docs.getOrNull(active) ?: run {
            android.util.Log.i("KeyPort", "bp fail reason=nodoc index=$active of ${docs.size}")
            return
        }
        val ed = editor ?: run {
            android.util.Log.i("KeyPort", "bp fail reason=noeditor file='${doc.name}'")
            return
        }
        if (!doc.name.endsWith(".py")) {
            android.util.Log.i("KeyPort", "bp fail reason=notpython file='${doc.name}'")
            toast("Breakpoints work on Python files"); return
        }
        val line = ed.cursor.leftLine
        val set = if (!doc.breakpoints.remove(line)) { doc.breakpoints.add(line); true } else false
        ed.postInvalidate()
        saveBreakpoints(doc)
        android.util.Log.i("KeyPort", "bp line=${line + 1} ${if (set) "set" else "cleared"} file='${doc.name}'")
        pdbBreakpoint(doc, line + 1, set)
        toast(if (set) "Breakpoint on line ${line + 1}" else "Breakpoint removed")
    }

    /**
     * TELLS A LIVE pdb ABOUT THE BREAKPOINT, IN THE FORM THE SESSION WAS STARTED WITH.
     *
     * Without this, F9 during a session only edited doc.breakpoints and repainted the gutter: the command line pdb was
     * started with was composed by Pdb.command at the start, so the running session never heard about a mark set after
     * it, and the next stop did not happen. That is half a debugger for someone driving it from the keyboard.
     *
     * THE FILE IS THE ONE THE SESSION IS ON, and that is a deliberate limit rather than an oversight. Pdb.command starts
     * pdb on an absolute path (`b <dest>:<line>`), and a copy of a local file lands under runFileName's mangled name, so
     * the path pdb knows is not the tab's own name. Rather than guess, this sends only when the toggled document is the
     * one the session was started from, and names the skip otherwise.
     *
     * AT A PROMPT IS REPORTED, NOT REQUIRED. pdb only reads a command when it is stopped at `(Pdb)`, and this reuses the
     * six-line window DebugKeys.atPdbPrompt already decides for the mapped keys instead of inventing a second answer.
     * When the program is running the text is queued by the PTY and read at the next prompt, which is why the log line
     * carries `atprompt=0` rather than the command being withheld.
     *
     * WHAT THIS PROVES AND WHAT IT DOES NOT. It proves the command was SENT - that is the line a row can assert. It does
     * not prove pdb accepted it; that answer arrives on the terminal, and reading it means waiting for the next prompt.
     */
    private fun pdbBreakpoint(doc: Doc, line1: Int, set: Boolean) {
        val t = debugTerm ?: return
        if (!t.isConnected || !terms.contains(t)) return
        val f = debugFile ?: return
        if (debugDocName != doc.name) {
            android.util.Log.i("KeyPort", "bp.pdb skip reason=otherfile file='${doc.name}' debugging='${debugDocName ?: "none"}'")
            return
        }
        val atPrompt = DebugKeys.atPdbPrompt(t.recentLines(6))
        t.sendCommand((if (set) "b " else "clear ") + "$f:$line1")
        android.util.Log.i("KeyPort", "bp.pdb sent=${if (set) "b" else "clear"} line=$line1 file='$f' atprompt=${if (atPrompt) 1 else 0}")
    }

    private fun debugCurrentFile() {
        // EVERY EXIT FROM A DEBUG START NAMES ITSELF. "pdb started" was unmeasurable from outside: the terminal is a
        // canvas, uiautomator cannot read it, and nothing on the log said a session began - so a Ctrl+F5 that reached
        // the shell and one that was refused at the door read the same, and a row had to call the cell NO-SIGNAL.
        // Each refusal below writes `debug.pdb fail reason=<why>`, and a start writes `debug.pdb start` (see debugRun),
        // so "no line at all" and "a line saying it failed" are different facts. No prompt text and nothing the user
        // types is ever written: these lines carry paths, a target and a count.
        val doc = docs.getOrNull(active) ?: run {
            android.util.Log.i("KeyPort", "debug.pdb fail reason=nodoc index=$active of ${docs.size}")
            return
        }
        if (!doc.name.endsWith(".py")) {
            android.util.Log.i("KeyPort", "debug.pdb fail reason=notpython file='${doc.name}'")
            toast("Debug runs Python files (pdb)"); return
        }
        val rp = doc.remote
        if (rp != null && doc.dirty) {
            android.util.Log.i("KeyPort", "debug.pdb fail reason=dirty file='$rp'")
            toast("Save first (Ctrl+S), the server copy is older"); return
        }
        val bps = doc.breakpoints.toList()
        debugDocName = doc.name
        if (rp != null) { debugRun(Pdb.command(rp, bps), rp.substringBeforeLast('/', "/").ifEmpty { "/" }, rp, "remote", bps.size); return }
        val text = doc.content.toString()
        toast("Copying to the server and starting pdb...")
        Thread {
            try {
                val dir = remoteRunDir()
                val dest = "$dir/" + runFileName(doc)
                remoteFs.write(dest, text)
                runOnUiThread { debugRun(Pdb.command(dest, bps), dir, dest, "local", bps.size) }
            } catch (e: Throwable) {
                android.util.Log.i("KeyPort", "debug.pdb fail reason=copyfail file='${doc.name}' msg=${e.message}")
                runOnUiThread { toast("Could not copy to the server: ${e.message}") }
            }
        }.start()
    }

    private var debugTerm: TerminalPane? = null
    /** The file the live debug session is on, so a later line can name it without reading the terminal. */
    private var debugFile: String? = null
    /**
     * The document the live session was started from, so a breakpoint toggled in ANOTHER tab is not sent to pdb.
     * pdb resolves a bare name in its own working directory, and a copy of a local file lands under a mangled name
     * (runFileName prefixes the hot id), so the file pdb knows and the tab the user is looking at are not the same
     * string. The name is the only thing that can say whether they are the same document.
     */
    private var debugDocName: String? = null
    /** The line pdb is paused on (1-based), or null when no session is paused. Read from pdb's own frame line. */
    private var debugPausedLine by mutableStateOf<Int?>(null)

    /**
     * Set or clear the paused line and say it on the editor's own accessibility label, which is the only part of the
     * gutter a dump can see: the arrow is drawn on the canvas, so a row that needs to know the mark is there reads
     * the label instead. The existing "Code editor" label is kept, not replaced.
     */
    /** Which file the paused line belongs to: the mark must not follow the user to another tab. */
    private var debugPausedUri: String? = null

    private fun showPausedLine(ln: Int?) {
        debugPausedLine = ln
        debugPausedUri = if (ln == null) null else docs.getOrNull(active)?.let { lspUri(it) }
        refreshPausedMark()
    }

    /** The paused line for the file on screen, or null: one editor view serves every tab, so both the arrow and the
     *  accessibility label have to be re-derived when the tab changes, not carried over from the last one. */
    private fun pausedLineHere(): Int? {
        val here = docs.getOrNull(active)?.let { lspUri(it) } ?: return null
        return if (debugPausedUri == here) debugPausedLine else null
    }

    private fun refreshPausedMark() {
        val ed = editor ?: return
        val ln = pausedLineHere()
        ed.contentDescription = if (ln == null) "Code editor" else "Code editor. Paused at line $ln"
        ed.postInvalidate()
    }

    /** Set once the first (Pdb) prompt appears: before it, keys must not end the debug session (pdb is still starting). */
    private var debugSawPrompt = false

    private fun debugRun(cmd: String, cwd: String, file: String, src: String, bps: Int) {
        if (runInTerminal(cmd, cwd)) {
            debugTerm = term; debugSawPrompt = false; debugFile = file
            // THE PROMPT IS WATCHED FOR, not waited for on a keypress: pdb prints its prompt into the terminal on its
            // own, and a row that presses Ctrl+F5 and stops would otherwise never see the live line.
            term?.let { p -> p.onOutput = { debugLive(p) } }
            // THE SESSION IS HANDED TO A SHELL, AND THIS SAYS SO: the file it will debug, the directory it starts in,
            // whether the terminal carrying it is the SSH session or the local PTY, and that session's own address -
            // user@host:port over ssh, which is the socket the debugger is on. The pid is `none` on purpose: the pdb
            // child runs inside a PTY this app does not own (a JSch channel, or a vendored terminal whose pid is not
            // exposed), so any number printed here would be a different process than the debugger. A field that says
            // none is a fact a row can assert; a guessed pid is a lie the row would trust.
            val t = term
            // bps IS THE BREAKPOINT SET'S OWN SIZE, PASSED IN, NOT PARSED OUT OF THE COMMAND LINE. It used to be counted
            // from the command (every " -c " in it), and Pdb.command appends " -c continue" whenever there is at least
            // one breakpoint - so one breakpoint read as two and the field the row trusted said a count that did not
            // follow the presses. The set is the fact; the command line is a rendering of it.
            //
            // src= IS WHERE THE DOCUMENT CAME FROM, transport= IS WHICH TERMINAL CARRIED THE COMMAND, and they are
            // different questions: a local Python file is copied to the server cache and debugged there (this device
            // carries no python3 - see Tasks.localRunnerWhy), so src=local can land on transport=ssh. Reading only
            // transport= made a local document look like it had taken the remote path; src= says which side it started
            // on and file= says where it landed.
            android.util.Log.i("KeyPort", "debug.pdb start src=$src file='$file' cwd='$cwd' transport=${if (t?.isConnected == true) "ssh" else "local"} target='${t?.title ?: "none"}' bps=$bps pid=none")
            toast("pdb: F10 next, F11 step, Shift+F11 return, F6 continue, Shift+F6 quit")
        } else {
            android.util.Log.i("KeyPort", "debug.pdb fail reason=noterminal src=$src file='$file' cwd='$cwd'")
        }
    }

    /**
     * THE PROMPT ANSWERED, which is the only proof that pdb is live: the handoff can succeed and the interpreter still
     * never come up (no python3 on the server, a shell that ate the command). Said once per session, from whichever
     * comes first - the terminal's own output callback, or a key pressed while the prompt is on screen. No prompt text
     * and nothing the user typed is written: the file and the terminal's address, nothing the debugger printed.
     */
    private fun debugLive(t: TerminalPane) {
        if (debugTerm !== t || debugSawPrompt) return
        debugSawPrompt = true
        android.util.Log.i("KeyPort", "debug.pdb live file='${debugFile ?: "none"}' target='${t.title}'")
    }

    /** Sends a pdb command, only to the terminal that debugCurrentFile started. */
    private fun pdbKey(c: String) {
        val t = debugTerm
        if (t == null || !t.isConnected || !terms.contains(t)) { showPausedLine(null); say("pdb.notdebug", "Not debugging. Ctrl+F5 starts pdb"); return }
        t.sendCommand(c)
        if (c == "q") { debugTerm = null; debugFile = null; debugDocName = null; showPausedLine(null) }
    }

    private fun rerunLast() {
        val l = lastRun ?: run { say("rerun.nothing", "Nothing to rerun yet"); return }
        runInTerminal(l.first, l.second, local = lastRunLocal)
    }

    private val tasksRemoteFailLogged = HashSet<String>()

    private fun loadTasks(onDone: (List<TaskDef>, List<String>) -> Unit) {
        Thread {
            val tasks = ArrayList<TaskDef>()
            val issues = ArrayList<String>()
            if (tasksFile.exists()) Tasks.parse(tasksFile.readText()).let { tasks.addAll(it.tasks); issues.addAll(it.issues.map { m -> "tasks.json $m" }) }
            if (remoteFs.cwd.isNotEmpty()) {
                val tasksPath = remoteFs.cwd.trimEnd('/') + "/.keyport/tasks.json"
                try {
                    val (raw, size) = remoteFs.readBytes(tasksPath)
                    if (size in 1..200_000) Tasks.parse(String(raw)).let { tasks.addAll(0, it.tasks); issues.addAll(it.issues.map { m -> ".keyport/tasks.json $m" }) }
                } catch (t: Throwable) {
                    // A PROJECT WITH NO tasks.json IS NORMAL AND STAYS QUIET; A READ THAT FAILED IS NOT THE SAME THING.
                    // Swallowing both made a dead SFTP link look like a project with no tasks: the list came back empty,
                    // nothing was shown, and the only evidence was a file that was never read. A missing file is the one
                    // case that means "no tasks here"; anything else is the link, and it says so once per path.
                    val missing = (t as? com.jcraft.jsch.SftpException)?.id == com.jcraft.jsch.ChannelSftp.SSH_FX_NO_SUCH_FILE
                    if (!missing && tasksRemoteFailLogged.add(tasksPath)) android.util.Log.w("KeyPort", "tasks.remote unreadable path=" + tasksPath + " msg=" + t.message, t)
                }
            }
            runOnUiThread { onDone(tasks, issues) }
        }.start()
    }

    private fun showTasks() {
        loadTasks { tasks, issues ->
            val doc = docs.getOrNull(active)
            val file = doc?.remote
            val rows = ArrayList<PRow>()
            rows.add(PRow("Run current file  (F5)") { runCurrentFile() })
            if (lastRun != null) rows.add(PRow("Rerun last: ${lastRun!!.first.take(50)}  (Shift+F5)") { rerunLast() })
            for (t in tasks) rows.add(PRow(t.label + "   " + t.command.take(40)) {
                val cwd = Tasks.resolveCwd(projectDir(), t.cwd)
                runInTerminal(Tasks.expand(t.command, file, cwd), cwd)
            })
            rows.add(PRow("Edit tasks.json") { openTasksFile() })
            showList(rows, "Tasks (project: ${projectDir()})" + if (issues.isNotEmpty()) "  ! ${issues.first()}" else "")
        }
    }

    private fun openTasksFile() {
        docs.firstOrNull { it.isTasks }?.let { active = docs.indexOf(it); return }
        val text = if (tasksFile.exists()) tasksFile.readText() else "[\n  {\"label\": \"Run tests\", \"command\": \"pytest -q\", \"cwd\": \".\"}\n]\n"
        docs.add(Doc(null, "tasks.json", text).also { it.isTasks = true })
        active = docs.size - 1
    }

    private fun saveTasks(doc: Doc) {
        val raw = doc.content.toString()
        val p = Tasks.parse(raw)
        if (p.issues.any { it.startsWith("invalid JSON") || it.startsWith("tasks root") }) { toast("Tasks not saved: " + p.issues.first()); return }
        tasksFile.writeText(raw)
        doc.dirty = false
        toast(if (p.issues.isEmpty()) "Saved ${p.tasks.size} tasks" else "Saved. ${p.issues.first()}")
    }

    /** F8: list file:line locations in the terminal output, newest first. */
    /** Name of the server copy of a local tab: unique per tab, so two tabs with the same name do not overwrite each other. */
    private fun runFileName(doc: Doc) = doc.hotId.take(8) + "_" + doc.name.replace(Regex("[^A-Za-z0-9._-]"), "_")

    /** A private (mode 700) per-user folder on the server for copies of local files to run; /tmp would let other users swap the script. Call off the UI thread. */
    private fun remoteRunDir(): String {
        // Through sh -c so a fish or csh login shell does not have to parse it. Copies older than a day are removed.
        val script = "d=\"\$HOME/.cache/keyport-run\"; mkdir -p \"\$d\" && chmod 700 \"\$d\" && cd \"\$d\" && { find . -type f -mtime +1 -delete 2>/dev/null; pwd; }"
        val out = remoteFs.exec("sh -c " + shq(script)).trim().lineSequence().lastOrNull().orEmpty()
        if (!out.startsWith("/")) error("cannot create the run folder on the server")
        return out
    }

    private fun showTerminalErrors() {
        val lines = term?.recentLines(600) ?: emptyList()
        val locs = Tasks.errorLocations(lines)
        if (locs.isEmpty()) { say("term.noloc", "No file:line locations in the terminal output"); return }
        val base = lastRunCwd.ifEmpty { projectDir() }
        showList(locs.map { l ->
            val abs = Tasks.resolveErrPath(l.path, base)
            PRow("${l.path}:${l.line}${if (l.col > 0) ":" + l.col else ""}  ${l.text.take(60)}") { openRemote(abs, l.line) }
        }, "${locs.size} locations in terminal output (newest first)")
    }

    // Find / replace / go to line
    private var findText by mutableStateOf("")
    /** True when the find field is selected (Ctrl+A, or right after the bar opens with a query): the next typed char, Backspace or a paste replaces it. State, so the drawn selection follows it. */
    private var findFresh by mutableStateOf(false)
    private fun findField() = FindField().also { it.text = findText; it.fresh = findFresh }
    private fun findApply(f: FindField) { findText = f.text; findFresh = f.fresh }
    /** Soft keyboard visible (landscape layout hides the terminal and status line while it is). */
    private var imeShown by mutableStateOf(false)
    // App-observed IME state, tracking the USER's keyboard in the editor/terminal, not a rootWindowInsets
    // snapshot: the palette/find/go-to bridge raises the IME itself while an overlay is open (syncImeFocus),
    // so at Settings-open time the keyboard is physically up even when the user had put it down, and the
    // snapshot cannot tell the two apart (the snapshot read IME up at Settings-open on the IMEDOWN row, run 47214449983). Updated by the insets-animation callback on the decorView and at
    // the app's own editor/terminal hide()/showSoftInput call sites; bridge-owned shows are suppressed via
    // bridgeIme. The Settings restore reads this once.
    private var keyboardUp = false
    private var bridgeIme = false
    // A Settings-close restore posts its show; the panel's own pre-close hide end can land before the show end and
    // must not clear the flag (QA review: a time window was a guess and stamped too late, inside the post).
    private var restoreShowPending = false   // set in onDispose before the post; cleared by the show end or a 1 s timeout

    /** Landscape: hide the status bar for the extra height; portrait: show it. */
    private fun applyOrientationBars() {
        val c = androidx.core.view.WindowCompat.getInsetsController(window, window.decorView)
        c.systemBarsBehavior = androidx.core.view.WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        if (resources.configuration.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE) c.hide(androidx.core.view.WindowInsetsCompat.Type.statusBars())
        else c.show(androidx.core.view.WindowInsetsCompat.Type.statusBars())
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        applyOrientationBars()
    }
    private var replText by mutableStateOf("")
    private var replMode by mutableStateOf(false)
    private var inReplField by mutableStateOf(false)
    private var caseSens by mutableStateOf(false)
    private var useRegex by mutableStateOf(false)
    /** Whole word: the query is matched only where it stands as a word. Ignored in regex mode, which says so in [FindPattern]. */
    private var wholeWord by mutableStateOf(false)
    private var findInfo by mutableStateOf("")
    /**
     * A search over a document this large costs the whole buffer per keystroke: the searcher copies it, enumerates
     * every match, and openJump copies it again for a regex pass, all on the main thread. On the 12 MB viewer (a
     * 1 MB read-only window of 400,000 lines) one keystroke in the find bar produced an ANR - input dispatching
     * timed out after 5000 ms on KeyEvent SPACE (run 48225957126). Above this size a search stops at [findMatchCap]
     * matches and the bar prints the count as a floor, "1/2000+".
     */
    private val largeFindChars = 262_144
    private val findMatchCap = 2_000
    private var gotoText by mutableStateOf("")
    /** The whole go-to-line field is selected (Ctrl+A). */
    private var gotoSelected by mutableStateOf(false)
    /** The replace field of the find bar is selected (Ctrl+A); the find field carries the same flag in FindField.fresh. */
    private var replSel by mutableStateOf(false)
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())

    private var fontSize by mutableStateOf(14f)
    private val settingsFile by lazy { java.io.File(filesDir, "settings.json") }
    private var tabSize by mutableIntStateOf(4)
    private var insertSpacesUi by mutableStateOf(true)
    private var wrap by mutableStateOf(false)
    private var lineNumbersOn by mutableStateOf(true)
    private var lineSpacing by mutableStateOf(1.0f)
    private var termOpen by mutableStateOf(false)
    /** The terminal takes the whole column even in landscape, instead of the band that shares it with the editor. */
    private var termFull by mutableStateOf(false)
    /**
     * The band height the layout last composed, in dp (0 = no band). dispatchKeyEvent cannot see composition state, and
     * the two keys the band gives back have to know whether the editor is on screen beside the terminal.
     */
    private var termBandDp = 0
    private var allFilesOk by mutableStateOf(true)
    private fun allFilesGranted(): Boolean = android.os.Build.VERSION.SDK_INT < 30 || runCatching { android.os.Environment.isExternalStorageManager() }.getOrDefault(true)
    private fun refreshAllFiles() { allFilesOk = allFilesGranted() }
    private var openMenu by mutableStateOf<String?>(null)
    private var menuSel by mutableIntStateOf(0)
    private fun menuItems(g: String) = commands.filter { menuGroupOf(it.name) == g }
    /** Keyboard control of the menu bar: Left/Right switch groups, Up/Down pick, Enter runs, Esc closes. Returns true when the key was consumed. */
    private fun menuKey(event: KeyEvent): Boolean {
        val g = openMenu ?: return false
        if (event.action != KeyEvent.ACTION_DOWN) return true
        val items = menuItems(g)
        when (event.keyCode) {
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_F10 -> { openMenu = null; goFocus(focus) }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { openMenu = menuGroups[(menuGroups.indexOf(g) + 1) % menuGroups.size]; menuSel = 0 }
            KeyEvent.KEYCODE_DPAD_LEFT -> { openMenu = menuGroups[(menuGroups.indexOf(g) - 1 + menuGroups.size) % menuGroups.size]; menuSel = 0 }
            KeyEvent.KEYCODE_DPAD_DOWN -> menuSel = (menuSel + 1).coerceAtMost((items.size - 1).coerceAtLeast(0))
            KeyEvent.KEYCODE_DPAD_UP -> menuSel = (menuSel - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_MOVE_HOME -> menuSel = 0
            KeyEvent.KEYCODE_MOVE_END -> menuSel = (items.size - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> { val c = items.getOrNull(menuSel); openMenu = null; c?.run() }
        }
        return true
    }
    private fun openMenuBar() { menuSel = 0; openMenu = "File" }
    private var showSettingsUi by mutableStateOf(false)
    /** Left edge (root px) of the landscape Settings panel while it is open, else Int.MAX_VALUE; the menu bar ends there so its tab is not hidden. */
    private var settingsLeftPx by androidx.compose.runtime.mutableIntStateOf(Int.MAX_VALUE)

    /** Top menu groups: every palette command (and so every shortcut) gets an on-screen entry in a logical place. */
    private val menuGroups = listOf("File", "Settings", "Edit", "Search", "View", "Go", "Code", "Run", "Terminal", "Git", "Remote")
    private fun menuGroupOf(name: String): String = when (name.substringBefore(":")) {
        "File", "Preferences" -> "File"
        "Edit" -> "Edit"
        "Search" -> "Search"
        "View" -> "View"
        "Go" -> "Go"
        "Python", "Markdown", "Fold" -> "Code"
        "Run", "Debug", "Tasks" -> "Run"
        "Terminal" -> "Terminal"
        "Git" -> "Git"
        "Remote" -> "Remote"
        "Settings" -> "Settings"
        else -> "File"
    }

    private val menuX = androidx.compose.runtime.mutableStateMapOf<String, Int>()
    private var menuBarBottom by mutableStateOf(0)
    /** Last menu-box line written, so the dropdown's geometry is reported on a change and not per recomposition. */
    private var lastMenuBoxLog = ""
    private var contentTop by mutableStateOf(0)
    private var contentBottom by mutableStateOf(0)
    private var statusTop by mutableStateOf(0)
    private var tabBarBottom by mutableStateOf(0)
    private var termChromeBottom by mutableStateOf(0)

    @androidx.compose.runtime.Composable
    private fun MenuBar(info: String? = null, tabs: (@androidx.compose.runtime.Composable () -> Unit)? = null) {
        val barScroll = rememberScrollState()
        val groupPos = androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateMapOf<String, IntArray>() }
        var barW by androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(0) }
        // Keep the open group on screen: portrait shows only part of the bar, and F10 / Left / Right cycling moves openMenu.
        LaunchedEffect(openMenu, barW) {
            val g = openMenu ?: return@LaunchedEffect
            val pos = groupPos[g] ?: return@LaunchedEffect
            if (barW == 0) return@LaunchedEffect
            val x = pos[0]; val w = pos[1]
            when {
                x < barScroll.value -> barScroll.animateScrollTo(x)
                x + w > barScroll.value + barW -> barScroll.animateScrollTo(x + w - barW)
            }
            // The row reports where it settled, so a QA row can assert that opening a group by keyboard really
            // brought it on screen instead of judging the pixels by eye.
            android.util.Log.w("KeyPort", "menu-row-open group=$g off=${barScroll.value} w=$barW max=${barScroll.maxValue}")
        }
        // One line per measured row: whether the group row is wider than the bar at all. At 411dp portrait it is
        // (File..Run visible, Terminal/Git/Remote hidden); at tablet width it is not.
        // No delay in this effect: a suspended delay here keeps a Compose test waiting for idle and stalls every
        // activity test for a minute (S7/S8/S9 on run 47279509850). It re-runs when the viewport, the group count or
        // the scroll range changes, which is what a width change does, and a cold start that reads zeros is
        // covered by the row's own re-read.
        LaunchedEffect(barW, groupPos.size, barScroll.maxValue) {
            if (barW <= 0) return@LaunchedEffect
            // content is the real width of the eleven groups, taken from each group's x and width inside the row
            // (positionInParent, so the scroll offset does not enter). Measuring the scrollable Row itself would
            // not do: a scroll container reports min(content, constraint), which is the same number as the Box.
            // So w == content means the row wrapped its content, and w > content means it filled the cap.
            val cw = groupPos.values.maxOfOrNull { it[0] + it[1] } ?: 0
            val ov = barScroll.maxValue in 1 until Int.MAX_VALUE
            android.util.Log.w("KeyPort", "menu-row w=$barW content=$cw max=${barScroll.maxValue} overflow=${if (ov) 1 else 0} groups=${menuGroups.size}")
        }
        var barRightPx by androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(0) }
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.onGloballyPositioned { barRightPx = it.positionInRoot().x.toInt() + it.size.width }) {
        val insetPx = if (settingsLeftPx == Int.MAX_VALUE) 0 else (barRightPx - settingsLeftPx).coerceAtLeast(0)
        val inset = with(androidx.compose.ui.platform.LocalDensity.current) { insetPx.toDp() }
        val barMax = maxWidth - inset
        val tabW = (barMax * 0.4f).coerceIn(120.dp, 220.dp)
        Row(
            Modifier.fillMaxWidth().padding(end = inset).background(Pal.panel).padding(horizontal = 4.dp)
                .onGloballyPositioned { menuBarBottom = it.positionInRoot().y.toInt() + it.size.height },
            verticalAlignment = Alignment.CenterVertically,
        ) {
          // The row is not filled: it measures to min(content, cap), so in the one-row layout the tab strip sits
          // straight after the last group instead of at the cap edge. barW is that width, which is the viewport
          // whenever the groups overflow and the content width when they fit.
          val groupRowMod = if (tabs != null) Modifier.widthIn(max = barMax - tabW - 8.dp) else Modifier.weight(1f)
          // A group row wider than the bar scrolls. Without a mark on the edge that still has groups the cut group
          // reads as a broken bar (411dp portrait shows "Run" sliced and hides Terminal, Git and Remote). The marks
          // are drawn by the row itself inside its own bounds, so they take no input, add no size and cannot shift
          // the bar; a keyboard-opened group scrolls itself into view in the effect above.
          Row(groupRowMod.onSizeChanged { barW = it.width }
              .drawWithContent {
                  drawContent()
                  // No marks while a menu is open: the dropdown already shows where the work is, and the band would
                  // sit on top of the open group's own label (441-portrait-remote.png showed "Rem" for Remote).
                  if (openMenu == null && barScroll.maxValue in 1 until Int.MAX_VALUE) {
                      val band = 26.dp.toPx()
                      val top = Pal.panel
                      if (barScroll.value < barScroll.maxValue) {
                          drawRect(Brush.horizontalGradient(listOf(Pal.panel.copy(alpha = 0f), top)), topLeft = Offset(size.width - band, 0f), size = Size(band, size.height))
                          val cx = size.width - band * 0.55f; val cy = size.height / 2f; val r = 4.dp.toPx()
                          val col = Pal.dim; val sw = 1.6.dp.toPx()
                          drawLine(col, Offset(cx - r, cy - r), Offset(cx + r, cy), strokeWidth = sw)
                          drawLine(col, Offset(cx - r, cy + r), Offset(cx + r, cy), strokeWidth = sw)
                      }
                      if (barScroll.value > 0) {
                          drawRect(Brush.horizontalGradient(listOf(top, Pal.panel.copy(alpha = 0f))), size = Size(band, size.height))
                          val cx = band * 0.55f; val cy = size.height / 2f; val r = 4.dp.toPx()
                          val col = Pal.dim; val sw = 1.6.dp.toPx()
                          drawLine(col, Offset(cx + r, cy - r), Offset(cx - r, cy), strokeWidth = sw)
                          drawLine(col, Offset(cx + r, cy + r), Offset(cx - r, cy), strokeWidth = sw)
                      }
                  }
              }
              .horizontalScroll(barScroll), verticalAlignment = Alignment.CenterVertically) {
            for (g in menuGroups) {
                Box(
                    Modifier.background(if (openMenu == g) Pal.line else Color.Transparent)
                        .clickable { menuSel = 0; openMenu = if (openMenu == g) null else g }.heightIn(min = 32.dp).padding(horizontal = 8.dp)
                        .onGloballyPositioned { menuX[g] = it.positionInRoot().x.toInt(); groupPos[g] = intArrayOf(it.positionInParent().x.toInt(), it.size.width) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(text = g, color = if (openMenu == g) Pal.hi else Pal.text, fontSize = 12.sp, maxLines = 1)
                }
            }
          }
          if (tabs != null) Box(Modifier.width(tabW)) { tabs() }
          if (info != null) Text(info, color = Pal.dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(start = 8.dp, end = 6.dp))
        }
        }
    }

    // The dropdown is an in-window overlay (not a Popup) so touch QA and accessibility see it in the same hierarchy.
    @OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
    @androidx.compose.runtime.Composable
    private fun MenuDropdown() {
        val g = openMenu ?: return
        val density = androidx.compose.ui.platform.LocalDensity.current.density
        val screenWdp = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp
        val panelWdp = minOf(280, screenWdp - 8)
        val maxX = ((screenWdp - panelWdp - 4) * density).toInt().coerceAtLeast(0)
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxSize()) {
            // The panel never runs past the window: its height is what is left under the menu bar (landscape is short), and it scrolls.
            val topPx = (menuBarBottom - contentTop).coerceAtLeast(0)   // overlay coordinates: the root box sits below the status bar
            val fitDp = (((constraints.maxHeight - topPx) / density).toInt() - 6).coerceAtLeast(120)
            Box(Modifier.fillMaxSize().clickable(interactionSource = androidx.compose.runtime.remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) { openMenu = null })
            Column(
                Modifier.align(Alignment.TopStart).offset { androidx.compose.ui.unit.IntOffset((menuX[g] ?: 0).coerceIn(0, maxX), topPx) }
                    .width(panelWdp.dp).heightIn(max = minOf(360, fitDp).dp).background(Pal.raised).border(1.dp, Pal.line).verticalScroll(rememberScrollState())
                    // THE DROPDOWN'S OWN BOX, in root coordinates, so a row can assert where it landed instead of judging
                    // a screenshot: the group, the anchor x it was offset from, the offset actually used, the top under the
                    // menu bar, the width and the capped height. Written on a change only - a line per recomposition would
                    // bury the crash check - and at W, the level menu-row already reports at.
                    .onGloballyPositioned { co ->
                        val box = co.boundsInRoot()
                        val msg = "menu-box group=$g anchorX=${menuX[g] ?: 0} x=${box.left.toInt()} y=${box.top.toInt()}" +
                            " w=${box.width.toInt()} h=${box.height.toInt()} panelW=$panelWdp cap=${minOf(360, fitDp)} topPx=$topPx" +
                            // contentBottom is the bottom edge of the content box in root coordinates, so a row can say
                            // "the panel ends above the nav bar" from the line itself instead of taking the window height
                            // from the dump root and subtracting - the frame arithmetic these lines exist to remove.
                            " contentBottom=$contentBottom"
                        if (msg != lastMenuBoxLog) {
                            lastMenuBoxLog = msg
                            android.util.Log.w("KeyPort", msg)
                        }
                    },
            ) {
                for ((mi, c) in menuItems(g).withIndex()) {
                    val bring = androidx.compose.runtime.remember { androidx.compose.foundation.relocation.BringIntoViewRequester() }
                    androidx.compose.runtime.LaunchedEffect(menuSel, g) { if (mi == menuSel) bring.bringIntoView() }
                    Row(
                        Modifier.fillMaxWidth().bringIntoViewRequester(bring).background(if (mi == menuSel) Pal.sel else Color.Transparent).clickable { openMenu = null; c.run() }.padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(c.name.substringAfter(": "), Modifier.weight(1f), color = Pal.text, fontSize = 13.sp, maxLines = 1)
                        if (c.keys.isNotEmpty()) Text(c.keys, color = Pal.dim, fontSize = 11.sp, maxLines = 1)
                    }
                }
            }
        }
    }

    // ----- GUI settings screen (menu: Settings > Open Settings) -----

    @androidx.compose.runtime.Composable
    private fun SettingsSection(title: String) {
        Text(title, color = Pal.dim, fontSize = 11.sp, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp))
    }

    @androidx.compose.runtime.Composable
    private fun SettingsStepper(label: String, value: String, onStep: (Int) -> Unit) {
        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, color = Pal.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
            KpIconButton(KpIcons.REMOVE, 18.dp, "Decrease", Modifier) { onStep(-1) }
            Text(value, color = Pal.hi, fontSize = 13.sp, modifier = Modifier.padding(horizontal = 12.dp))
            KpIconButton(KpIcons.ADD, 18.dp, "Increase", Modifier) { onStep(1) }
        }
    }

    @androidx.compose.runtime.Composable
    private fun SettingsToggle(label: String, on: Boolean, onTap: () -> Unit) {
        Row(Modifier.fillMaxWidth().clickable { onTap() }.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, color = Pal.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
            Text(if (on) "ON" else "OFF", color = if (on) Color(0xFF6A8759) else Pal.dim, fontSize = 12.sp,
                modifier = Modifier.background(Pal.line, androidx.compose.foundation.shape.RoundedCornerShape(4.dp)).padding(horizontal = 10.dp, vertical = 3.dp))
        }
    }

    @androidx.compose.runtime.Composable
    private fun SettingsScreen() {
        // Full screen page: a theme change repaints the whole app (Pal), and Esc or the close button returns to the editor.
        androidx.compose.runtime.DisposableEffect(Unit) {
            // The soft keyboard would leave the panel a sliver of the screen; hide it while the panel is up
            // and bring it back on close if it was up, so a keyboard-first user is not forced to tap the editor.
            // App-observed state only: the palette's bridge raises the IME on the way here, so a rootWindowInsets
            // snapshot reads up (full height) even when the user had put the keyboard down (runs 47211310757, 47214449983).
            val imeWasUp = keyboardUp
            android.util.Log.d("KeyPort", "settings-ime keyboardUp=$keyboardUp bridgeIme=$bridgeIme imeShown=$imeShown imeWasUp=$imeWasUp focus=$focus palReturn=$palReturn")
            val prevFocus = focus   // the terminal may own focus with the IME up: restore it there, not into the file (QA pre-review)
            // THE PAGE OWNS THE KEYBOARD WHILE IT IS UP. It used to leave the editor holding Android focus behind it, so
            // the app reported edFocus=true and dropped the keys - a state that lies to every reader of it, including the
            // row that was meant to catch this. The focus is handed back by restoreFocusAfterSettings on close.
            editor?.clearFocus()
            androidx.core.view.WindowInsetsControllerCompat(window, window.decorView).hide(androidx.core.view.WindowInsetsCompat.Type.ime())
            keyboardUp = false
            onDispose {
                settingsLeftPx = Int.MAX_VALUE
                if (imeWasUp) {
                    restoreShowPending = true
                    window.decorView.postDelayed({ restoreShowPending = false }, 1000)
                }
                restoreFocusAfterSettings(prevFocus, imeWasUp)
                // A CALLER THAT HAS TO TAKE THE KEYBOARD AFTER THE RESTORE, NOT IN THE SAME CALL. Ctrl+J with this panel
                // open closes it and then wants the terminal; claiming it in the chord's own call races the restore's
                // posted requestFocus, which the handler runs later. The hook runs once, here, when the restore is done.
                runAfterSettingsRestore()
            }
        }
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxSize()) {
            val land = maxWidth > maxHeight
            Box(Modifier.fillMaxSize().clickable(interactionSource = androidx.compose.runtime.remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) { closeSettings() })
            Column(
                Modifier.fillMaxSize()
                    .background(Pal.raised).border(1.dp, Pal.line).verticalScroll(rememberScrollState()).padding(horizontal = 14.dp, vertical = 8.dp),
            ) {
                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Settings", color = Pal.hi, fontSize = 15.sp, modifier = Modifier.weight(1f))
                    KpIconButton(KpIcons.CLOSE, 18.dp, "Close settings", Modifier) { closeSettings() }
                }
                SettingsSection("Appearance")
                Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) {
                    Text("Theme", color = Pal.text, fontSize = 13.sp, modifier = Modifier.padding(end = 10.dp))
                    for (t in Syntax.themes) {
                        Text(t, color = if (t == themeName) Pal.hi else Pal.dim, fontSize = 12.sp,
                            modifier = Modifier.padding(end = 6.dp).background(if (t == themeName) Pal.sel else Pal.line, androidx.compose.foundation.shape.RoundedCornerShape(4.dp)).clickable { changeSettings { it.copy(theme = t) } }.padding(horizontal = 8.dp, vertical = 3.dp))
                    }
                }
                SettingsSection("Editor")
                SettingsStepper("Font size", "${fontSize.toInt()}") { d -> changeSettings { it.copy(fontSize = it.fontSize + d) } }
                SettingsStepper("Tab size", "$tabSize") { d -> changeSettings { it.copy(tabSize = it.tabSize + d) } }
                SettingsToggle("Insert spaces (off = Tab character)", insertSpacesUi) { changeSettings { it.copy(insertSpaces = !it.insertSpaces) } }
                SettingsToggle("Word wrap", wrap) { changeSettings { it.copy(wordWrap = !it.wordWrap) } }
                SettingsToggle("Show Welcome on launch", showWelcomeOn) { changeSettings { it.copy(showWelcome = !it.showWelcome) } }
                SettingsSection("Files")
                SettingsToggle("Auto save (on focus loss)", autosave) { changeSettings { it.copy(autosave = if (it.autosave == AutosaveMode.OFF) AutosaveMode.ON_FOCUS_CHANGE else AutosaveMode.OFF) } }
                SettingsToggle("Format Python on save", formatOnSave) { changeSettings { it.copy(formatOnSave = !it.formatOnSave) } }
                SettingsSection("Second-phone link")
                Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) {
                    Text("New device access", color = Pal.text, fontSize = 13.sp, modifier = Modifier.padding(end = 10.dp))
                    for (opt in listOf("terminal" to "Terminal", "full" to "Project (same screen as host)")) {
                        Text(opt.second, color = if (linkAccessDefault == opt.first) Pal.hi else Pal.dim, fontSize = 12.sp,
                            modifier = Modifier.padding(end = 6.dp).background(if (linkAccessDefault == opt.first) Pal.sel else Pal.line, androidx.compose.foundation.shape.RoundedCornerShape(4.dp)).clickable { changeSettings { it.copy(linkAccess = opt.first) } }.padding(horizontal = 8.dp, vertical = 3.dp))
                    }
                }
                Text("Connections: same Wi-Fi network or a USB cable. Remote server: coming with the KeyPort server (end-to-end encrypted - the server never sees your data).",
                    color = Pal.dim, fontSize = 11.sp, modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp))
                SettingsSection("Shortcuts")
                Row(Modifier.fillMaxWidth().clickable { showSettingsUi = false; openKeybindings() }.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Keyboard shortcuts (keybindings.json)", color = Pal.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Text("Ctrl+K Ctrl+S", color = Pal.dim, fontSize = 11.sp)
                }
                Row(Modifier.fillMaxWidth().clickable { showSettingsUi = false; openSettings() }.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Edit settings.json directly", color = Pal.text, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Text("Ctrl+,", color = Pal.dim, fontSize = 11.sp)
                }
            }
        }
    }

    private val terms = androidx.compose.runtime.mutableStateListOf<TerminalPane>()
    private var termIdx by mutableStateOf(0)
    private val term: TerminalPane? get() = terms.getOrNull(termIdx)
    private val vault by lazy { SshVault(this) }

    private val prefs by lazy { getSharedPreferences("keyport", Context.MODE_PRIVATE) }

    /** True while the file picker is on screen: the same one-at-a-time rule the folder picker takes below. */
    private var filePickerOpen = false

    /**
     * ONE FILE PICKER AT A TIME, for the reason the folder picker has the same guard: a held Ctrl+O delivers its repeats
     * before the picker's window takes focus, so more than one launch could be queued behind the first. Like the folder
     * guard this is closed by inspection and not by a repro. The flag clears in the result callback, which always fires -
     * an empty list when the picker is cancelled - so a cancelled pick never locks the command out.
     */
    private fun launchFilePicker() {
        if (filePickerOpen) {
            android.util.Log.i("KeyPort", "file.picker ignored, one is already open")
            return
        }
        filePickerOpen = true
        android.util.Log.i("KeyPort", "file.picker launched")
        runCatching { openLauncher.launch(arrayOf("*/*")) }.onFailure { e ->
            filePickerOpen = false
            android.util.Log.i("KeyPort", "file.picker failed to launch: ${e.message}")
            say("file.nopicker", "The file picker could not open")
        }
    }

    private val openLauncher =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            filePickerOpen = false
            // WHAT CAME BACK, AND HOW MANY. The launch line said the picker opened and nothing said it returned, so a row
            // that saw the picker on screen and no document afterwards could not tell a cancel from a pick that never
            // reached the app - TERM-RUN-LOCAL read that absence as "the app never logs the picker" for two days. The
            // three outcomes are named, because "no line at all" and "a line saying cancel" are different facts.
            android.util.Log.i("KeyPort", "file.picker return result=" + when {
                uris.isEmpty() -> "cancel"
                else -> "path:" + uris.joinToString(",") { displayName(it) }
            } + " count=${uris.size}")
            uris.forEach { openUri(it) }
        }

    /**
     * True from the moment a folder picker is launched until its result comes back - which is later than it looks, because
     * the system asks a second time ("Allow KeyPort to access files in ...?") after USE THIS FOLDER.
     */
    private var folderPickerOpen = false

    /**
     * ONE PICKER AT A TIME. Nothing recorded that a picker was already open: a held Ctrl+Shift+O delivers its key repeats
     * before the picker's own window takes focus, so more than one launch could be queued behind the first, and the user
     * would come back from USE THIS FOLDER and ALLOW to another picker with the folder already granted.
     *
     * Closed by inspection, not by a repro: no run has delivered two launches to the app. The two-window reading that
     * first suggested it was withdrawn as leftovers from an earlier session, and a second chord usually reaches the picker
     * rather than the app because the picker takes focus - so the mechanism is real in the code and unproven on the
     * runner, and this comment says which it is.
     *
     * The flag clears in the result callback, which always fires - with a null uri when the picker is cancelled - so a
     * cancelled pick never locks the command out. It is not saved across recreation: a rotation while the picker is open
     * can still allow a second launch, which is a smaller hole than the key repeat and needs its own row.
     */
    private fun launchFolderPicker(initial: Uri?, failure: String = "The folder picker could not open") {
        if (folderPickerOpen) {
            android.util.Log.i("KeyPort", "folder.picker ignored, one is already open")
            return
        }
        folderPickerOpen = true
        android.util.Log.i("KeyPort", "folder.picker launched initial=$initial")
        runCatching { folderLauncher.launch(initial) }.onFailure { e ->
            folderPickerOpen = false
            android.util.Log.i("KeyPort", "folder.picker failed to launch: ${e.message}")
            say("folder.nopicker", failure)
        }
    }

    private val folderLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            folderPickerOpen = false
            // The ALLOW dialog belongs only to this flow, so a row needs to see the picker return before it can tell a
            // refused grant from a cancel. The path is the folder the user chose, not the tree it sits in.
            android.util.Log.i("KeyPort", "folder.picker return result=" + (uri?.let { "path:" + (it.lastPathSegment ?: it.toString()) } ?: "cancel"))
            if (uri != null) openFolder(uri, remember = true)
        }

    /** True while the save-as picker is on screen: the same one-at-a-time rule the open pickers take. */
    private var savePickerOpen = false

    /**
     * ONE SAVE-AS PICKER AT A TIME, for the reason the two open pickers have it: a held Ctrl+Shift+S delivers its repeats
     * before the CreateDocument window takes focus, so a second one could be queued behind the first.
     */
    private fun launchSavePicker(name: String) {
        if (savePickerOpen) {
            android.util.Log.i("KeyPort", "save.picker ignored, one is already open")
            return
        }
        savePickerOpen = true
        android.util.Log.i("KeyPort", "save.picker launched")
        runCatching { saveAsLauncher.launch(name) }.onFailure { e ->
            savePickerOpen = false
            android.util.Log.i("KeyPort", "save.picker failed to launch: ${e.message}")
            say("file.nosavepicker", "The save dialog could not open")
        }
    }

    private val saveAsLauncher =
        registerForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri ->
            savePickerOpen = false
            val doc = docs.getOrNull(active)
            if (uri != null && doc != null) {
                doc.uri = uri
                doc.name = displayName(uri)
                doc.remote = null
                doc.noWrite = false
                // Save As writes a different file. The bytes of the file the tab came from are not this target's
                // baseline: keeping them would compare one file's contents against another's and refuse the save.
                doc.contentHash = null; doc.contentSize = 0
                writeNewTarget(doc)
            }
        }

    /** Opens a file handed over by another app (Open with KeyPort). */
    private val viewQueue = ViewIntentQueue()
    private fun handleViewIntent(i: Intent?) {
        if (i == null || (i.action != Intent.ACTION_VIEW && i.action != Intent.ACTION_EDIT)) return
        val u = i.data ?: return
        android.util.Log.i("KeyPort", "view-intent data=$u flags=0x${Integer.toHexString(i.flags)} readGrant=${checkCallingOrSelfUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION) == android.content.pm.PackageManager.PERMISSION_GRANTED}")
        i.action = null
        // Held until session restore finished, so restore cannot override the opened tab.
        viewQueue.offer(u.toString())?.let { openUri(Uri.parse(it)) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleViewIntent(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A ROTATION WHILE A PICKER IS OPEN USED TO CLEAR THE GUARD, so the next Ctrl+O or Ctrl+Shift+O launched a second
        // picker on top of the one already in front. The flags are carried through recreation; the result callback clears
        // them either way, and a process death resets them with everything else.
        folderPickerOpen = savedInstanceState?.getBoolean("keyport.folderPickerOpen", false) ?: false
        filePickerOpen = savedInstanceState?.getBoolean("keyport.filePickerOpen", false) ?: false
        savePickerOpen = savedInstanceState?.getBoolean("keyport.savePickerOpen", false) ?: false
        if (folderPickerOpen || filePickerOpen) {
            android.util.Log.i("KeyPort", "picker.flags restored folder=$folderPickerOpen file=$filePickerOpen")
        }
        // A restored true is a promise this instance cannot keep by itself: see restoredPickerFlags.
        restoredPickerFlags = folderPickerOpen || filePickerOpen || savePickerOpen
        // Says once that this build writes the structured line at all. Without it a row that sees no op= line
        // cannot tell "the action never ran" from "this build has no instrumentation", and those are different
        // answers: the first is a product finding, the second is a stale APK.
        if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, "channel=ready")
        // Says once that this build writes the per-key line for every key. Without it a row that sees no line for a key
        // cannot tell "the key never arrived" from "this build only logs the DPAD pair", and those are different answers:
        // the first is a product finding, the second is a stale APK.
        android.util.Log.i("KeyPort", "key-log=all")
        // One focus owner: Android view focus follows `focus`, and tapping a pane moves `focus` to it.
        FocusSync.install(window.decorView, { focus == Focus.EDITOR || focus == Focus.TERMINAL }) { t -> focus = if (t) Focus.TERMINAL else Focus.EDITOR }
        // THE MODE, WITH THE OLD BOOLEAN AS THE FALLBACK. A phone that ran a build before this one has "autosave" true
        // and no mode stored, and that build's only autosave was the one on leaving the foreground: reading it as
        // ON_FOCUS_CHANGE is what it did, not a guess about what the user meant.
        autosaveMode = AutosaveMode.parse(prefs.getString("autosaveMode", null))
            ?: if (prefs.getBoolean("autosave", false)) AutosaveMode.ON_FOCUS_CHANGE else AutosaveMode.OFF
        autosaveDelayMs = prefs.getInt("autosaveDelayMs", 1000)
        autosaveRemote = prefs.getBoolean("autosaveRemote", false)
        formatOnSave = prefs.getBoolean("formatOnSave", false)
        // THE EDIT HOOK IS INSTALLED HERE, ONCE. Every insert and delete in every tab reports through it, and the timer
        // is armed only when the mode wants one, so a build with autosave off pays one null check per keystroke.
        Doc.onEdited = { d -> autoSaveSoon(d) }
        tabSize = prefs.getInt("tab", 4)
        IndentStyle.tabSize = tabSize; IndentStyle.insertSpaces = prefs.getBoolean("insertSpaces", true); insertSpacesUi = IndentStyle.insertSpaces
        fontSize = prefs.getFloat("font", 14f)
        wrap = prefs.getBoolean("wrap", false)
        lineNumbersOn = prefs.getBoolean("lineNumbers", true)
        lineSpacing = prefs.getFloat("lineSpacing", 1.0f)
        themeName = prefs.getString("theme", "darcula") ?: "darcula"
        Pal.name = themeName
        showWelcomeOn = prefs.getBoolean("showWelcome", true)
        renamePreviewOn = prefs.getBoolean("renamePreview", false)
        linkAccessDefault = prefs.getString("linkAccess", "terminal") ?: "terminal"
        Syntax.log = { android.util.Log.i("KeyPort", it) }
        FuzzySearch.log = { android.util.Log.i("KeyPort", it) }
        // THE GRAMMARS LOAD OFF THIS THREAD (Syntax.init), so a document opened before they register is drawn plain.
        // This is where it gets its language back: the callback runs on the main thread once both indexes are in.
        // IT ATTACHES TO THE BUFFER ON SCREEN, NOT TO THE ONE THAT EXISTED AT FIRST FRAME. The user may have typed,
        // switched tabs or opened another file during the window, so the doc is read from the editor's own tag when
        // the re-apply actually runs (inside the post, not before it), and three states are decided there:
        //   (a) the document was CLOSED while the grammars loaded: closeActive sets editor?.tag = null (:4987) and the
        //       pane update clears it for a doc-less editor (:1654-1656), so `as? Doc` is null and nothing is applied
        //       to a tab that no longer exists;
        //   (b) the active pane was SWITCHED to another document: the pane update assigns ed.tag = doc on every change
        //       (:1660-1662), so the tag read here is the newly active doc and that is what takes the language;
        //   (c) the same file was REOPENED in a new tab: a reopen builds a new Doc, the tag moves to it (:1662), and
        //       the identity check below re-reads the tag rather than a captured doc, so the new tab is coloured and
        //       the closed one is never touched.
        // THE MEMBERSHIP CHECK IS THE GUARD FOR ALL THREE. A tag can survive a split-pane close until the pane update
        // runs, and a doc that is no longer in `docs` must not receive a language: it has no tab, so nothing could
        // ever re-apply to it and sora would be left holding an analyze manager for a dead document.
        Syntax.onReady = {
            val eds = listOfNotNull(ed1, ed2)
            eds.forEach { ed ->
                ed.post {
                    val d = ed.tag as? Doc ?: return@post
                    if (!ed.isAttachedToWindow) return@post
                    if (d !in docs) return@post
                    runCatching { ed.setEditorLanguage(editorLanguage(d)) }
                }
            }
            // Counted after the re-apply posts above have run (same main looper, FIFO), so the line names how many
            // editors actually took their language back rather than how many were queued.
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                android.util.Log.i("KeyPort", "syntax: grammars ready, language re-applied to ${eds.count { it.tag is Doc && it.isAttachedToWindow }} editor(s)")
            }
        }
        Syntax.init(this, themeName)
        PythonRuntime.start(this)
        Thread {
            // Wait for the interpreter, then hand it to the linter.
            var n = 0
            while (!com.chaquo.python.Python.isStarted() && n++ < 100) Thread.sleep(200)
            if (com.chaquo.python.Python.isStarted()) Diagnostics.pythonRunner = Diagnostics.chaquopyRunner()
        }.start()
        applyOrientationBars()
        androidx.core.view.ViewCompat.setOnApplyWindowInsetsListener(window.decorView) { v, insets ->
            val up = insets.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime())
            if (up != imeShown) { imeShown = up; android.util.Log.d("KeyPort", "settings-ime dispatch imeShown=$up") }
            // The keyboard's top edge in window pixels: the editor knows its caret row, only the app knows where the
            // keyboard starts, and the popup's placement line reports both so a row can compare them. -1 when down.
            // Screen px, the same frame as the editor's own getLocationOnScreen readings: the decor's screen y plus its
            // height minus the keyboard's inset. v.height - inset alone is a window coordinate, and mixing the two frames
            // on one line is a defect waiting for the next decor to expose it.
            val screenLoc = IntArray(2)
            v.getLocationOnScreen(screenLoc)
            PopupFacts.imeTopPx = if (up) screenLoc[1] + v.height - insets.getInsets(androidx.core.view.WindowInsetsCompat.Type.ime()).bottom else -1
            androidx.core.view.ViewCompat.onApplyWindowInsets(v, insets)
        }
        androidx.core.view.ViewCompat.setWindowInsetsAnimationCallback(window.decorView, object : androidx.core.view.WindowInsetsAnimationCompat.Callback(androidx.core.view.WindowInsetsAnimationCompat.Callback.DISPATCH_MODE_CONTINUE_ON_SUBTREE) {
            override fun onProgress(insets: androidx.core.view.WindowInsetsCompat, runningAnimations: MutableList<androidx.core.view.WindowInsetsAnimationCompat>): androidx.core.view.WindowInsetsCompat = insets
            override fun onEnd(animation: androidx.core.view.WindowInsetsAnimationCompat) {
                if (animation.typeMask and androidx.core.view.WindowInsetsCompat.Type.ime() != 0) {
                    val up = androidx.core.view.ViewCompat.getRootWindowInsets(window.decorView)?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == true
                    if (up) {
                        if (bridgeIme) android.util.Log.d("KeyPort", "settings-ime animation-end show suppressed (bridge-owned)")
                        else { restoreShowPending = false; if (!keyboardUp) { keyboardUp = true; android.util.Log.d("KeyPort", "settings-ime animation-end keyboardUp=true") } }
                    } else if (restoreShowPending) {
                        android.util.Log.d("KeyPort", "settings-ime animation-end hide ignored (restore show pending)")
                    } else {
                        if (keyboardUp || bridgeIme) android.util.Log.d("KeyPort", "settings-ime animation-end keyboardUp=false")
                        keyboardUp = false; bridgeIme = false
                    }
                }
                super.onEnd(animation)
            }
        })
        restoreSession()
        prefs.getString("tree", null)?.let { runCatching { openFolder(Uri.parse(it), remember = false) } }
        // THE CHOSEN ROOT IS RESTORED WITH THE FOLDER, not instead of it: the tree URI carries the grant, the root docId
        // only says which folder inside it the project was. A root that no longer exists leaves the workspace empty rather
        // than opening something else, and the tree says so with its own list error.
        prefs.getString("tree_root", null)?.let { r ->
            workspace?.let { ws -> if (r != ws.rootDocId) runCatching { Workspace(this, ws.treeUri, r).also { it.openProject(); workspace = it } } }
        }

        setContent {
            MaterialTheme(colorScheme = darkColorScheme()) {
                val bg = Pal.bg
                val shortH = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp < 480
                val cfg = androidx.compose.ui.platform.LocalConfiguration.current
                val squeezed = Squeeze.squeezed(imeShown, focus == Focus.TERMINAL, cfg.screenHeightDp, cfg.screenWidthDp)
                // Landscape hides the status bar; padding for it would leave an empty strip at the top.
                val landscapeTop = cfg.screenWidthDp > cfg.screenHeightDp
                // The terminal replaces the editor column, so the editor tab strip and the rail step aside for it.
                val showTerm = termOpen && !squeezed
                // THE TERMINAL IS A BAND IN LANDSCAPE, NOT A REPLACEMENT. Band by default, because a keyboard-first IDE
                // whose terminal and editor can never share the screen cannot drive a debugger; `termFull` gives the
                // terminal the whole column back for the cases that need it. 0 means no room for both, and then the old
                // behaviour stands rather than a layout that eats the editor.
                // A STACKED EDITOR SPLIT HALVES WHAT THE EDITOR GETS, so the band's floor is per pane: with the split
                // stacked (narrow landscape) the editor is two rows of panes and each needs its own room. A side-by-side
                // split keeps one row, so it is one.
                val stackedSplit = splitActive() && cfg.screenWidthDp < 600
                // THE BAND IS MEASURED AGAINST THE ROOM THE COLUMN ACTUALLY HAS, NOT THE WINDOW. LocalConfiguration reports
                // the window, which does not change when the IME takes a third of it - and with the focus in the terminal
                // Squeeze.squeezed is false, so the band would keep its full height while the editor above it lost the
                // IME's share. contentTop/contentBottom are the root box's own edges, which already carry imePadding, so
                // the same floors are applied to the space the user can actually see: with no room left the band returns
                // 0 and the terminal takes the column, which is the pre-band behaviour rather than a starved editor.
                val density = androidx.compose.ui.platform.LocalDensity.current.density
                // THE ROOT BOX CAN BE TALLER THAN THE WINDOW, SO THE WINDOW IS THE CEILING. Measured on device: a 363dp
                // landscape window gave band=154 where the rule says 145, which is 40% of 385 - the root box's own height,
                // 22dp more than the window, because it is measured with the padding the window does not include. The room
                // the column has is the smaller of the two: the box when the IME has taken its share (the box is smaller
                // then), the window when it has not (the box is bigger by the system bars).
                val boxDp = if (contentBottom - contentTop > 0) ((contentBottom - contentTop) / density).toInt() else cfg.screenHeightDp
                val availDp = minOf(boxDp, cfg.screenHeightDp)
                val bandDp = if (landscapeTop && showTerm && !squeezed && !termFull)
                    TermBand.height(availDp, if (stackedSplit) 2 else 1) else 0
                val band = bandDp > 0
                androidx.compose.runtime.SideEffect { termBandDp = bandDp }
                // The status line is drawn only if (!showTerm && !squeezed), so with a terminal open - or the window
                // squeezed - this is the only thing that can carry a message. termNotice outlives keystrokes; statusMsg
                // does not, and it is still what everything else writes.
                val notice = termNotice.ifEmpty { statusMsg }
                Box(Modifier.fillMaxSize().background(bg).then(if (landscapeTop) Modifier.displayCutoutPadding() else Modifier.statusBarsPadding()).navigationBarsPadding().imePadding()
                    .onGloballyPositioned { contentTop = it.positionInRoot().y.toInt(); contentBottom = it.positionInRoot().y.toInt() + it.size.height }) {
                    Row(Modifier.fillMaxSize()) {
                        val ws = workspace
                        val sidePanelBody: @androidx.compose.runtime.Composable () -> Unit = {
                            when (sidePanel) {
                                SidePanel.EXPLORER -> if (showRemoteTree && remoteTree != null) RemoteSidebar(remoteTree!!) else Sidebar(ws)
                                SidePanel.SEARCH -> SearchPanel()
                                SidePanel.GIT -> GitPanel()
                                SidePanel.RUN -> RunPanel()
                                SidePanel.DEVICES -> DevicesPanel()
                            }
                        }
                        val overlaySide = cfg.screenWidthDp < 600
                        // One chrome row only when the window is short AND wide enough to hold the menu groups
                        // beside the tab strip. A portrait split-screen window is short too (its height is under
                        // 480dp and under its width), and there the single row clipped the menu groups mid-word.
                        val oneRow = Squeeze.chromeRows(shortH, landscapeTop, cfg.screenWidthDp) == 1
                        // The icon rail always stays; when the sidebar is closed it shrinks to a narrow icons-only strip.
                        ActivityBar(!sidebar)
                        if (sidebar && !overlaySide) sidePanelBody()
                        Column(Modifier.weight(1f)) {
                            // With the terminal open on a short screen the editor tabs would push the terminal
                            // down for no gain (a tab tap cannot show a document while the terminal fills the
                            // column), so the strip only draws for the editor.
                            if (!(squeezed && (focus == Focus.FIND || focus == Focus.GOTO))) { if (oneRow) {
                                // One chrome row in short landscape: menu groups on the left, file tabs fill the rest.
                                // Menus, tabs, tab close buttons and every on-screen exit stay; only the second row goes.
                                MenuBar(LspFreshness.label(problemsFor(docs.getOrNull(active)).size, lspBarBehind(docs.getOrNull(active))).ifEmpty { null }, if (showTerm && !band) null else ({ TabBar() }))
                                androidx.compose.runtime.SideEffect { tabBarBottom = 0 }
                            } else {
                                MenuBar(if (squeezed) docs.getOrNull(active)?.let { d -> val probs = problemsFor(d); val behind = lspBarBehind(d); (if (d.isWelcome && (d.dirty || d.content.isNotEmpty())) "untitled.txt" else d.name) + (if (d.dirty) " \u25CF" else "") + (if (probs.isNotEmpty() || behind) "  " + LspFreshness.label(probs.size, behind) else "") } else null)
                                if (!(showTerm && shortH && !band) && !squeezed) Box(Modifier.onGloballyPositioned { tabBarBottom = it.positionInRoot().y.toInt() + it.size.height }) { TabBar() } else androidx.compose.runtime.SideEffect { tabBarBottom = 0 }
                            } }
                            val doc = docs.getOrNull(active)
                            val splitOn = splitActive()
                            val fr = focusRight && splitOn
                            val leftDoc = if (fr) otherDoc else doc
                            val rightDoc = if (fr) doc else otherDoc
                            val wide = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp >= 600
                            // One line per layout decision, so a QA row can assert the geometry from the app's own
                            // numbers instead of judging a screenshot by eye: w/h in dp, whether the window is short or
                            // landscape, whether the IME squeezes the editor, whether the sidebar is closed, docked
                            // beside the editor or floating over it, the panel width, the split direction, and how many
                            // chrome rows the menu and tab strip take.
                            val layoutPanel = (cfg.screenWidthDp * 0.28f).coerceIn(160f, 360f).toInt()
                            val layoutSide = if (!sidebar) "closed" else if (overlaySide) "float" else "dock"
                            val layoutSplit = if (!splitOn) "none" else if (wide) "side" else "stack"
                            val layoutChrome = if (oneRow) 1 else 2
                            androidx.compose.runtime.LaunchedEffect(cfg.screenWidthDp, cfg.screenHeightDp, layoutSide, sidePanel, layoutSplit, showTerm, bandDp, termFull, squeezed, layoutChrome) {
                                android.util.Log.w("KeyPort", "layout w=${cfg.screenWidthDp} h=${cfg.screenHeightDp} land=${if (landscapeTop) 1 else 0} short=${if (shortH) 1 else 0} squeeze=${if (squeezed) 1 else 0} side=$layoutSide panel=$layoutPanel split=$layoutSplit term=${if (showTerm) 1 else 0} band=$bandDp full=${if (termFull) 1 else 0} chrome=$layoutChrome rail=46")
                            }
                            // THE EDITOR IS COMPOSED WHENEVER IT HAS ROOM: with no terminal, and with the band, which
                            // is the whole point of the band.
                            if (!showTerm || band) {
                            if (!splitOn) {
                                PaneWithWelcome(Modifier.weight(1f).fillMaxWidth(), true, doc, false)
                            } else if (wide) {
                                Row(Modifier.weight(1f).fillMaxWidth()) {
                                    PaneWithWelcome(Modifier.weight(1f).fillMaxHeight(), true, leftDoc, !fr)
                                    PaneWithWelcome(Modifier.weight(1f).fillMaxHeight(), false, rightDoc, fr)
                                }
                            } else {
                                Column(Modifier.weight(1f).fillMaxWidth()) {
                                    PaneWithWelcome(Modifier.weight(1f).fillMaxWidth(), true, leftDoc, !fr)
                                    PaneWithWelcome(Modifier.weight(1f).fillMaxWidth(), false, rightDoc, fr)
                                }
                            }
                            }
                            if (showTerm) {
                                if (terms.isEmpty()) terms.add(newPane())
                                val cur = terms[termIdx.coerceIn(0, terms.size - 1)]
                                // In a band the terminal gets a fixed height at the bottom of the column and the editor
                                // keeps weight(1f); with no band it still takes the whole column.
                                Column(Modifier.fillMaxWidth().then(if (band) Modifier.height(bandDp.dp) else Modifier).onGloballyPositioned { termChromeBottom = it.positionInRoot().y.toInt() + it.size.height }) {
                                Row(
                                    Modifier.fillMaxWidth().semantics(mergeDescendants = false) { if (focus == Focus.TERMINAL) stateDescription = "focused" }.background(if (focus == Focus.TERMINAL) Pal.sel else Pal.panel).padding(horizontal = 8.dp, vertical = 2.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text = "Terminal ${termIdx + 1}/${terms.size}  ${cur.title}",
                                        color = if (focus == Focus.TERMINAL) Pal.hi else Pal.dim, fontSize = 11.sp, maxLines = 1, fontFamily = FontFamily.Monospace,
                                        modifier = Modifier.weight(1f),
                                    )
                                    KpIconButton(KpIcons.ADD, 16.dp, "New terminal", Modifier) { newTerminal() }
                                    KpIconButton(KpIcons.EXPAND_MORE, 16.dp, "Hide terminal panel", Modifier.padding(horizontal = 4.dp)) { togglePanel() }
                                    KpIconButton(KpIcons.CLOSE, 16.dp, "Close terminal", Modifier) { closeTerminal() }
                                }
                                // THE STATUS MESSAGE HAS NO RENDERER WHILE THE TERMINAL IS OPEN, and the one notice that is about
                                // the terminal is said exactly then: "Terminal restarted in /X" is spoken by the root switch when a
                                // terminal is already open, and the status line below is drawn only if
                                // (!showTerm && !squeezed) - so the sentence never reached the screen (TERM-EXPLICIT, run 49135269894,
                                // where the dump did not carry it and only the app's own log line did). It is drawn here instead, in
                                // the pane the user is looking at. This notice is the one message that is not a status message:
                                // it survives the keystrokes that clear statusMsg (termNotice), because the next key is a key in
                                // the terminal the sentence is about - so a row may dump it after the user has typed. The status
                                // line below draws in every state but this one, so the pane needs its own renderer only here.
                                if (notice.isNotEmpty()) Text(
                                    text = notice,
                                    color = Pal.text2, fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 2,
                                    modifier = Modifier.fillMaxWidth().background(Pal.panel)
                                        .padding(horizontal = 8.dp, vertical = 2.dp),
                                )
                                if (AllFilesAccess.bannerVisible(android.os.Build.VERSION.SDK_INT, allFilesOk, projectFsPath(), imeShown)) {
                                    AllFilesBanner(cfg.screenWidthDp, { maybeAskAllFiles(true) })
                                }
                                // THE BODY IS INSIDE THE BAND, NOT BESIDE IT. This AndroidView used to sit after the Column
                                // above closed, so the band's 145dp box held the header and nothing else while the terminal's
                                // body kept a weight(1f) of its own beside the editor's - two weighted siblings splitting what
                                // was left, and a 145dp void between them. Measured on 9e37471c in landscape: the editor was
                                // 438px with the terminal shut and 92px with it open, the terminal body also 92px, and the
                                // band box ended at exactly the y where the body began (214 + 254 = 468). Inside the Column the
                                // body's weight is satisfied by the band's height, so the band is the whole terminal and the
                                // editor keeps the column above it; with band false the Column has no height and the same
                                // structure gives the terminal the whole column, which is what it did before.
                                androidx.compose.runtime.key(cur) {
                                    AndroidView(
                                        modifier = Modifier.fillMaxWidth().weight(1f)
                                            .border(1.dp, if (focus == Focus.TERMINAL) Color(0xFF3574F0) else Color.Transparent),
                                        factory = { cur },
                                    )
                                }
                                }
                            }
                            androidx.compose.runtime.key("imebridge") {
                                AndroidView(modifier = androidx.compose.ui.Modifier.size(1.dp), factory = { ctx ->
                                    ImeBridge(ctx).also { b ->
                                        b.onText = { t -> imeText(t) }
                                        b.onDelete = { imeKey(KeyEvent.KEYCODE_DEL) }
                                        b.onEnter = { imeKey(KeyEvent.KEYCODE_ENTER) }
                                        imeBridge = b
                                    }
                                })
                            }
                            androidx.compose.runtime.LaunchedEffect(focus) {
                                syncImeFocus()
                                // The floating panel is a picker, not a pane: once the work moves to the editor or
                                // the terminal it gets out of the way instead of clipping them.
                                if (focus == Focus.EDITOR || focus == Focus.TERMINAL) closeOverlaySidebar()
                            }
                            if (focus == Focus.FIND) FindBar()
                            if (focus == Focus.GOTO) {
                                Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                                    Row(Modifier.weight(1f).padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = "Go to line: ",
                                            color = Pal.hi, fontSize = 13.sp, fontFamily = FontFamily.Monospace,
                                        )
                                        Text(
                                            text = gotoText,
                                            color = Pal.hi, fontSize = 13.sp, fontFamily = FontFamily.Monospace,
                                            modifier = Modifier.background(if (gotoSelected) Pal.sel else Color.Transparent),
                                        )
                                        Text(
                                            text = "\u2588   (Enter go)",
                                            color = Pal.hi, fontSize = 13.sp, fontFamily = FontFamily.Monospace,
                                        )
                                    }
                                    KpIconButton(KpIcons.CLOSE, 16.dp, "Close go to line", Modifier.padding(end = 4.dp)) { goFocus(Focus.EDITOR) }
                                }
                            }
                            if (sigText.isNotEmpty()) {
                                Text(
                                    text = sigText,
                                    color = Color(0xFFE8BF6A), fontSize = 12.sp, fontFamily = FontFamily.Monospace, maxLines = 2,
                                    modifier = Modifier.fillMaxWidth().background(Pal.panel).padding(horizontal = 8.dp, vertical = 4.dp),
                                )
                            }
                            if (hoverText.isNotEmpty()) {
                                Text(
                                    text = hoverText + "   (Esc closes)",
                                    color = Pal.hi, fontSize = 12.sp, fontFamily = FontFamily.Monospace,
                                    modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp),
                                )
                            }
                            // THE COMPACT LINE IS DRAWN IN THE STATE IT WAS WRITTEN FOR. The call below chooses
                            // StatusLine.compact when the window is short or squeezed, but the guard above it used to
                            // read (!showTerm && !squeezed), so the squeezed half could never be reached: the compact
                            // renderer has exactly one call site in the tree and the state it names was excluded by the
                            // line above it. With the keyboard up in landscape the status line was therefore not
                            // composed at all, which is why the landscape rows L2A, L2B and L6A had no status line to
                            // read (run 49789853360: "the status line was not on screen (top y=0)"). The guard now
                            // excludes only the terminal, which draws the pane and carries the message itself.
                            // A BAND KEEPS THE STATUS LINE, because the editor is the primary pane and a debugging
                            // session with no status line is worse than no terminal band.
                            if (!showTerm || band) Text(
                                text = if (shortH || squeezed) StatusLine.compact(Syntax.languageName(doc?.scope, doc?.name), cursorText, problemsFor(doc).size, doc?.remote != null, doc?.readOnly == true, doc?.enc?.let { EncodingTools.label(it) }, notice, trunc = doc?.statusNote,
                                    // THE SQUEEZED LINE CARRIES THE OUTLINE POSITION, ELIDED BY THE LABEL'S OWN CAP. compact has no
                                    // fit budget of its own (it appends and hopes), so nothing new is invented here: the same
                                    // Breadcrumb.label that fills the full line is asked for a shorter cap, and the deepest
                                    // section survives the cut.
                                    crumbs = Breadcrumb.label(crumbSyms, editor?.cursor?.leftLine ?: doc?.caretLine ?: 0, max = 28))
                                else StatusLine.text(Syntax.languageName(doc?.scope, doc?.name), cursorText, crumbs, problemsFor(doc).size, doc?.remote != null, doc?.readOnly == true, doc?.light == true, doc?.enc?.let { EncodingTools.label(it) }, themeName, message = notice, trunc = doc?.statusNote),
                                color = Pal.text2,
                                fontSize = 11.sp,
                                modifier = Modifier.fillMaxWidth().background(Pal.panel)
                                    .padding(horizontal = 8.dp, vertical = if (shortH || squeezed) 1.dp else 4.dp)
                                    .onGloballyPositioned { statusTop = it.positionInRoot().y.toInt() },
                                maxLines = 1,
                            )
                        }
                        // The status bar is not composed while the terminal fills the column, so the floating
                        // panel must not pad for the position it had before. It is composed in the squeezed
                        // window now, so that state keeps the position the line actually has.
                        if (showTerm && !band) androidx.compose.runtime.SideEffect { statusTop = 0 }
                    }
                    // On a phone the open section floats over the editor instead of squeezing it to a sliver.
                    // NOT WHILE THE WELCOME PANEL IS UP. The floating drawer's own tap catcher is fillMaxSize(), so it owns
                    // every point from 46dp to the right edge of the band and anything composed under it is untouchable:
                    // on 360dp the panel's "Don't show this again" sits entirely inside that rectangle, and 33 taps
                    // across it dismissed nothing while the drawer was open - the sidebar took them. The panel is the
                    // first screen a person sees, so nothing is composed above it while it is showing. The drawer is not
                    // lost: Ctrl+B, the menu and the command palette all still open it, and the panel itself now carries
                    // Ctrl+Shift+O. The palette has the same exposure and is recorded as its own item, because it closes
                    // by its own route and that has to be checked before its surface changes.
                    if (sidebar && cfg.screenWidthDp < 600 && !welcomePanelUp()) Box(
                        Modifier.fillMaxSize().padding(start = 46.dp)
                            .padding(top = with(androidx.compose.ui.platform.LocalDensity.current) {
                                // below the tab strip too, so the floating panel does not cover the tabs and their close buttons
                                DrawerTop.px(squeezed, menuBarBottom, tabBarBottom, termChromeBottom, showTerm && !band, contentTop).toDp()
                            })
                            .padding(bottom = with(androidx.compose.ui.platform.LocalDensity.current) {
                                if (statusTop <= contentTop) 0.dp else (contentBottom - statusTop).coerceAtLeast(0).toDp()
                            })
                            .pointerInput(Unit) { detectTapGestures { toggleSidebar() } },
                    ) {
                      Box(
                        Modifier.fillMaxHeight()
                            .pointerInput(Unit) { detectTapGestures { } },
                      ) {
                        when (sidePanel) {
                            SidePanel.EXPLORER -> if (showRemoteTree && remoteTree != null) RemoteSidebar(remoteTree!!) else Sidebar(workspace)
                            SidePanel.SEARCH -> SearchPanel()
                            SidePanel.GIT -> GitPanel()
                            SidePanel.RUN -> RunPanel()
                            SidePanel.DEVICES -> DevicesPanel()
                        }
                      }
                    }

                    preview?.let {
                        MdPreviewView.Preview(
                            it, previewCtl,
                            onClose = { closePreview() },
                            onOpenLink = { url -> openMarkdownLink(url) },
                            onToggle = { line, checked -> togglePreviewTask(line, checked) },
                            // THE PANE MOVED, SO THE CARET FOLLOWS IT. A line of -1 means this model has no line for the
                            // item at the top (a footnote body, or a document the parser has not finished), and then the
                            // caret stays where the reader left it rather than jumping to the top of the file.
                            onVisibleLine = { line ->
                                if (line >= 0 && !caretFromPreview) {
                                    caretFromPreview = true
                                    try { runCatching { editor?.setSelectionRegion(line, 0, line, 0) } } finally { caretFromPreview = false }
                                }
                            },
                        )
                    }
                    bigViewer?.let { BigViewer.Content(it) { bigViewer = null } }
                    diffView?.let { DiffView.Content(it) { diffView = null } }
                    if (openMenu != null) MenuDropdown()
                    if (showSettingsUi) SettingsScreen()
                    if (focus == Focus.PALETTE) Palette()
                }
            }
        }
    }

    /** True when the active tab is the Welcome panel - the one surface the floating drawer must not be composed over. */
    private fun welcomePanelUp(): Boolean {
        val d = docs.getOrNull(active) ?: return false
        return Welcome.shouldShow(d.uri == null && d.isWelcome, d.remote != null, d.isSettings || d.isKeys || d.isTasks || d.readOnly, d.dirty, d.content.length == 0)
    }

    /** An editor pane, with the Welcome content drawn over it when that pane's tab is a Welcome tab (each pane of a split decides for itself). */
    @androidx.compose.runtime.Composable
    private fun PaneWithWelcome(modifier: Modifier, primary: Boolean, doc: Doc?, focused: Boolean) {
        Box(modifier) {
            EditorPane(Modifier.fillMaxSize(), primary, doc, focused)
            if (doc != null && Welcome.shouldShow(doc.uri == null && doc.isWelcome, doc.remote != null, doc.isSettings || doc.isKeys || doc.isTasks || doc.readOnly, doc.dirty, doc.content.length == 0))
                WelcomePanel(recentNames(), Modifier.fillMaxSize(), onNever = { applySettings(settingsFromPrefs().copy(showWelcome = false)); persistSettingsFile(); closeWelcomeTabs(); toast("Welcome hidden. Settings > Show Welcome brings it back") }) { k -> runWelcomeShortcut(k) }
        }
    }

    @androidx.compose.runtime.Composable
    private fun EditorPane(modifier: Modifier, primary: Boolean, doc: Doc?, focused: Boolean) {
        androidx.compose.runtime.DisposableEffect(primary) {
            onDispose { }
        }
        AndroidView(
            onRelease = { ed -> if (ed === ed1) ed1 = null; if (ed === ed2) ed2 = null; ed.release() },
            modifier = modifier.border(1.dp, if (focused && focus != Focus.TERMINAL && (splitActive() || termOpen)) Color(0xFF3574F0) else Color.Transparent),
            factory = { ctx ->
                KpEditor(ctx).also { ed ->
        // The editor View's own label: what TalkBack announces when the caret lands in the buffer, and the
        // node tools/qa/ux2_rows.sh measures the editor bounds by. Set on the View, not the Compose
        // wrapper, because Sora's CodeEditor is a View subclass and the dump carries the View's own
        // attributes.
        //
        // THE LABEL DOES NOT STOP THE BUFFER BEING READ, and this comment used to say it did. Sora's
        // CodeEditor.createAccessibilityNodeInfo sets the node's TEXT to getText().toStringBuilder() - the whole
        // document, not the visible part - with setEditable(true) and setMultiLine(true). A contentDescription is a
        // label beside that text, not a replacement for it: any service that reads getText() gets the file, and a
        // dump carries it. Measured on 6fe4fbfb: with the preview open the dump held the raw document on this node
        // beside the pane's own nodes. What keeps the covered file out of a screen reader is the pane hiding this
        // node (applyPaneCoversEditor), not this line. Do not remove the label for that reason either: ux2_rows.sh
        // finds the editor by it.
        ed.contentDescription = "Code editor"
        ed.primaryPane = primary
        ed.onTouched = { if (focus == Focus.TERMINAL || focus == Focus.TREE || focus == Focus.PANEL) focus = Focus.EDITOR }
        ed.onTapped = {
            if (focus == Focus.TREE || focus == Focus.PANEL) focus = Focus.EDITOR
            // NO DOCUMENT, NO KEYBOARD. A tap on a doc-less editor used to raise the IME even though there was no input
            // connection behind it, and the IME then took the next Ctrl+V with it: run 48431351208 closed the last tab,
            // tapped the editor, pressed Ctrl+V and the app never saw the chord (strip empty, buffer empty, the IME
            // shown 0.3 s before the key). The chord has to reach dispatchKeyEvent for a paste with no tab to work.
            val d = docs.getOrNull(active)
            if (focus == Focus.EDITOR && d != null && !d.readOnly)
                getSystemService(android.view.inputmethod.InputMethodManager::class.java)?.let { imm -> ed.post { imm.showSoftInput(ed, 0); keyboardUp = true } }
        }
        ed.bracketScope = { docs.getOrNull(active)?.scope }
        ed.autoBrackets = prefs.getBoolean("autoBrackets", true)
        ed.terminalOwnsFocus = { focus == Focus.TERMINAL && term != null }
        ed.redirectText = { t -> if (focus == Focus.TERMINAL) term?.let { it.typeText(t); true } ?: false else false }
        ed.redirectKey = { ev -> if (focus == Focus.TERMINAL && ev.action == KeyEvent.ACTION_DOWN) term?.let { it.onKey(ev); true } ?: false else false }
        // THE MARKDOWN PREVIEW CHORD FROM A SOFT KEYBOARD. Ctrl+Shift+V reaches dispatchKeyEvent from a hardware keyboard -
        // measured on the box, "key eaten block=preview" - but a soft keyboard delivers it through the InputConnection,
        // which hands anything with Ctrl to super, so the chord pasted instead of previewing. It is answered here exactly
        // as the hardware path answers it, witness line and all, so a reader can tell arrival from refusal.
        ed.imeChord = { ev ->
            if (ev.keyCode == KeyEvent.KEYCODE_V && ev.isCtrlPressed && ev.isShiftPressed) {
                keyRan("markdown.preview"); showPreview(); true
            } else false
        }
        FoldingLayout.install(ed)
            ed.foldableProvider = { paneRanges(ed) }
            ed.pausedLineProvider = { pausedLineHere() }
            ed.breakpointProvider = { (ed.tag as? Doc)?.breakpoints ?: emptySet() }
            (ed.layout as? FoldingLayout)?.onChange = { snap -> (ed.tag as? Doc)?.setFolds(primary, snap) }
        ed.isFocusableInTouchMode = true
        // No tab, no typing: a doc-less editor refuses input at the door and says so. It used to stay editable until the next
        // recomposition, took the first characters of a burst, and lost them at adoption (F20DIAG, run 48340840561).
        if (docs.isEmpty()) { ed.isEditable = false; ed.setOnKeyListener { _, _, ev -> refuseDoclessTyping(ev) } }
        ed.addOnAttachStateChangeListener(object : android.view.View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: android.view.View) {
                v.post { if (focus == Focus.EDITOR && v === editor && !v.hasFocus()) v.requestFocus() }
            }
            override fun onViewDetachedFromWindow(v: android.view.View) {}
        })
        ed.setTextSize(fontSize)
        ed.tabWidth = tabSize
        ed.props.stickyScroll = true
        // Re-decide sticky scroll whenever the editor's bounds change (see KpEditor.syncStickyToViewport;
        // the font size path calls the same check from setTextSize).
        ed.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> ed.syncStickyToViewport() }
        ed.isHighlightCurrentLine = true
        ed.setWordwrap(wrap, true, true)
        ed.typefaceText = Fonts.mono(this@MainActivity)
        ed.colorScheme = Syntax.colorScheme()
        ed.onExtrasChanged = { if (ed === editor) cursorText = statusText(ed) }
        // Alt+Click that could not place or remove a caret says why on the status line instead of changing nothing quietly.
        ed.onCaretRefused = { msg -> if (ed === editor) say("edit.altClick", msg) }
        // THE POPUP'S SNIPPETS JOIN THE SAME SESSION AS THE TAB TRIGGER. The item selected the first stop already, so the
        // session is advanced past it - exactly what snippetTab does after its own insert - and the next Tab reaches the
        // second placeholder. One mechanism, two ways in: a snippet typed and Tabbed, and a snippet picked from Ctrl+Space.
        ed.onSnippetInserted = { sess ->
            if (ed === editor) {
                sess.next()
                snippetSession = if (sess.finished) null else sess
            }
        }
        ed.subscribeAlways(SelectionChangeEvent::class.java) { ev ->
            // The caret belongs to this view's pane. Recording it against the pane is what lets a rebuilt pane come back
            // to its own caret, and the document's own pair stays the focused pane's caret for the status line.
            (ed.tag as? Doc)?.let { it.setCaret(ed.primaryPane, ev.left.line, ev.left.column, ed === editor) }
            if (ed === editor) { cursorText = statusText(ed); updateCrumbs(ev.left.line); scheduleSignature(); scheduleHighlight(); caretRead(ed) }
            // THE CARET DRIVES THE PANE, from the subscription the editor already has rather than a second one registered
            // per document. A caret moved by the pane itself is ignored - that is the flag - and that one check is what
            // stops the two directions from pulling each other. It is deliberately the only one: a caret that moved while
            // the pane is open is a caret the pane should follow, whatever moved it.
            if (ed === editor && !caretFromPreview && preview != null) previewCtl.syncToLine(ev.left.line)
        }
        ed.subscribeAlways(io.github.rosemoe.sora.event.ContentChangeEvent::class.java) { ev ->
            if (ed.tag == null && ed === editor && docs.isEmpty() && OrphanText.decide(false, ed.text) == OrphanText.Act.ADOPT) ed.post {
                if (ed.tag == null && docs.isEmpty() && ed.text.isNotEmpty()) {
                    val t = ed.text.toString()
                    android.util.Log.i("KeyPortLsp", "orphan: adopting ${t.length} chars typed with no tab open")
                    val cl = ed.cursor.leftLine; val cc = ed.cursor.leftColumn
                    docs.add(Doc(null, "untitled.txt", t).also { it.dirty = true; it.caretLine = cl; it.caretCol = cc; it.setCaret(true, cl, cc, true) })
                    active = docs.size - 1
                    editor?.tag = null
                }
            }
            scheduleGitMarks(ed)
            if (ev.action == io.github.rosemoe.sora.event.ContentChangeEvent.ACTION_INSERT && ev.changedText.indexOf('\u0000') >= 0) {
                // A NUL must never reach the document (it corrupts saves). Remove it once this event is done.
                android.util.Log.w("KeyPort", "NUL inserted at ${ev.changeStart.index}-${ev.changeEnd.index} text=${ev.changedText.codePoints().toArray().joinToString(",")} cursor=${ed.cursor.left}-${ed.cursor.right}", Throwable("nul-origin"))
                ed.post {
                    val t = ed.text
                    var i = t.length - 1
                    val lo = (ev.changeStart.index - 2).coerceAtLeast(0)
                    val hi = (ev.changeEnd.index + 2).coerceAtMost(t.length)
                    i = hi - 1
                    while (i >= lo) { if (t[i] == '\u0000') t.delete(i, i + 1); i-- }
                }
            }
            scheduleLint()
            scheduleSignature()
            val ss = if (ed === editor) snippetSession else null
            if (ss != null && !applyingSnippet) {
                val st = ev.changeStart.index
                val len = ev.changeEnd.index - st
                if (ev.action == io.github.rosemoe.sora.event.ContentChangeEvent.ACTION_INSERT) ss.onEdit(st, 0, len)
                else if (ev.action == io.github.rosemoe.sora.event.ContentChangeEvent.ACTION_DELETE) ss.onEdit(st, len, 0)
            }
        }
                    if (primary) ed1 = ed else ed2 = ed
                    // A PANE ALREADY OPEN WHEN THIS VIEW WAS CREATED covers it too: a split change or a tab switch
                    // makes a new editor, and one that started exposed would put the buffer back in the tree under
                    // the pane - the exact defect this is here to remove, reappearing on a state the first two calls
                    // never see.
                    applyPaneCoversEditor(ed)
                }
            },
            update = { ed ->
            if (focus == Focus.EDITOR && ed === editor && !ed.hasFocus()) ed.post { if (focus == Focus.EDITOR && ed === editor && !ed.hasFocus()) ed.requestFocus() }
            // A doc-less editor is emptied here, so text typed into it is adopted as a tab on its ContentChange event first (see there).
            if (doc == null && (ed.tag != null || ed.isEditable)) {
                // No file open: an empty, read-only editor (Ctrl+N or opening a file starts a tab).
                ed.tag = null
                ed.setText("")
                ed.isEditable = false
                if (ed === editor) cursorText = ""
            }
            if (doc != null && ed.tag !== doc) {
                ed.tag = doc
                // THE EDITOR ALWAYS ENDS UP WITH ITS DOCUMENT. Everything between here and setText is optional work -
                // breakpoints, the paused mark, the server warm-up, the staging call - and any one of them throwing used
                // to take the text with it, because setText is the next statement. A tab with no text is the worst thing
                // this block can produce: it is silent, it survives every recomposition, and on a dump it looks like an
                // editor that is simply empty. Each of those calls stays inside this guard, and setText is never inside it.
                try {
                    loadBreakpoints(doc)   // one place a tab becomes active, so one place its breakpoints come back
                    refreshPausedMark()   // one view, many tabs: the mark follows the file, not the view
                    if (focused) snippetSession = null
                    if (doc.scope == "source.python") warmLsp() else warmRemoteLsp(doc)
                } catch (t: Throwable) {
                    android.util.Log.e("KeyPort", "tab: the work before setText failed for " + doc.name + ": " + t.message, t)
                }
                val (keepLine, keepCol) = doc.caretFor(primary)
                val savedFolds = doc.foldsFor(primary).copyOf()
                ed.setText(doc.content)
                // AFTER setText, NOT BEFORE IT. This was two lines above, and anything that threw or blocked there took
                // the text with it: setText and everything after it - folds, selection, crumbs - never ran, and the tab
                // came up empty on every recomposition. A call that cannot affect this block's outcome should not be able
                // to prevent it, and position is a cheaper guarantee than any amount of care inside the call.
                lspStageOpen(doc)
                (ed.layout as? FoldingLayout)?.let { fl -> fl.onChange = { snap -> (ed.tag as? Doc)?.setFolds(primary, snap) }; fl.restore(savedFolds) }
                runCatching { ed.setSelection(keepLine, keepCol) }.onFailure { runCatching { ed.setSelection(0, 0) } }
                if (focused) {
                    updateCrumbs(keepLine)
                    cursorText = "Ln ${keepLine + 1}, Col ${keepCol + 1}"
                    ed.post { if (ed.tag === doc && ed === editor) cursorText = "Ln ${ed.cursor.leftLine + 1}, Col ${ed.cursor.leftColumn + 1}" }
                }
                ed.isEditable = !doc.readOnly
                // A read-only editor drops every keystroke without a word. On a truncated tab that silence is the whole
                // problem: the file is cut and the user's typing disappears for a reason nothing on screen explains.
                // The first swallowed keystroke says it (the note carries both numbers), later ones say nothing, and a
                // writable tab never reaches this listener at all.
                ed.setOnKeyListener { _, _, ev -> refuseTyping(doc, ev) }
                ed.setEditorLanguage(editorLanguage(doc))
                if (focus == Focus.EDITOR && focused) ed.requestFocus()
                scheduleLint()
                (ed as? KpEditor)?.let { it.gitMarks = emptyList(); scheduleGitMarks(it) }
            }
            },
        )
    }

    @androidx.compose.runtime.Composable
    private fun RemoteSidebar(rt: RemoteTree) {
        val sw = (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp * 0.28f).coerceIn(160f, 360f)
        Column(Modifier.width(sw.dp).fillMaxSize().background(Pal.panel)) {
            Text(
                text = "SFTP " + rt.status + if (focus == Focus.TREE) "  \u25C0" else "",
                color = Color(0xFF8FD18F), fontSize = 12.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp),
            )
            val state = rememberLazyListState()
            LaunchedEffect(rt.selected) { if (rt.rows.isNotEmpty()) state.animateScrollToItem((rt.selected - 3).coerceAtLeast(0)) }
            LazyColumn(state = state) {
                itemsIndexed(rt.rows) { i, row ->
                    val sel = i == rt.selected && focus == Focus.TREE
                    Row(
                        modifier = Modifier.fillMaxWidth()
                            .semantics(mergeDescendants = true) { stateDescription = if (row.isDir) (if (row.expanded) "folder, expanded" else "folder, collapsed") else "file" }
                            .clickable { rt.selected = i; goFocus(Focus.TREE); activateRemoteTree(i) }
                            .background(if (sel) Pal.sel else Color.Transparent)
                            .padding(start = (8 + row.depth * 12).dp, top = 3.dp, bottom = 3.dp, end = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (row.isDir) KpIcon(if (row.expanded) KpIcons.EXPAND_MORE else KpIcons.CHEVRON_RIGHT, Pal.dim, 14.dp) else Box(Modifier.size(14.dp))
                        KpIcon(if (row.isDir) (if (row.expanded) KpIcons.FOLDER_OPEN else KpIcons.FOLDER) else KpIcons.FILE, if (row.isDir) Color(0xFFE0B85C) else Pal.dim, 16.dp, Modifier.padding(horizontal = 3.dp))
                        Text(
                            text = row.name,
                            color = if (row.isDir) Pal.text else Pal.text2,
                            fontSize = 13.sp, maxLines = 1,
                        )
                    }
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun panelW() = (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp * 0.28f).coerceIn(160f, 360f).dp

    /** VS Code-style activity bar: the icon strip on the far left that picks the side panel. */
    @androidx.compose.runtime.Composable
    private fun ActivityBar(collapsed: Boolean = false) {
        Column(Modifier.width(46.dp).fillMaxHeight().background(Pal.raised).verticalScroll(androidx.compose.foundation.rememberScrollState())) {
            val items = listOf(
                Triple("Files", SidePanel.EXPLORER, KpIcons.FOLDER_OPEN),
                Triple("Search", SidePanel.SEARCH, KpIcons.SEARCH),
                Triple("Git", SidePanel.GIT, KpIcons.GIT),
                Triple("Run", SidePanel.RUN, KpIcons.RUN),
                Triple("Devices", SidePanel.DEVICES, KpIcons.DEVICES),
            )
            // Tapping the section that is already open closes the sidebar (no separate Hide button).
            for ((label, p, icon) in items) {
                Column(
                    Modifier.fillMaxWidth()
                        .clickable { if (sidebar && sidePanel == p) toggleSidebar() else showSidePanel(p) }
                        .background(if (sidebar && sidePanel == p) Pal.sel else Color.Transparent)
                        .padding(vertical = 7.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    val on = sidebar && sidePanel == p
                    KpIcon(icon, if (on) Pal.hi else Pal.dim, 22.dp)
                    Text(label, color = if (on) Pal.hi else Pal.dim, fontSize = 9.sp, maxLines = 1)
                }
            }
            Column(
                Modifier.fillMaxWidth().clickable {
                    // WHAT THE CLICK DID TO FOCUS, SAID AT THE CLICK. The compose line below reports focus as it stands when the
                    // panel appears, and a reader seeing PALETTE there cannot tell "the palette was left holding the keys" from
                    // "the click moved focus and something moved it back". Both values are recorded here, at the one place that
                    // changes them, and palReturn names the pane the palette would have handed focus back to.
                    val focusBefore = focus
                    if (focus == Focus.PALETTE) goFocus(if (palMode == PalMode.INPUT) inputReturn else palReturn)
                    showSettingsUi = true
                    android.util.Log.d("KeyPort", "settings-open focusBefore=$focusBefore focusAfter=$focus palReturn=$palReturn palMode=$palMode")
                }.padding(vertical = 9.dp),   // the palette must not stay open behind Settings: Esc would close Settings and strand the palette with no keyboard
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                KpIcon(KpIcons.SETTINGS, Pal.dim, 22.dp)
                Text("Settings", color = Pal.dim, fontSize = 9.sp, maxLines = 1)
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun PanelShell(title: String, subtitle: String? = null, body: @androidx.compose.runtime.Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
        Column(Modifier.width(panelW()).fillMaxHeight().background(Pal.panel)) {
            // The tree already says which pane has focus with a marker in its header (U+25C0); the panel had no
            // equivalent, so a dump could only tell a focused panel from an unfocused one by the absence of
            // everything else. Same marker, same place, readable from a dump without a screenshot.
            Text(title + if (focus == Focus.PANEL) "  \u25C0" else "", color = Pal.hi, fontSize = 12.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp))
            // WHICH TREE THIS PANEL IS DESCRIBING, SAID OUT LOUD. The panel is narrow - 0.28 of the screen, 160dp at the
            // bottom of its range - so a deep path wraps to a second line rather than being shortened: a path cut to
            // ".../proj" identifies nothing. Two lines hold about forty characters, which covers the paths this app
            // produces (an SFTP home and a project under it); anything longer is clipped at the panel edge by the width
            // itself, which is visible, rather than replaced by an ellipsis that reads like a complete shorter path.
            if (subtitle != null) Text(subtitle, color = Pal.dim, fontSize = 11.sp, maxLines = 2,
                modifier = Modifier.fillMaxWidth().padding(start = 8.dp, end = 8.dp, bottom = 4.dp))
            // WHY THE LAST KEY DID NOTHING, ON THE PANEL ITSELF. A note that only lived in a toast would not be in any
            // dump, so no row could read it, and a reader who looked away would have lost it - the same reason blame
            // and the git refusals are text surfaces rather than toasts.
            if (panelNote.isNotEmpty()) Text(panelNote, color = Pal.dim, fontSize = 11.sp,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp))
            body()
            // THE SELECTION IS PLACED WHEN THE ROWS CHANGE, NOT ONLY WHEN A KEY IS PRESSED. A panel whose rows shrink -
            // the git panel after a stage, a list that reloads shorter - left panelSel pointing past the last row. No
            // row then carried the highlight, and Enter's `panelSel < n` guard turned every press into a no-op with
            // nothing on screen to show for it. Measured, not inferred: in all four frames of run 50753154332 no pixel
            // of Pal.sel (0x2E436E) appears anywhere in the panel while the title shows it has focus, so the selection
            // the app believed in was not any row that was drawn.
            androidx.compose.runtime.SideEffect {
                val last = panelCount - 1
                if (last < 0) { if (panelSel != 0) panelSel = 0 }
                else {
                    if (panelSel > last) panelSel = last
                    // AND THEN BY IDENTITY, which is the case a clamp cannot see: the same count with different rows.
                    val want = panelSelKey
                    if (want != null) {
                        val at = (0 until panelCount).firstOrNull { panelKeys.getOrNull(it) == want }
                        if (at == null) panelSelKey = null else if (at != panelSel) panelSel = at
                    }
                }
                // A LINE WHEN THE ROWS CHANGE **OR** WHEN THE DIRECTORY IS NAMED. The count alone was the trigger, and the
                // Git panel's directory is captured after the first composition - inside the LaunchedEffect that does the
                // read - so a panel whose row count is the same before and after that read (a clean working tree, or any
                // repo where nothing changed) printed no line at all and the tree was named on screen and never in the
                // log. Two triggers, one line: a read that changes the count, and a read that only changes the directory.
                // Nothing else can fire it - a keystroke does not re-run this scope, and panelGitDir is written only by
                // that read (to remoteFs.cwd, or to "" when no server folder is open).
                if (panelRowsLogged != panelCount || panelDirLogged != subtitle) {
                    panelRowsLogged = panelCount
                    panelDirLogged = subtitle
                    // NO FIELD WHEN THERE IS NOTHING TO PUT IN IT. The open line used to carry dir=-, which beside a header
                    // naming /home/kpqa/proj reads as "no directory" - the opposite of what the field is for.
                    android.util.Log.i("KeyPort", "panel rows=$panelCount sel=$panelSel panel=$title" +
                        (if (subtitle != null) " dir=$subtitle" else "") + " " +
                        (0 until panelCount).mapNotNull { panelLabels.getOrNull(it) })
                }
            }
        }
    }

    @OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
    @androidx.compose.runtime.Composable
    private fun PanelRow(idx: Int, label: String, info: String = "", onAlt: (() -> Unit)? = null, key: String? = null,
                         onTap: () -> Unit) {
        if (idx < panelActs.size) panelActs[idx] = onTap else panelActs.add(onTap)
        if (idx < panelLabels.size) panelLabels[idx] = label else panelLabels.add(label)
        if (idx < panelAltActs.size) panelAltActs[idx] = onAlt else panelAltActs.add(onAlt)
        if (idx < panelKeys.size) panelKeys[idx] = key else panelKeys.add(key)
        val sel = focus == Focus.PANEL && panelSel == idx
        val bring = androidx.compose.runtime.remember { androidx.compose.foundation.relocation.BringIntoViewRequester() }
        androidx.compose.runtime.LaunchedEffect(sel) { if (sel) bring.bringIntoView() }
        Text(label, color = Pal.text, fontSize = 13.sp, maxLines = 1,
            modifier = Modifier.fillMaxWidth().bringIntoViewRequester(bring).background(if (sel) Pal.sel else Color.Transparent).clickable { onTap() }.padding(horizontal = 10.dp, vertical = 6.dp))
        if (info.isNotEmpty()) Text(info, color = Pal.dim, fontSize = 10.sp, maxLines = 1,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp))
    }

    /** Search panel: the project-search actions in one place (the search itself runs in the palette, as before). */
    @androidx.compose.runtime.Composable
    private fun SearchPanel() {
        PanelShell("Search") { panelBegin()
            PanelRow(panelCount++, "Find in files", "Ctrl+Shift+F") { openPalette(PalMode.SEARCH) }
            PanelRow(panelCount++, "Replace in files", "") { startReplace(false) }
            PanelRow(panelCount++, "Search the server (grep)", "Alt+G") { openPalette(PalMode.RGREP) }
        }
    }

    /** Git panel: changes in the server repo, tap to stage/unstage, commit staged. */
    @androidx.compose.runtime.Composable
    private fun GitPanel() {
        PanelShell("Git", subtitle = panelGitDir.ifEmpty { null }) { panelBegin()
            val tick = gitTick
            var changes by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf<List<GitChange>?>(null) }
            var err by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf("") }
            var note by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf("") }
            // A FOLDER ON THIS DEVICE IS A GIT FOLDER TOO, and the two questions are asked once, here, so the rows below
            // act on the same folder the header names. This used to ask only about the SFTP cwd, so a real repository in
            // the phone's own storage was told to open a server folder.
            val localDir = localFolderPath()
            val dir = LocalGit.dir(localDir, remoteFs.cwd)
            androidx.compose.runtime.LaunchedEffect(tick) {
                if (!LocalGit.readable(localDir, remoteFs.cwd)) { panelGitDir = ""; err = "Open a server folder (SFTP) to use Git here"; changes = null; return@LaunchedEffect }
                // AND AN ABSENT GIT SAYS SO, rather than drawing an empty list: "no changes" and "nothing was read"
                // are the same picture otherwise, which is the defect this whole panel has been rebuilt around.
                LocalGit.localError(localDir, localGitInstalled)?.let { msg ->
                    panelGitDir = dir; err = msg; changes = null; return@LaunchedEffect
                }
                // THE TREE THESE ROWS COME FROM, RECORDED WHERE THE READ HAPPENS. Reading remoteFs.cwd at draw time would
                // let the header name a directory the rows were not read from, which is the very disagreement this line
                // exists to prevent.
                panelGitDir = dir
                err = ""; note = ""
                changes = runCatching {
                    kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        gitFor(dir, localDir).status(dir) { skipped ->
                            runOnUiThread { note = "git printed ${skipped.size} line(s) that are not file entries: ${skipped.first()}" }
                        }
                    }
                }.getOrElse { err = "not a git repo (${it.javaClass.simpleName})"; null }
            }
            PanelRow(panelCount++, "Refresh", key = "git:refresh") { gitTick++ }
            if (err.isNotEmpty()) Text(err, color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
            if (note.isNotEmpty()) Text(note, color = Pal.dim, fontSize = 11.sp, modifier = Modifier.padding(10.dp))
            val list = changes
            // THE PANEL KNOWS IT IS READING, and says so through the state the key handler reads. Set after composition
            // so the write does not happen during it; panelBegin() clears it for every panel that is not reading.
            androidx.compose.runtime.SideEffect { panelBusy = err.isEmpty() && list == null }
            // THE COMMIT ROW IS ON SCREEN BEFORE THE INDEX IS READ, AND IT HAS TO BE. The row a key sequence reaches is
            // whichever rows exist at that instant, and the status call runs off the UI thread over SFTP: measured at
            // six to eight seconds on the palette route in run 50747346124, where the panel was opened at 07:06:44 and
            // the file row was on screen by 07:06:52. While it was in flight this panel had ONE row, Refresh, so
            // k/k/k/j - the sequence that reaches the commit row on a loaded panel - landed on Refresh, whose action
            // reloads a list that was already loading. Enter therefore changed nothing at all and the two dumps either
            // side of it were byte-identical, which reads like a dead row and is really a row that was not there yet.
            // Committing the index does not depend on the list, so this row no longer waits for it.
            if (err.isEmpty()) {
                PanelRow(panelCount++, "Commit staged...", "", key = "git:commit") {
                    promptInput("Commit message") { msg ->
                        Thread({
                            val said = runCatching { gitFor(dir, localDir).commitStaged(dir, msg.trim()) }.getOrElse { "Failed: ${it.message}" }
                            runOnUiThread { gitTick++; sayIfFailed(said) }
                        }, "git-commit").start()
                    }
                }
            }
            // AND THE PANEL SAYS WHY THE FILES ARE NOT THERE YET, as text rather than a row: a row would move every
            // index below it for as long as the load lasts, which is the defect above in a second form.
            if (err.isEmpty() && list == null) {
                Text("Reading the index...", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
            }
            if (err.isEmpty() && list != null) {
                if (list.isEmpty()) Text("Clean working tree", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    for (i in list.indices) {
                        val c = list[i]
                        PanelRow(panelCount++, (if (c.isStaged) "+ " else "  ") + c.code.trim().padEnd(2) + " " + c.path,
                            (if (c.isStaged) "Enter unstages the file" else "Enter stages the file") + "   Ctrl+Enter: one hunk",
                            key = "git:" + c.path,
                            onTap = {
                                Thread({
                                    val said = runCatching { if (c.isStaged) gitFor(dir, localDir).unstage(dir, c.path) else gitFor(dir, localDir).stage(dir, c.path) }
                                        .getOrElse { "Failed: ${it.message}" }
                                    runOnUiThread { gitTick++; sayIfFailed(said) }
                                }, "git-stage").start()
                            },
                            onAlt = { openHunkDiff(c.path, c.isStaged) },
                        )                    }
                }
            }
        }
    }

    /** Run panel: run the current file and the project's tasks. */
    @androidx.compose.runtime.Composable
    private fun RunPanel() {
        PanelShell("Run") { panelBegin()
            PanelRow(panelCount++, "Run current file", "F5") { runCurrentFile() }
            PanelRow(panelCount++, "Re-run last command", "") { rerunLast() }
            PanelRow(panelCount++, "Edit tasks.json", "") { openTasksFile() }
            val tasks = androidx.compose.runtime.remember { runCatching { Tasks.parse(tasksFile.readText()).tasks }.getOrDefault(emptyList()) }
            for (t in tasks) PanelRow(panelCount++, t.label, t.command) { runInTerminal(t.command, Tasks.resolveCwd(projectDir(), t.cwd)) }
        }
    }

    /** Devices panel: the phone-link room - code, linked devices, per-device access, kick. */
    @androidx.compose.runtime.Composable
    private fun DevicesPanel() {
        PanelShell("Devices") { panelBegin()
            val tick = linkTick
            PanelRow(panelCount++, if (linkHost.running) "Close the room" else "Pair devices (room code)...", "") { toggleLinkPairing(); linkTick++ }
            if (linkHost.running) {
                Text("Room code: ${linkHost.code}", color = Pal.hi, fontSize = 14.sp, modifier = Modifier.padding(10.dp))
                Text("New devices: " + if (linkHost.roomAccess == LinkProtocol.ACCESS_FULL) "Project (same screen as host)" else "Terminal",
                    color = Pal.dim, fontSize = 11.sp, modifier = Modifier.padding(horizontal = 10.dp))
                val devs = linkHost.devices()
                if (devs.isEmpty()) Text("No devices linked yet", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
                for ((id, name, level) in devs) {
                    PanelRow(panelCount++, "$name - " + if (level == LinkProtocol.ACCESS_FULL) "Project" else "Terminal", "tap to switch mode") {
                        linkHost.setAccess(id, if (level == LinkProtocol.ACCESS_FULL) LinkProtocol.ACCESS_TERMINAL else LinkProtocol.ACCESS_FULL); linkTick++
                    }
                    PanelRow(panelCount++, "Kick $name", "") { linkHost.kick(id); linkTick++ }
                }
            }
        }
    }

    @OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
    @androidx.compose.runtime.Composable
    private fun Sidebar(ws: Workspace?) {
        val sw = (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp * 0.28f).coerceIn(160f, 360f)
        Column(Modifier.width(sw.dp).fillMaxSize().background(Pal.panel)) {
            Text(
                text = (ws?.name ?: "No folder") + if (focus == Focus.TREE) "  \u25C0" else "",
                color = Pal.hi, fontSize = 12.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp),
            )
            if (ws == null) {
                Text("Ctrl+Shift+O to open a folder", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(8.dp))
                return
            }
            val state = rememberLazyListState()
            LaunchedEffect(ws.selected) { if (ws.rows.isNotEmpty()) state.animateScrollToItem((ws.selected - 3).coerceAtLeast(0)) }
            LazyColumn(state = state) {
                itemsIndexed(ws.rows) { i, row ->
                    val sel = i == ws.selected && focus == Focus.TREE
                    Row(
                        modifier = Modifier.fillMaxWidth()
                            .semantics(mergeDescendants = true) { stateDescription = if (row.entry.isDir) (if (row.expanded) "folder, expanded" else "folder, collapsed") else "file" }
                            .combinedClickable(
                                onClick = { ws.selected = i; goFocus(Focus.TREE); activateTree(i) },
                                onLongClick = { ws.selected = i; treeRowMenu(i) },
                            )
                            .background(if (sel) Pal.sel else Color.Transparent)
                            .padding(start = (8 + row.depth * 12).dp, top = 3.dp, bottom = 3.dp, end = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (row.entry.isDir) KpIcon(if (row.expanded) KpIcons.EXPAND_MORE else KpIcons.CHEVRON_RIGHT, Pal.dim, 14.dp) else Box(Modifier.size(14.dp))
                        KpIcon(if (row.entry.isDir) (if (row.expanded) KpIcons.FOLDER_OPEN else KpIcons.FOLDER) else KpIcons.FILE, if (row.entry.isDir) Color(0xFFE0B85C) else Pal.dim, 16.dp, Modifier.padding(horizontal = 3.dp))
                        Text(
                            text = row.entry.name,
                            color = if (row.entry.isDir) Pal.text else Pal.text2,
                            fontSize = 13.sp, maxLines = 1,
                        )
                    }
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun FindBar() {
        FindBarView(findText, !inReplField, findInfo, caseSens, useRegex, wholeWord, if (replMode) replText else null,
            androidx.compose.ui.platform.LocalConfiguration.current.let { Squeeze.compactFind(imeShown, it.screenHeightDp, it.screenWidthDp) }, findSel = findFresh, replSel = inReplField && replSel, onClose = { goFocus(Focus.EDITOR) })
    }

    @androidx.compose.runtime.Composable
    private fun Palette() {
        // THE PALETTE WATCHES THE LIST IT READS. It used to watch only `scanning`, so a scan that published a new
        // `files` without flipping that flag (a tree-driven loadRoot/refresh, or a rescan that finished before the
        // palette opened) left the open palette searching the OLD paths - the tree showed the new file and Ctrl+P did
        // not. Keying on the list itself is the real dependency; `scanning` still drives the "Scanning..." text.
        LaunchedEffect(workspace?.files) { if (palMode == PalMode.FILES) updateMatches() }
        LaunchedEffect(workspace?.scanning) { if (palMode == PalMode.FILES) updateMatches() }
        val ws = workspace
        val hint = when {
            palMode == PalMode.SEARCH -> if (palInfo.isEmpty()) "Type text, Enter to search all files" + flagsLabel() else palInfo
            palMode == PalMode.FILES && ws == null -> "No folder open. Ctrl+Shift+O"
            palMode == PalMode.FILES && matches.isEmpty() -> if (ws?.scanning == true) "Scanning..." else "No match" + (ws?.scanNote?.takeIf { it.isNotEmpty() }?.let { " ($it)" } ?: "")
            palMode == PalMode.GIT -> palInfo
            palMode == PalMode.PROBLEMS && palRows.isEmpty() -> "No problems"
            palMode == PalMode.SYMBOLS && palRows.isEmpty() -> if (symbolsBuilding) "Indexing symbols..." else "No symbols match"
            palMode == PalMode.REMOTE -> palInfo + "   Ctrl+N file  Ctrl+Shift+N folder  F2 rename  Del delete"
            palMode == PalMode.RFILES || palMode == PalMode.RGREP -> if (palInfo.isEmpty()) "Type, Enter to search" + (if (palMode == PalMode.RGREP) flagsLabel() else "") else palInfo
            palMode == PalMode.INPUT && inputFlags -> flagsLabel().trim()
            palMode == PalMode.COMMANDS && palRows.isEmpty() -> "No command"
            else -> ""
        }
        val headerPrefix = when (palMode) { PalMode.COMMANDS -> "> "; PalMode.SEARCH -> "/ "; PalMode.REMOTE -> "sftp "; PalMode.RFILES -> "rfile "; PalMode.RGREP -> "rgrep "; PalMode.INPUT -> "$inputPrompt: "; PalMode.GIT -> "git "; PalMode.LIST -> "> "; PalMode.PROBLEMS -> "problems "; PalMode.SYMBOLS -> "@ "; else -> "" }
        PaletteView(headerPrefix, query, querySelected, hint, palRows.map { it.label }, paletteSel, onRowTap = { i ->
            paletteSel = i
            paletteCommit("tap", i)
            val r = palRows.getOrNull(i)
            if (r != null && r.stay) r.run() else { goFocus(palReturn); r?.run?.invoke() }
        }, onClose = { goFocus(palReturn) })
    }

    @androidx.compose.runtime.Composable
    private fun TabBar() {
        val compact = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp < 480
        TabStrip(docs.map { if (it.isWelcome && (it.dirty || it.content.isNotEmpty())) "untitled.txt" else it.name }, docs.map { it.dirty }, active, compact, { i -> selectTab(i) }, { i -> closeTab(i) })
    }

    /** Tap on a file tab: same as switching with the keyboard, and the editor takes focus. */
    private fun selectTab(i: Int) {
        if (i !in docs.indices) return
        showEditorColumn()
        if (i != active) {
            clearRevertArm()
            bulkCloseArmedAt = -1
            active = i
            docs.getOrNull(active)?.let { cursorText = "Ln ${it.caretLine + 1}, Col ${it.caretCol + 1}"; updateCrumbs(it.caretLine) }
        }
        goFocus(Focus.EDITOR)
    }

    /** Tap on a tab's close button: switch to it first so the close path (dirty guard included) runs as for Ctrl+W. */
    private fun closeTab(i: Int) {
        if (i !in docs.indices) return
        if (i != active) selectTab(i)
        closeActive()
    }

    private fun multiKey(event: KeyEvent): Boolean {
        val ed = editor as? KpEditor ?: return false
        val ctrl = event.isCtrlPressed
        val alt = event.isAltPressed
        val shift = event.isShiftPressed
        val k = event.keyCode
        if (ctrl && alt && !shift && (k == KeyEvent.KEYCODE_DPAD_DOWN || k == KeyEvent.KEYCODE_DPAD_UP)) {
            ed.addCaretLine(k == KeyEvent.KEYCODE_DPAD_DOWN); return true
        }
        if (ctrl && !alt && !shift && k == KeyEvent.KEYCODE_D) { ed.addNextOccurrence(); return true }
        // Ctrl+V WITH NO TAB OPEN has to be taken above the gate below. That gate is the multi-caret one (KpEditor.active
        // is extras.isNotEmpty()), so every branch under it is unreachable in a doc-less editor - there are no carets to
        // extend - and the paste branch down there was dead code in exactly the case it was written for. The editor
        // refuses input at the door with no document, so Sora never sees the chord either: run 48439700658 tapped a
        // doc-less editor (docs=0, doc=none, editable=false), pressed Ctrl+V, and the app logged nothing at all. Only the
        // no-tab case is taken here; with a tab open the ordinary paste stays where it was.
        if (ctrl && !alt && !shift && k == KeyEvent.KEYCODE_V && docs.isEmpty() && focus == Focus.EDITOR) {
            val t = clipboardText()
            if (t.isNotEmpty()) pasteIntoEditor(t)
            return true
        }
        if (!ed.active) return false
        if (k == KeyEvent.KEYCODE_ESCAPE) { ed.clearExtras(); return true }
        if (ctrl && !alt && k == KeyEvent.KEYCODE_V && !shift) {
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
            val t = cm.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString().orEmpty()
            if (t.isNotEmpty()) pasteIntoEditor(t)
            return true
        }
        // CTRL+ARROW MOVES EVERY CARET BY A WORD, and it is answered HERE because here is where several carets exist: the
        // gate above returns early while one caret is up, and that single-caret path keeps whatever sora's own handler
        // does. Before this, the editor declined every modified arrow, so with several carets a word move either did
        // nothing or moved the primary alone. Everything else with a modifier still goes to the system, where the chords
        // live.
        if (ctrl && !alt && !event.isMetaPressed && (k == KeyEvent.KEYCODE_DPAD_LEFT || k == KeyEvent.KEYCODE_DPAD_RIGHT)) {
            val wordKey = if (k == KeyEvent.KEYCODE_DPAD_LEFT) 'L' else 'R'
            ed.moveWord(wordKey, shift)
            return true
        }
        // CTRL+BACKSPACE / CTRL+DELETE DELETE A WORD AT EVERY CARET, answered here for the same reason the word arrows above
        // are: with one caret this branch is never reached (the multi-caret gate is extras.isNotEmpty()), so the single-caret
        // path keeps Sora's own handler, which already deletes a word. With several, that handler acts on the primary alone
        // and the other carets look ignored.
        if (ctrl && !alt && !shift && (k == KeyEvent.KEYCODE_DEL || k == KeyEvent.KEYCODE_FORWARD_DEL)) {
            ed.deleteWord(k == KeyEvent.KEYCODE_DEL)
            return true
        }
        if (ctrl || alt || event.isMetaPressed) return false
        when (k) {
            KeyEvent.KEYCODE_DEL -> { ed.backspace(); return true }
            KeyEvent.KEYCODE_FORWARD_DEL -> { ed.deleteForward(); return true }
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                // A PYTHON BLOCK OPENER INDENTS ON ENTER, from a hardware keyboard too: the soft keyboard's newline goes
                // through commitText and bracketCommit, which asks the same helper, but this key bypassed both and a
                // physical keyboard got the body in the header's column.
                if (!ed.pythonBlockIndent() && !ed.braceBlockIndent()) ed.newline(); return true
            }
            KeyEvent.KEYCODE_TAB -> {
                // Typing the indent would REPLACE every selection: with a selection (or Shift+Tab) let the normal indent/outdent run.
                if (shift || ed.anySelection()) return false
                ed.type(IndentStyle.unit); return true
            }
            KeyEvent.KEYCODE_DPAD_LEFT -> { if (ctrl) ed.moveWord('L', shift) else ed.move('L', shift); return true }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { if (ctrl) ed.moveWord('R', shift) else ed.move('R', shift); return true }
            KeyEvent.KEYCODE_MOVE_HOME -> { ed.move('H', shift); return true }
            KeyEvent.KEYCODE_MOVE_END -> { ed.move('E', shift); return true }
        }
        val u = event.unicodeChar
        if (u >= 32 && u != 127) { ed.type(String(Character.toChars(u))); return true }
        return false
    }

    // Keyboard-first: shortcuts are handled before any view sees the key.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // The status message belongs to the last thing that happened; the next keystroke is the user moving on.
        if (event.action == KeyEvent.ACTION_DOWN && statusMsg.isNotEmpty()) statusMsg = ""
        // Modifier keys always go to the focused view. If a chord opens another mode (Ctrl+Shift+P
        // opens the palette) the release would otherwise be swallowed by that mode's branch, leaving
        // the editor's meta-key state stuck, and plain arrow keys would extend instead of moving.
        when (event.keyCode) {
            KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT,
            KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_CTRL_RIGHT,
            KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_ALT_RIGHT -> return super.dispatchKeyEvent(event)
        }
        // EVERY KEY, NOT JUST THE DPAD PAIR. The QA key-wait instrument measures the app's own handling of a key against the
        // device clock, and it could only do that for KEYCODE_DPAD_DOWN and KEYCODE_DPAD_UP while this line was gated on them.
        // The ANR that opened the arm was a TV_NETWORK(241) that this line could not see at all, so the row could not tell a
        // key that never arrived from a key handled instantly. The format and the fields are unchanged - rows and the
        // subtraction helper read them - and nothing is computed here beyond the template that was already built.
        // edFocus IS ANDROID'S ANSWER AND owns IS THE RULE. They disagreed on 584e5f39: with the Settings page covering
        // the window the line read focus=EDITOR edFocus=true while every key was dropped, so the two states a row has to
        // tell apart printed the same thing. The rule is FocusOwnership.editorOwns, which the routing below now obeys.
        android.util.Log.i("KeyPort", "dpad-key code=${event.keyCode} action=${event.action} focus=$focus owns=${FocusOwnership.editorOwns(focus == Focus.EDITOR, showSettingsUi)} edFocus=${editor?.hasFocus()} primary=${editor === ed1}")
        bigViewer?.let { v ->
            keyEaten("bigViewer", event)
            v.handleKey(event)
            if (v.closeRequested) bigViewer = null
            return true
        }
        diffView?.let { v ->
            keyEaten("diffView", event)
            v.handleKey(event)
            if (v.closeRequested) { v.dispose(); diffView = null }
            return true
        }
        if (openMenu != null) { keyEaten("openMenu", event); return menuKey(event) }
        if (event.action == KeyEvent.ACTION_DOWN && !event.isCtrlPressed && focus != Focus.PALETTE && focus != Focus.FIND && focus != Focus.GOTO &&
            ((event.keyCode == KeyEvent.KEYCODE_F10 && !event.isAltPressed && !(debugTerm?.let { it.isConnected && DebugKeys.atPdbPrompt(it.recentLines(6)) } == true)) ||
                (event.isAltPressed && !event.isShiftPressed && event.keyCode == KeyEvent.KEYCODE_F))) { keyRan("view.menuBar"); openMenuBar(); return true }   // Alt+Shift+F is Format Document, not the menu bar
        if (preview != null) {
            keyEaten("preview", event)
            if (event.action == KeyEvent.ACTION_DOWN) when (event.keyCode) {
                KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_Q -> closePreview()
                // THE PREVIEW CHORD IS NOT A SECOND WAY TO CLOSE THE PREVIEW. This branch answered Ctrl+V with the preview
                // open, which is what closes it, and it asked only whether Ctrl was down - so the chord the palette
                // advertises as Markdown: Preview closed the very surface it opens. Shift is the difference between the
                // two chords, and this is the branch that did not look at it.
                KeyEvent.KEYCODE_V -> if (event.isCtrlPressed && !event.isShiftPressed) closePreview()
                KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> previewCtl.scrollBy(120f)
                KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> previewCtl.scrollBy(-120f)
                KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_SPACE -> previewCtl.scrollBy(900f)
                KeyEvent.KEYCODE_PAGE_UP -> previewCtl.scrollBy(-900f)
                KeyEvent.KEYCODE_MOVE_HOME -> previewCtl.home()
                KeyEvent.KEYCODE_MOVE_END -> previewCtl.end()
            }
            return true
        }
        run { val o = BooleanArray(1); if (keymapKey(event, o)) { if (o[0]) return super.dispatchKeyEvent(event); return true } }
        if (event.action == KeyEvent.ACTION_DOWN) debugTerm?.let { dt ->
            if (!terms.contains(dt)) debugTerm = null
            // F9 IS THE DEBUGGER'S OWN KEY AND IT NEVER REACHED THE DEBUGGER FROM THE TERMINAL. This block runs before the
            // focus gate at :2802 and handles F10, F11 and F6 through DebugKeys.pdbCommand, which returns null for F9 - so
            // F9 fell through to an arm that requires editor focus, while runInTerminal puts focus in the terminal at :921.
            // A user who had just pressed Ctrl+F5 could not set a breakpoint without tapping the editor first, and in
            // landscape before the band fix there was no editor on screen to tap. Handled here, F9 works from either focus.
            //
            // IT ACTS ON THE FILE ON SCREEN AND REFUSES BY NAME OTHERWISE. toggleBreakpoint already names its three
            // refusals - bp fail reason=nodoc, noeditor and notpython - and returns without touching anything, so a press
            // with no document open says why instead of setting a mark in whatever the editor last had.
            //
            // AND IT DOES NOT REACH A RUNNING SESSION: toggleBreakpoint only edits doc.breakpoints and repaints the gutter;
            // the command line pdb was started with was composed at the start. So this sets the mark the next Ctrl+F5 will
            // use, which is a real thing to do mid-session, but it is not "add a breakpoint to the pdb that is running" and
            // this comment says so rather than letting the key look like more than it is.
            else if (event.keyCode == KeyEvent.KEYCODE_F9 && !event.isShiftPressed && !event.isCtrlPressed && !event.isAltPressed) {
                keyRan("debug.toggleBreakpoint"); toggleBreakpoint(); return true
            }
            else if (dt.isConnected && DebugKeys.atPdbPrompt(dt.recentLines(6))) {
                debugLive(dt)
                // The paused line, said once per stop: a row reads op=debug, and the status line tells the user
                // which line the program is on without reading the terminal.
                DebugKeys.pausedLine(dt.recentLines(14))?.let { ln ->
                    if (ln != debugPausedLine) {
                        showPausedLine(ln)
                        if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, LspOutcome.debug(ln))
                        say("debug.paused", "Paused at line $ln")
                    }
                }
                val pc = DebugKeys.pdbCommand(event.keyCode, event.isShiftPressed)
                if (pc != null) { keyEaten("debugPdb", event); pdbKey(pc); return true }
            } else if (dt.isConnected && debugSawPrompt) { debugTerm = null; debugSawPrompt = false; debugFile = null; debugDocName = null; showPausedLine(null) }   // pdb has ended: F6 cycles focus again
        }
        if (event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_F6) { keyRan(if (event.isShiftPressed) "view.prevPart" else "view.nextPart"); focusNextPart(if (event.isShiftPressed) -1 else 1); return true }
        // Alt+F8 steps to the next problem in this file and Alt+Shift+F8 steps back; F8 alone stays the terminal
        // error list it has always been. Its own line above the when, because that when switches on keyCode alone
        // and a KEYCODE_F8 case in it would take the plain key with it.
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.isAltPressed && event.keyCode == KeyEvent.KEYCODE_F8) {
            keyRan(if (event.isShiftPressed) "problems.prev" else "problems.next"); problemStep(!event.isShiftPressed); return true
        }
        // Ctrl+T is the project's symbols; Ctrl+Shift+T stays the closed-tab restore it has always been, which is why
        // shift is excluded here rather than handled below.
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.isCtrlPressed && !event.isShiftPressed && !event.isAltPressed && event.keyCode == KeyEvent.KEYCODE_T) {
            keyRan("symbols.project"); openPalette(PalMode.SYMBOLS); return true
        }
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN) when (event.keyCode) {
            KeyEvent.KEYCODE_F12 -> { keyRan(if (event.isShiftPressed) "lsp.references" else "lsp.gotoDefinition"); if (event.isShiftPressed) lspReferences() else lspDefinition(); return true }
            // CTRL+F5 STARTS PDB; IT USED TO RUN THE FILE INSTEAD. This arm tested Shift only, so the chord the DEFAULTS
            // table binds to debug.start fell into the plain-F5 branch: a user pressing Ctrl+F5 to debug a script ran it
            // un-debugged in the shell, and nothing said so. The three arms are the three Cmds' own lambdas.
            KeyEvent.KEYCODE_F5 -> { keyRan(if (event.isCtrlPressed) "debug.start" else if (event.isShiftPressed) "run.rerun" else "run.start"); if (event.isCtrlPressed) debugCurrentFile() else if (event.isShiftPressed) rerunLast() else runCurrentFile(); return true }
            KeyEvent.KEYCODE_F8 -> { keyRan("terminal.errors"); showTerminalErrors(); return true }
            KeyEvent.KEYCODE_F2 -> { keyRan("lsp.rename"); lspRename(); return true }
            // F9 IS debug.toggleBreakpoint, AND KEYCODE_F9 APPEARED IN NO FILE AT ALL - not this one, not DebugKeys, not the
            // editor. A bound, documented chord with no handler anywhere: the breakpoint the user set was never set.
            KeyEvent.KEYCODE_F9 -> { keyRan("debug.toggleBreakpoint"); toggleBreakpoint(); return true }
            // F11 AND SHIFT+F11 ARE debug.step AND debug.return, AND KEYCODE_F11 EXISTED ONLY IN DebugKeys.kt, which is
            // consulted only while a pdb session is live - so outside a session the two chords were dead. They now call
            // pdbKey, the commands' own function, and pdbKey already names the state when there is no session
            // ("Not debugging. Ctrl+F5 starts pdb") instead of doing nothing.
            KeyEvent.KEYCODE_F11 -> { keyRan(if (event.isShiftPressed) "debug.return" else "debug.step"); pdbKey(if (event.isShiftPressed) "r" else "s"); return true }
        }
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && multiKey(event)) return true
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_TAB &&
            !event.isCtrlPressed && !event.isAltPressed && snippetTab(event.isShiftPressed)) return true
        // TAB AND SHIFT+TAB ON A SELECTION. The editor used to fall through whenever text was selected, so the
        // one gesture every code editor has - select a block, Tab, the block moves in - did nothing, and the
        // $TM_SELECTED_TEXT this file now fills in a snippet context could never be used. A snippet session
        // keeps its claim on Tab (the line above). A multi-caret edit is left to the editor's own batch path:
        // taking Tab here would indent the primary selection and leave the extra carets where they were.
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_TAB &&
            !event.isCtrlPressed && !event.isAltPressed && snippetSession == null) {
            // editor is CodeEditor? (ed1/ed2 are typed that way), and indentSelection takes a KpEditor because it
            // writes through the editor's own text indexer. The cast is the same one this file already makes for the
            // git marks, and the multi-caret guard stays where it was: a plain CodeEditor never reaches here.
            val ed0 = editor as? KpEditor
            if (ed0 != null && ed0.cursor.isSelected && ed0.extras.isEmpty()) {
                indentSelection(ed0, event.isShiftPressed); return true
            }
        }
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_TAB &&
            !event.isCtrlPressed && !event.isAltPressed && !event.isShiftPressed && !IndentStyle.insertSpaces) {
            (editor as? KpEditor)?.let { ed -> if (!ed.cursor.isSelected) { ed.type(IndentStyle.unit); return true } }
        }
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_ESCAPE) snippetSession = null
        if (hoverText.isNotEmpty() && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_ESCAPE) { hoverText = ""; return true }
        if (showSettingsUi && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_ESCAPE) { closeSettings(); return true }
        if (focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_SPACE && event.isCtrlPressed) {
            editor?.getComponent(io.github.rosemoe.sora.widget.component.EditorAutoCompletion::class.java)?.requireCompletion()
            return true
        }
        if (sigText.isNotEmpty() && focus == Focus.EDITOR && event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_ESCAPE) { sigText = ""; sigSeq++ }
        // CTRL+J TOGGLES THE PANEL AND CTRL+SHIFT+J JOINS LINES, AND THIS BRANCH USED TO ANSWER BOTH. It asked only
        // whether Ctrl was down, so the shifted chord never reached the arm below that runs edit.joinLines: the panel
        // toggled and the lines stayed apart. Shift is excluded here for the same reason Ctrl+W excludes it above.
        if (event.keyCode == KeyEvent.KEYCODE_J && event.isCtrlPressed && !event.isShiftPressed && focus != Focus.PALETTE) {
            if (event.action == KeyEvent.ACTION_DOWN) { keyRan("view.togglePanel"); togglePanel() }
            return true
        }
        // THE SETTINGS PAGE IS MODAL, AND A KEY IT DOES NOT USE IS REFUSED OUT LOUD. Esc closes it (above) and the chords
        // that open another surface still run (above), so what reaches here is a key that would otherwise have been typed
        // into a document nobody can see, or dropped in silence. Saying so is the difference between a refusal and a lie.
        if (showSettingsUi && event.action == KeyEvent.ACTION_DOWN && !event.isCtrlPressed && !event.isAltPressed) {
            keyEaten("settings", event)
            say("settings.modal", "Settings is open - Esc closes it")
            return true
        }
        if (event.keyCode == KeyEvent.KEYCODE_GRAVE && event.isCtrlPressed && event.isShiftPressed) {
            if (event.action == KeyEvent.ACTION_DOWN) newTerminal()
            return true
        }
        if (focus == Focus.TERMINAL) {
            val tk = TermKeys.classify(event.keyCode, event.isCtrlPressed, event.isShiftPressed)
            if (tk != null) {
                if (event.action == KeyEvent.ACTION_DOWN) when (tk) {
                    TermKey.NEXT -> switchTerminal(1)
                    TermKey.PREV -> switchTerminal(-1)
                    TermKey.CLOSE -> closeTerminal()
                }
                return true
            }
        }
        if (event.keyCode == KeyEvent.KEYCODE_GRAVE && event.isCtrlPressed) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                // TWO CHORDS ON ONE KEY AND ONLY ONE OF THEM WAS ANSWERED. Ctrl+backtick toggles the terminal and
                // Ctrl+Shift+backtick is advertised as Terminal: New Terminal; this branch asked only whether Ctrl was
                // down, so the shifted chord toggled the panel and the new-terminal command never ran. Same shape as
                // the W branch below, and neither was on the list the check was written from - which is the argument
                // for the check.
                if (event.isShiftPressed) { keyRan("terminal.new"); newTerminal() } else { keyRan("view.toggleTerminal"); toggleTerminal() }
            }
            return true
        }
        if (focus == Focus.TERMINAL) {
            // THE APP'S CHORDS COME FROM THE TABLE, NOT FROM A LIST OF KEYCODES IN THIS BRANCH.
            //
            // This route used to hold two hand-written lists: five debug keys when the band was up, and TermKeys.appChord's
            // four chords, which together were the entire set of app chords a terminal would let through. Everything else a
            // shell happened to share a key with died there, and it died silently: Ctrl+P in the terminal ran nothing, and
            // the same silence was measured for Ctrl+Shift+P from the Git palette. A list of five can always be widened,
            // which is exactly the problem - each widening was a new keycode case in a route that decides by keycode rather
            // than by what the table says the chord is for.
            //
            // Keymap.SURFACE_SCOPED is that decision, written once beside the other scope, and ChordScope.surface reads it.
            // The terminal keeps every chord a shell reads (Ctrl+C is SIGINT and stays with the PTY) and gives back the ones
            // the app has reserved. runCmdId is the same runner the panel and tree routes use, so a chord that runs from a
            // pane runs from here by the same path, and `keymap run=<id>` names it.
            if (event.action == KeyEvent.ACTION_DOWN) {
                val chord = KeyBridge.input(event)?.toChord()?.toString()
                val sid = if (chord == null) null else ChordScope.surface(true, chord, keymap.bindings)
                if (sid != null) { keyRan(sid); runCmdId(sid); return true }
            }
        }
        if (focus == Focus.TERMINAL) {
            if (event.action == KeyEvent.ACTION_DOWN) term?.onKey(event)
            return true
        }
        if (focus == Focus.PALETTE) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                // A GLOBAL CHORD IS ANSWERED FROM THE LIST TOO. Every key that arrives while the palette, a picker or an
                // answer list is open was handed to paletteKey and consumed there, so a chord pressed with a list on
                // screen ran nothing at all: pressing Find References again after reading the first answer - which is
                // what a person does - produced one `palette key` line and no request, and from the outside that looked
                // like a client that had stopped answering on the second request of a session. Measured on the device:
                // F14-REFS-SAME and F14-REFS-NONE both reported no op=refs line after their chord, with the palette's
                // own key line present for both.
                //
                // The palette's own commands and the text prompts keep their keys: re-running palette.files from inside
                // the palette would reset the query under the user's hands, and a prompt that is collecting a name for a
                // rename must not lose it to a stray chord.
                val gchord = KeyBridge.input(event)?.toChord()?.toString()
                val gid = gchord?.let { Keymap.globalCommand(it, keymap.bindings) }
                if (gid != null && gid != "palette.files" && gid != "palette.commands" && palMode != PalMode.INPUT) {
                    keyRan(gid)
                    goFocus(palReturn)
                    runCmdId(gid)
                    return true
                }
                paletteKey(event)
            }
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
                        keyRan(if (shift) "file.openFolder" else "file.open")
                        if (shift) launchFolderPicker(null) else launchFilePicker()
                        return true
                    }
                    KeyEvent.KEYCODE_P -> { keyRan(if (shift) "palette.commands" else "palette.files"); openPalette(if (shift) PalMode.COMMANDS else PalMode.FILES); return true }
                    // CTRL+SHIFT+D DUPLICATES THE LINE; IT USED TO SELECT THE NEXT OCCURRENCE. This branch ignored Shift,
                    // so the chord bound to edit.duplicateLine ran selectNext: the caret moved under the user's hands and
                    // the line they meant to copy was never copied.
                    //
                    // AND THIS BRANCH IS WHAT MAKES BOTH HALVES RIGHT. The vendored editor's Ctrl handler has
                    // `case KEYCODE_D -> editor.duplicateLine()` (sora-editor .../EditorKeyEventHandler.java:481), so a
                    // plain Ctrl+D reaching the view would duplicate the line where the table says select-next. Claiming
                    // both chords here is what keeps the view's case unreachable - the same shape as Ctrl+Shift+Z above,
                    // which is only redo because this file answers it before the view's shift-blind undo does. Remove
                    // either branch and the view silently does the other thing.
                    KeyEvent.KEYCODE_D -> if (focus == Focus.EDITOR) { keyRan(if (shift) "edit.duplicateLine" else "edit.selectNext"); if (shift) editOp { EditOps.duplicate(it) } else editOp { EditOps.selectNext(it) }; return true }
                    KeyEvent.KEYCODE_L -> if (focus == Focus.EDITOR) { keyRan("edit.selectWholeLines"); selectWholeLines(); return true }
                    KeyEvent.KEYCODE_EQUALS, KeyEvent.KEYCODE_PLUS, KeyEvent.KEYCODE_NUMPAD_ADD -> { keyRan("view.zoomIn"); zoom(2f); return true }
                    KeyEvent.KEYCODE_MINUS, KeyEvent.KEYCODE_NUMPAD_SUBTRACT -> { keyRan("view.zoomOut"); zoom(-2f); return true }
                    KeyEvent.KEYCODE_V -> if (shift && focus == Focus.EDITOR) { keyRan("markdown.preview"); showPreview(); return true }
                    KeyEvent.KEYCODE_M -> if (shift) { keyRan("palette.problems"); openPalette(PalMode.PROBLEMS); return true }
                    KeyEvent.KEYCODE_G -> if (shift) { keyRan("git.status"); openPalette(PalMode.GIT); return true } else { keyRan("goto.line"); gotoText = ""; focus = Focus.GOTO; return true }
                    KeyEvent.KEYCODE_R -> if (shift && focus == Focus.EDITOR) { keyRan("remote.browse"); openPalette(PalMode.REMOTE); return true }
                    KeyEvent.KEYCODE_F -> { keyRan(if (shift) "search.project" else "find.open"); if (shift) openPalette(PalMode.SEARCH) else openFind(false); return true }
                    KeyEvent.KEYCODE_COMMA -> if (focus == Focus.EDITOR) { keyRan("settings.open"); openSettings(); return true }
                    KeyEvent.KEYCODE_PERIOD -> if (focus == Focus.EDITOR) { keyRan("lsp.quickfix"); lspQuickFix(); return true }
                    KeyEvent.KEYCODE_BACKSLASH -> if (shift && focus == Focus.EDITOR) { keyRan("go.bracket"); jumpBracket(); return true } else if (!shift) { keyRan("view.split"); toggleSplit(); return true }
                    KeyEvent.KEYCODE_1 -> if (shift) { keyRan("view.explorerPanel"); showSidePanel(SidePanel.EXPLORER); return true } else { keyRan("view.focusLeft"); focusPane(false); return true }
                    KeyEvent.KEYCODE_2 -> if (shift) { keyRan("view.searchPanel"); showSidePanel(SidePanel.SEARCH); return true } else { keyRan("view.focusRight"); focusPane(true); return true }
                    // THE PANEL ROW IS THE SIDEBAR'S OWN ORDER, AND IT SITS ON THE DIGITS CTRL+1 AND CTRL+2 ALREADY USE.
                    // VS Code's Ctrl+Shift+E/F/G/D are taken here - E focuses the tree, F and G open the search and git
                    // palettes, D duplicates the line - so the five panels take the position of the section in the
                    // sidebar (Explorer, Search, Git, Run, Devices), which is a mnemonic a user can see on screen. The
                    // arms are in this when, which has already tested ctrl && !alt, so each one only has to read shift.
                    KeyEvent.KEYCODE_3 -> if (shift) { keyRan("view.gitPanel"); showSidePanel(SidePanel.GIT); return true }
                    KeyEvent.KEYCODE_4 -> if (shift) { keyRan("view.runPanel"); showSidePanel(SidePanel.RUN); return true }
                    KeyEvent.KEYCODE_5 -> if (shift) { keyRan("view.devicesPanel"); showSidePanel(SidePanel.DEVICES); return true }
                    KeyEvent.KEYCODE_SLASH -> if (focus == Focus.EDITOR) { keyRan("edit.toggleComment"); toggleCommentHere(); return true }
                    KeyEvent.KEYCODE_ENTER -> if (focus == Focus.EDITOR) { keyRan(if (shift) "edit.insertLineAbove" else "edit.insertLineBelow"); editOp { EditOps.insertLine(it, !shift) }; return true }
                    KeyEvent.KEYCODE_K -> if (shift && focus == Focus.EDITOR) { keyRan("edit.deleteLine"); editOp { EditOps.deleteLines(it) }; return true }
                    KeyEvent.KEYCODE_RIGHT_BRACKET -> if (focus == Focus.EDITOR) { if (shift) unfoldHere() else editOp { IndentCaret.apply(it, false); syncCaretStatus(it) }; return true }
                    KeyEvent.KEYCODE_LEFT_BRACKET -> if (focus == Focus.EDITOR) { if (shift) foldHere() else editOp { IndentCaret.apply(it, true); syncCaretStatus(it) }; return true }
                    KeyEvent.KEYCODE_H -> { keyRan(if (shift) "search.replaceInFiles" else "find.replace"); if (shift) startReplace(false) else openFind(true); return true }
                    KeyEvent.KEYCODE_B -> { keyRan("view.toggleSidebar"); toggleSidebar(); return true }
                    KeyEvent.KEYCODE_E -> if (shift) { keyRan("view.explorerTree"); focusTree(); return true } else if (focus != Focus.PALETTE) { keyRan("palette.recent"); showRecentFiles(); return true }
                    KeyEvent.KEYCODE_N -> { keyRan("file.new"); newDoc(); return true }
                    KeyEvent.KEYCODE_S -> { keyRan(if (shift) "file.saveAs" else "file.save"); save(shift); return true }
                    // THE SHIFTED CHORD IS A DIFFERENT COMMAND, AND THIS BRANCH NEVER ASKED. Ctrl+W closes the active tab
                    // and Ctrl+Shift+W is advertised as Terminal: Close Terminal; the branch ran tab.close for both, so
                    // the advertised command could not run from the keyboard at all. Its siblings in this when (S, H, E,
                    // T, TAB) all read `shift`; this was the one that did not.
                    KeyEvent.KEYCODE_W -> if (shift) { keyRan("terminal.close"); closeTerminal(); return true } else { keyRan("tab.close"); closeActive(); return true }
                    KeyEvent.KEYCODE_T -> if (shift) { keyRan("file.reopenClosed"); reopenClosed(); return true }
                    // CTRL+SHIFT+J IS edit.joinLines. Ctrl+J itself is the panel toggle and is answered above the when;
                    // this arm is what the shifted chord reaches once that branch stops claiming it.
                    KeyEvent.KEYCODE_J -> if (shift && focus == Focus.EDITOR) { keyRan("edit.joinLines"); editOp { EditOps.joinLines(it) }; return true }
                    KeyEvent.KEYCODE_TAB -> { keyRan(if (shift) "tab.prev" else "tab.next"); switchBy(if (shift) -1 else 1); return true }
                    // CTRL+SHIFT+Z IS edit.redo AND IT RAN undo. The vendored editor's Ctrl handler has
                    // `case KEYCODE_Z -> editor.undo()` with no shift check (sora-editor .../EditorKeyEventHandler.java:473),
                    // so the chord bound to edit.redo undid the user's last edit. Shift is answered here; plain Ctrl+Z is
                    // left to fall through to that same handler, which is where undo lives.
                    KeyEvent.KEYCODE_Z -> if (shift && focus == Focus.EDITOR) { keyRan("edit.redo"); editor?.redo(); return true }
                    // CTRL+Y AND CTRL+SHIFT+Y WERE BOUND, LISTED, AND DEAD. Neither had a case anywhere in the app: Ctrl+Y
                    // is edit.redo and Ctrl+Shift+Y is lsp.typeDefinition in the DEFAULTS table, and a default single-chord
                    // binding never reaches the keymap dispatcher (see reloadKeymap), so the table entry was the only place
                    // they existed. Both call what their Cmd calls, so the chord and the palette are one path.
                    KeyEvent.KEYCODE_Y -> if (focus == Focus.EDITOR) { keyRan(if (shift) "lsp.typeDefinition" else "edit.redo"); if (shift) lspTypeDefinition() else editor?.redo(); return true }
                }
            }
            if (alt && !ctrl && focus == Focus.EDITOR) {
                when (event.keyCode) {
                    KeyEvent.KEYCODE_Z -> { keyRan("view.toggleWrap"); toggleWrap(); return true }
                    KeyEvent.KEYCODE_O -> { keyRan("go.outline"); outline(); return true }
                    KeyEvent.KEYCODE_F -> if (shift) { keyRan("lsp.format"); lspFormat(); return true }
                    KeyEvent.KEYCODE_H -> { keyRan("lsp.hover"); hoverAtCursor(); return true }
                    KeyEvent.KEYCODE_P -> { openPalette(PalMode.RFILES); return true }
                    // ALT+L IS SELECT LINE NOW: the two chords swapped when main put Ctrl+L on Select Whole Lines. The
                    // Alt branch keeps the command reachable rather than dropping it from the keyboard.
                    KeyEvent.KEYCODE_L -> { keyRan("edit.selectLine"); editOp { EditOps.selectLine(it) }; return true }
                    KeyEvent.KEYCODE_E -> { toggleRemoteTree(); return true }
                    KeyEvent.KEYCODE_D -> { keyRan(if (shift) "edit.duplicateSelection" else "git.diff"); if (shift) editOp { EditOps.duplicateSelection(it) } else openDiffView(); return true }
                    KeyEvent.KEYCODE_E -> { keyRan("remote.tree"); toggleRemoteTree(); return true }
                    KeyEvent.KEYCODE_D -> { keyRan(if (shift) "edit.duplicateSelection" else "git.diff"); if (shift) editOp { EditOps.duplicateSelection(it) } else openDiffView(); return true }
                    // TRIM TRAILING WHITESPACE IS A WHOLE-FILE EDIT AND IT IS NOT ON THE SORT/CASE ROW. Those three
                    // change the meaning of the text a user is reading; this one removes characters that are invisible
                    // and cannot be seen to have gone, which is why it takes a chord while sort and case do not.
                    KeyEvent.KEYCODE_T -> if (shift) { keyRan("edit.trimTrailing"); editOp { val n = EditOps.trimTrailing(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") }; return true }
                    KeyEvent.KEYCODE_G -> { openPalette(PalMode.RGREP); return true }
                    KeyEvent.KEYCODE_A -> if (shift) { keyRan("edit.toggleBlockComment"); toggleBlockCommentHere(); return true }
                    KeyEvent.KEYCODE_DPAD_UP -> { keyRan(if (shift) "edit.duplicateUp" else "edit.moveLineUp"); if (shift) editOp { EditOps.duplicateUp(it) } else editOp { EditOps.moveLines(it, -1) }; return true }
                    KeyEvent.KEYCODE_DPAD_DOWN -> { keyRan(if (shift) "edit.duplicateLine" else "edit.moveLineDown"); if (shift) editOp { EditOps.duplicate(it) } else editOp { EditOps.moveLines(it, 1) }; return true }
                }
            }
            // THE CHORD IS Ctrl+Alt+T AND NOTHING ELSE. Without the shift test this branch also answered
            // Ctrl+Shift+Alt+T, which no table advertises: Shift+Alt+T is "Edit: Trim Trailing Whitespace" (line 753) and
            // the handler above answers it, so the shifted control chord was a third meaning nobody wrote down. The
            // checker reds a T branch that does not test shift for exactly that reason, and it was right.
            if (ctrl && alt && !shift && event.keyCode == KeyEvent.KEYCODE_T) { keyRan("view.cycleTheme"); cycleTheme(); return true }
            if (ctrl && alt && event.keyCode == KeyEvent.KEYCODE_S) { keyRan("file.saveAll"); saveAll(); return true }
            if (ctrl && alt && event.keyCode == KeyEvent.KEYCODE_W) { keyRan("file.closeOthers"); closeTabs(true); return true }
            if (ctrl && alt && !shift && event.repeatCount == 0 && event.keyCode == KeyEvent.KEYCODE_RIGHT_BRACKET && focus == Focus.EDITOR) { keyRan("go.encloseBrackets"); selectEnclosingBrackets(); return true }
            if (alt && !ctrl && event.keyCode in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9) {
                val idx = event.keyCode - KeyEvent.KEYCODE_1
                if (idx < docs.size) { active = idx }
                return true
            }
            // The Alt chords that the menu and the shortcut list advertise are handled only when the focus is the
            // editor, and the tree and the panel swallow every alt key (remoteTreeKey returns on one, and its caller
            // returns true anyway). So Alt+E opens the server folder, moves the focus into the tree it just opened,
            // and the Alt+G the menu advertises does nothing at all. These three chords act on the server, not on the
            // document, so they are handled whatever the focus is; the editor-only ones (Alt+Z/O/H/D, Alt+Up/Down)
            // stay where they are.
            if (alt && !ctrl && focus != Focus.EDITOR) {
                when (event.keyCode) {
                    KeyEvent.KEYCODE_G -> { openPalette(PalMode.RGREP); return true }
                    KeyEvent.KEYCODE_P -> { openPalette(PalMode.RFILES); return true }
                    KeyEvent.KEYCODE_E -> { keyRan("remote.tree"); toggleRemoteTree(); return true }
                }
            }
            // A GLOBAL CHORD IS ANSWERED WHEREVER THE FOCUS IS, AND AN EDITOR CHORD IS NOT.
            //
            // The panel and the tree used to be a wall: every key that no earlier branch claimed was consumed by
            // panelKey/treeKey and nothing said why, so Ctrl+Shift+Y in the Git panel ran nothing and logged only
            // `result=none` - it died because no decision had been made about it, which is worse than a decision that
            // says no. The decision is now ChordScope.route, read from the same table the row reads: a chord whose
            // scope is global runs through the command table the palette uses, and an editor-scoped chord is left to
            // the pane, because it needs a caret the pane does not have.
            if (focus == Focus.PANEL || focus == Focus.TREE) {
                val chord = KeyBridge.input(event)?.toChord()?.toString()
                if (chord != null && ChordScope.route(true, chord, keymap.bindings) == ChordScope.Route.RUN_GLOBAL) {
                    val gid = Keymap.globalCommand(chord, keymap.bindings)!!
                    keyRan(gid)
                    // THE SUBJECT OF A GLOBAL RUN IS NAMED, NOT ASSUMED. With no document open, the tree's selection is
                    // what the chord runs, and it is opened first so the run has a buffer to act on; the pending id is
                    // drained by openUri when the document lands. A folder or an empty selection falls through to the
                    // command itself, which refuses with its own sentence rather than running something nobody chose.
                    if ((gid == "run.start" || gid == "debug.start") && docs.getOrNull(active) == null) {
                        val row = workspace?.let { ws -> ws.rows.getOrNull(ws.selected) }
                        if (row != null && !row.entry.isDir) {
                            say(if (gid == "run.start") "run.treefile" else "debug.treefile",
                                "Running ${row.entry.name} (tree selection)")
                            pendingRunCmd = gid
                            openUri(row.entry.uri)
                            return true
                        }
                    }
                    runCmdId(gid)
                    return true
                }
                // A BOUND CHORD THE PANE KEEPS SAYS SO. It needs a caret, so the pane cannot run it - and before this
                // line the only trace was panelKey's `result=none`, which does not distinguish a chord that was
                // deliberately left to the pane from one nobody ever bound. An instrument only: Log.i, nothing shown.
                if (chord != null) Keymap.boundCommand(chord, keymap.bindings)?.let {
                    android.util.Log.i("KeyPort", "keymap pane-keeps chord=$chord cmd=$it why=editor-scope")
                }
            }
            if (focus == Focus.PANEL) { if (!panelVisible()) goFocus(Focus.EDITOR) else { panelKey(event); return true } }
            if (focus == Focus.TREE && !treeVisible()) goFocus(Focus.EDITOR)
            else if (focus == Focus.TREE) { if (showRemoteTree && remoteTree != null) remoteTreeKey(event) else treeKey(event); return true }
        }
        if (focus == Focus.TREE || focus == Focus.PANEL) return true
        return super.dispatchKeyEvent(event)
    }

    /** Host half of the phone link: a room with a 6-digit code; several devices, each with its own access level. */
    private val linkHostLazy = lazy { LinkHost(this, { ensureLinkPane() }, linkProjectIO) { msg -> hoverText = msg }.also { it.mirror = linkMirror } }
    private val linkHost by linkHostLazy

    /** Project mode: the guest sees this window and its touches and keys are played into it as if typed here. */
    private val linkMirror = object : LinkHost.Mirror {
        private var tDown = 0L
        override fun snapshot(maxW: Int): android.graphics.Bitmap? {
            val v = window.decorView
            if (v.width <= 0 || v.height <= 0) return null
            val s = if (v.width > maxW) maxW.toFloat() / v.width else 1f
            val bmp = android.graphics.Bitmap.createBitmap((v.width * s).toInt().coerceAtLeast(1), (v.height * s).toInt().coerceAtLeast(1), android.graphics.Bitmap.Config.ARGB_8888)
            val c = android.graphics.Canvas(bmp)
            c.scale(s, s)
            v.draw(c)
            return bmp
        }
        override fun touch(action: Int, x: Float, y: Float) {
            val v = window.decorView
            val now = android.os.SystemClock.uptimeMillis()
            if (action == android.view.MotionEvent.ACTION_DOWN) tDown = now
            val ev = android.view.MotionEvent.obtain(tDown, now, action, x.coerceIn(0f, 1f) * v.width, y.coerceIn(0f, 1f) * v.height, 0)
            ev.source = android.view.InputDevice.SOURCE_TOUCHSCREEN
            v.dispatchTouchEvent(ev)
            ev.recycle()
        }
        override fun key(action: Int, code: Int, meta: Int) {
            val now = android.os.SystemClock.uptimeMillis()
            dispatchKeyEvent(KeyEvent(now, now, action, code, 0, meta))
        }
        override fun text(s: String) {
            // Characters the virtual keymap has no key for (Arabic, emoji, accents) are committed as text to the focused view, never dropped.
            val map = android.view.KeyCharacterMap.load(android.view.KeyCharacterMap.VIRTUAL_KEYBOARD)
            var i = 0
            val pending = StringBuilder()
            fun flush() {
                if (pending.isEmpty()) return
                val v = window.currentFocus
                val ic = v?.onCreateInputConnection(android.view.inputmethod.EditorInfo())
                if (ic != null) ic.commitText(pending.toString(), 1)
                else android.util.Log.w("KeyPort", "link-text: no focused input for ${pending.length} chars")
                pending.setLength(0)
            }
            while (i < s.length) {
                val cp = s.codePointAt(i)
                val str = String(Character.toChars(cp))
                i += Character.charCount(cp)
                val evs = if (cp < 0x80) map.getEvents(str.toCharArray()) else null
                if (evs != null) { flush(); for (e in evs) dispatchKeyEvent(e) } else pending.append(str)
            }
            flush()
        }
    }
    private var linkAccessDefault by mutableStateOf("terminal")

    /** The linked phone shares the host's own terminal session - never a separate one - so open one when none exists. */
    private fun ensureLinkPane(): TerminalPane? {
        if (term == null) { terms.add(newPane()); termIdx = 0 }
        termOpen = true
        return term
    }

    /** Opening the room asks which access joining devices get; the default comes from Settings. */
    private fun toggleLinkPairing() {
        if (linkHost.running) { linkHost.stop(); return }
        showList(listOf(
            PRow("Terminal: guest types in the host terminal" + if (linkAccessDefault != "full") " (default)" else "") { linkHost.start(LinkProtocol.ACCESS_TERMINAL) },
            PRow("Project (same screen as host)" + if (linkAccessDefault == "full") " (default)" else "") { linkHost.start(LinkProtocol.ACCESS_FULL) },
        ), "New devices join in which mode?")
    }

    /** The room's device list: view each linked device, change its access, or kick it. */
    private fun showLinkedDevices() {
        if (!linkHost.running) { say("link.noroom", "No room is open - pair devices first"); return }
        val devs = linkHost.devices()
        if (devs.isEmpty()) { say("link.nodev", "No devices linked. Room code: ${linkHost.code}"); return }
        showList(devs.map { (id, name, level) ->
            PRow("$name - " + (if (level == LinkProtocol.ACCESS_FULL) "Project" else "Terminal")) {
                showList(listOf(
                    PRow("Terminal mode") { linkHost.setAccess(id, LinkProtocol.ACCESS_TERMINAL); showLinkedDevices() },
                    PRow("Project mode (same screen as host)") { linkHost.setAccess(id, LinkProtocol.ACCESS_FULL); showLinkedDevices() },
                    PRow("Kick from the room") { linkHost.kick(id); toast("Device kicked") },
                ), name)
            }
        }, "Linked devices (room ${linkHost.code})")
    }

    /** Project files for fully-trusted linked devices: the open local folder, or the server folder over SFTP. */
    private val linkProjectIO = object : LinkHost.ProjectIO {
        private fun badPath(path: String) = path.startsWith("/") || path.split('/').any { it == ".." }
        private fun remote(): Boolean = remoteFs.cwd.isNotEmpty()

        /** Walk the open SAF folder segment by segment; null when any segment is missing. */
        private fun walk(path: String): Entry? {
            val ws = workspace ?: return null
            var docId = ws.rootDocId
            var parentPath = ""
            var found: Entry? = null
            for (seg in path.split('/')) {
                val e = ws.list(docId, parentPath).firstOrNull { it.name == seg } ?: return null
                found = e; docId = e.docId; parentPath = e.path
            }
            return found
        }

        override fun list(path: String): String {
            if (badPath(path)) return "!bad path"
            val ws = workspace
            return when {
                ws != null -> runCatching {
                    val (docId, parentPath) = if (path.isEmpty())
                        ws.rootDocId to ""
                    else {
                        val e = walk(path) ?: return "!no such folder: $path"
                        if (!e.isDir) return "!not a folder: $path"
                        e.docId to e.path
                    }
                    ws.list(docId, parentPath).sortedWith(compareBy({ !it.isDir }, { it.name }))
                        .joinToString("\n") { (if (it.isDir) "d\t" else "f\t") + it.name }
                }.getOrElse { "!error: ${it.javaClass.simpleName}" }
                remote() -> runCatching {
                    val base = if (path.isEmpty()) remoteFs.cwd else remoteFs.cwd.trimEnd('/') + "/" + path
                    remoteFs.list(base).sortedWith(compareBy({ !it.isDir }, { it.name }))
                        .joinToString("\n") { (if (it.isDir) "d\t" else "f\t") + it.name }
                }.getOrElse { "!error: ${it.javaClass.simpleName}" }
                else -> "!no project is open on the host"
            }
        }

        override fun read(path: String): String {
            if (badPath(path) || path.isEmpty()) return "!bad path"
            return when {
                workspace != null -> {
                    val e = walk(path) ?: return "!no such file: $path"
                    if (e.isDir) return "!not a file: $path"
                    runCatching {
                        contentResolver.openInputStream(e.uri)?.use { inp ->
                            val bytes = inp.readBytes()
                            if (bytes.size > 400_000) return "!file too large for the link (${bytes.size} bytes)"
                            String(bytes, Charsets.UTF_8)
                        } ?: "!cannot read $path"
                    }.getOrElse { "!error: ${it.javaClass.simpleName}" }
                }
                // The link frame cap is 1 MB: keep linked reads well under it (the SAF branch uses 400 KB).
                remote() -> runCatching {
                    val p = remoteFs.cwd.trimEnd('/') + "/" + path
                    if (remoteFs.size(p) > 700_000) "!file too large for the link" else remoteFs.read(p)
                }.getOrElse { "!error: ${it.javaClass.simpleName}" }
                else -> "!no project is open on the host"
            }
        }

        override fun write(path: String, content: String): String {
            if (badPath(path) || path.isEmpty()) return "!bad path"
            val ws = workspace
            return when {
                ws != null -> {
                    val segs = path.split('/')
                    val parentPath = segs.dropLast(1).joinToString("/")
                    val uri = runCatching {
                        walk(path)?.takeIf { !it.isDir }?.uri ?: run {
                            val parent = if (parentPath.isEmpty())
                                ws.rootDocId
                            else (walk(parentPath)?.takeIf { it.isDir } ?: return "!no such folder in $path").docId
                            ws.create(parent, segs.last(), false) ?: return "!cannot create $path"
                        }
                    }.getOrElse { return "!error: ${it.javaClass.simpleName}" }
                    // A PAIRED DEVICE MUST NOT WIN OVER THE HOST'S OWN TAB, nor over a file that moved under it. Same
                    // question as the save path, one deliberate difference: the bridge has no second press to arm, so
                    // it is a single yes or no, and a tab with no baseline cannot answer "changed" - the write goes
                    // ahead and the link-write line records it. The rule itself is pure and lives in LinkWrite.
                    val refusal = runCatching {
                        val cur = contentResolver.openInputStream(uri)?.use { LargeOpen.readCapped(it) }
                        if (cur == null) null else {
                            val curLen = runCatching { contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: 0L }.getOrNull() ?: 0L
                            val tab = runOnUiThreadResult { docs.firstOrNull { it.uri?.toString() == uri.toString() } }
                            val why = LinkWrite.reason(tab?.dirty == true, tab?.contentHash, tab?.contentSize ?: 0, tab?.fileLength ?: 0,
                                ContentHash.of(cur), cur.size, curLen)
                            if (why == null) null else {
                                val name = tab?.name ?: segs.last()
                                // THE HOST IS TOLD TOO. A guest refused in silence retries; a host told their phone was
                                // refused knows someone is writing to their project. The status line is the channel the
                                // app already speaks on, so this is a sentence, not new plumbing.
                                runOnUiThread { say("link.write-refused", LinkWrite.hostSays(why, name)) }
                                LinkWrite.guestSays(why)
                            }
                        }
                    }.getOrNull()
                    if (refusal != null) return refusal
                    runCatching {
                        contentResolver.openOutputStream(uri, "wt")?.use { it.write(content.toByteArray(Charsets.UTF_8)) } ?: return "!cannot write $path"
                        "ok"
                    }.getOrElse { "!error: ${it.javaClass.simpleName}" }
                }
                remote() -> runCatching { remoteFs.write(remoteFs.cwd.trimEnd('/') + "/" + path, content); "ok" }.getOrElse { "!error: ${it.javaClass.simpleName}" }
                else -> "!no project is open on the host"
            }
        }
    }

    /**
     * Loopback self-test for the QA gate, one log line per check:
     * link-selftest (pairing + encrypted screen stream), link-share (the linked device drives the host's
     * own session in the host's project directory), link-multi (two devices; access changes apply live),
     * link-crypto (a bad HMAC proof is rejected), link-revoke (a kicked device cannot rejoin on the old
     * code) and link-lockout (five wrong codes lock new joins for a minute).
     */
    private fun linkSelfTest() {
        Thread {
            val wasRunning = linkHost.running
            val prevAccess = linkHost.roomAccess
            try {
                runCatching { linkHost.stop() }
                Thread.sleep(300)
                linkHost.start(LinkProtocol.ACCESS_TERMINAL)
                Thread.sleep(600)
                val addr = "127.0.0.1"  // the room always listens on loopback too
                data class Pipe(val sock: java.net.Socket, val sec: LinkCrypto.Secure?, val rawR: java.io.DataInputStream, val rawW: java.io.DataOutputStream, val helloType: Int, val helloPayload: ByteArray)

                fun dial(c: String, goodAuth: Boolean = true): Pipe {
                    val sk = java.net.Socket(addr, LinkProtocol.DEFAULT_PORT)
                    sk.soTimeout = 2000
                    val w = LinkProtocol.writer(sk.getOutputStream())
                    val r = LinkProtocol.reader(sk.getInputStream())
                    val kp = LinkCrypto.newKeyPair()
                    val myPub = LinkCrypto.pubB64(kp)
                    LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO, LinkProtocol.encodeHello(myPub))
                    val (t, payload) = LinkProtocol.readFrame(r)
                    if (t != LinkProtocol.T_HELLO_OK) return Pipe(sk, null, r, w, t, payload)
                    val (_, _, hostPub) = LinkProtocol.decodeHelloOk(payload)
                    val key = LinkCrypto.sessionKey(kp, hostPub)
                    val proof = LinkCrypto.confirm(key, "client", c, myPub, hostPub)
                    if (!goodAuth) proof[0] = (proof[0] + 1).toByte()
                    LinkProtocol.writeFrame(w, LinkProtocol.T_AUTH, proof)
                    if (!goodAuth) return Pipe(sk, null, r, w, t, payload)
                    val (at, ap) = try { LinkProtocol.readFrame(r) } catch (e: java.io.IOException) { return Pipe(sk, null, r, w, -1, payload) }
                    if (at != LinkProtocol.T_AUTH || !ap.contentEquals(LinkCrypto.confirm(key, "host", c, myPub, hostPub)))
                        return Pipe(sk, null, r, w, -1, payload)
                    return Pipe(sk, LinkCrypto.Secure(w, r, key, false), r, w, t, payload)
                }

                // Wait for a frame that satisfies [want]. A 6 s deadline that passes without it logs an explicit
                // stall naming the step, so a hang shows up as a failure instead of being retried away silently.
                fun await(sec: LinkCrypto.Secure?, step: String, want: (Int, ByteArray) -> Boolean): Boolean {
                    if (sec == null) {
                        android.util.Log.e("KeyPort", "link-selftest FAILED: stalled at $step (no session)")
                        return false
                    }
                    val until = android.os.SystemClock.uptimeMillis() + 6000
                    while (android.os.SystemClock.uptimeMillis() < until) {
                        val (tt, payload) = try { sec.readFrame() } catch (_: java.net.SocketTimeoutException) { continue }
                            catch (e: java.io.IOException) {
                                android.util.Log.e("KeyPort", "link-selftest FAILED: stalled at $step (${e.javaClass.simpleName})")
                                return false
                            }
                        if (want(tt, payload)) return true
                    }
                    android.util.Log.e("KeyPort", "link-selftest FAILED: stalled at $step")
                    return false
                }

                // LINK1: wrong code rejected, right code links, an encrypted screen frame streams
                var code = linkHost.code
                val wrong = if (code == "000000") "000001" else "000000"
                val bad = dial(wrong); bad.sock.close()
                val c1 = dial(code)
                var gotScreen = false
                await(c1.sec, "link1: no encrypted screen frame within 6s") { tt, _ ->
                    if (tt == LinkProtocol.T_SCREEN) gotScreen = true
                    gotScreen
                }
                val link1 = bad.sec == null && c1.sec != null && gotScreen
                android.util.Log.i("KeyPort", "link-selftest " + (if (link1) "ok" else "FAILED bad=${bad.helloType} sec=${c1.sec != null} screen=$gotScreen"))

                // LINK2: the linked device drives the host's own session in the host's project directory
                // The host shell can still be starting on a fresh install: wait for it before sending the key.
                val shellT0 = android.os.SystemClock.uptimeMillis()
                var shellUp = false
                while (!shellUp && android.os.SystemClock.uptimeMillis() - shellT0 < 20000) {
                    shellUp = term?.let { it.hasShell && it.shellReady } == true
                    if (!shellUp) Thread.sleep(100)
                }
                if (shellUp) android.util.Log.i("KeyPort", "link-selftest shell ready after ${android.os.SystemClock.uptimeMillis() - shellT0} ms")
                else android.util.Log.e("KeyPort", "link-selftest FAILED: stalled at link2: host shell not ready in 20s")
                android.util.Log.i("KeyPort", "link-selftest key sent")
                c1.sec?.writeFrame(LinkProtocol.T_KEY, "echo LINKOK7; pwd\n".toByteArray(Charsets.UTF_8))
                var firstAfterKey = true
                var marker = false
                var cwdSeen = ""
                await(c1.sec, "link2: no screen frame with the LINKOK7 marker and a pwd within 6s") { tt, payload ->
                    if (firstAfterKey) { firstAfterKey = false; android.util.Log.i("KeyPort", "link-selftest first frame after key: type=$tt") }
                    if (tt == LinkProtocol.T_SCREEN) {
                        val text = LinkProtocol.decodeScreen(payload).lines.joinToString("\n")
                        if (text.contains("LINKOK7")) marker = true
                        val pwdLine = text.lines().lastOrNull { it.startsWith("/") && !it.contains("LINKOK7") }?.trim() ?: ""
                        if (pwdLine.startsWith("/")) cwdSeen = pwdLine
                    }
                    marker && cwdSeen.isNotEmpty()
                }
                val wantCwd = term?.linkCwd() ?: ""
                val cwdOk = cwdSeen.isNotEmpty() && (wantCwd.isEmpty() || runCatching { java.io.File(cwdSeen).canonicalPath.startsWith(java.io.File(wantCwd).canonicalPath) }.getOrDefault(cwdSeen.startsWith(wantCwd)))
                android.util.Log.i("KeyPort", "link-share " + (if (marker && cwdOk) "ok" else "FAILED marker=$marker cwd=$cwdSeen want=$wantCwd") + " cwd=" + cwdSeen)

                // LINK3: a second device; terminal-only refused files, promoted reads them, demoted refused again (live access)
                val c2 = dial(code)
                var denied = false; var fullRead = false; var demoted = false
                if (c2.sec != null) {
                    c2.sec.writeFrame(LinkProtocol.T_READ, LinkProtocol.encodeText("settings.json"))
                    await(c2.sec, "link3: a terminal-only device was not refused project files within 6s") { tt, payload ->
                        if (tt == LinkProtocol.T_READ_RES) denied = LinkProtocol.decodePathBody(payload).second.startsWith("!")
                        denied
                    }
                    val devId = linkHost.devices().map { it.first }.maxOrNull() ?: -1
                    linkHost.setAccess(devId, LinkProtocol.ACCESS_FULL)
                    c2.sec.writeFrame(LinkProtocol.T_READ, LinkProtocol.encodeText("settings.json"))
                    await(c2.sec, "link3: a promoted device did not read project files within 6s") { tt, payload ->
                        if (tt == LinkProtocol.T_READ_RES) fullRead = !LinkProtocol.decodePathBody(payload).second.startsWith("!this device is terminal-only")
                        fullRead
                    }
                    linkHost.setAccess(devId, LinkProtocol.ACCESS_TERMINAL)
                    c2.sec.writeFrame(LinkProtocol.T_READ, LinkProtocol.encodeText("settings.json"))
                    await(c2.sec, "link3: a demoted device was not refused again within 6s") { tt, payload ->
                        if (tt == LinkProtocol.T_READ_RES) demoted = LinkProtocol.decodePathBody(payload).second.startsWith("!this device is terminal-only")
                        demoted
                    }
                    val multi = denied && fullRead && demoted && linkHost.linkedCount >= 2
                    android.util.Log.i("KeyPort", "link-multi " + (if (multi) "ok" else "FAILED denied=$denied full=$fullRead demoted=$demoted count=${linkHost.linkedCount}"))

                    // LINK5: kicking rotates the code - the kicked device cannot rejoin on the old one
                    linkHost.kick(devId)
                    Thread.sleep(300)
                    val kicked = dial(code)
                    val revoke = kicked.sec == null
                    kicked.sock.close()
                    android.util.Log.i("KeyPort", "link-revoke " + (if (revoke) "ok" else "FAILED: kicked device rejoined"))
                    code = linkHost.code
                    c2.sock.close()
                } else {
                    android.util.Log.e("KeyPort", "link-multi FAILED: second device could not link")
                    android.util.Log.e("KeyPort", "link-revoke FAILED: skipped")
                }

                // LINK10: Project mode: promoted guest gets T_LEVEL then a JPEG of the host window, its touch/keys are accepted, demotion re-routes it
                run {
                    val c3 = dial(code)
                    var lvlFull = false; var jpeg = false; var jpegBytes = 0; var pong = false; var lvlTerm = false; var scr = false
                    if (c3.sec != null) {
                        val dev3 = linkHost.devices().map { it.first }.maxOrNull() ?: -1
                        linkHost.setAccess(dev3, LinkProtocol.ACCESS_FULL)
                        await(c3.sec, "link10: no T_LEVEL full within 6s") { tt, payload ->
                            if (tt == LinkProtocol.T_LEVEL) lvlFull = LinkProtocol.decodeText(payload).trim() == LinkProtocol.ACCESS_FULL
                            lvlFull
                        }
                        await(c3.sec, "link10: no JPEG window image within 6s") { tt, payload ->
                            if (tt == LinkProtocol.T_IMAGE && payload.size > 4 && (payload[0].toInt() and 0xFF) == 0xFF && (payload[1].toInt() and 0xFF) == 0xD8) {
                                jpeg = true; jpegBytes = payload.size
                                runCatching { java.io.File(getExternalFilesDir(null), "link-mirror.jpg").writeBytes(payload) }
                            }
                            jpeg
                        }
                        c3.sec.writeFrame(LinkProtocol.T_TOUCH, LinkProtocol.encodeTouch(android.view.MotionEvent.ACTION_DOWN, 0.5f, 0.5f))
                        c3.sec.writeFrame(LinkProtocol.T_TOUCH, LinkProtocol.encodeTouch(android.view.MotionEvent.ACTION_UP, 0.5f, 0.5f))
                        c3.sec.writeFrame(LinkProtocol.T_KEYEV, LinkProtocol.encodeKeyEv(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_SHIFT_LEFT, 0))
                        c3.sec.writeFrame(LinkProtocol.T_KEYEV, LinkProtocol.encodeKeyEv(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_SHIFT_LEFT, 0))
                        c3.sec.writeFrame(LinkProtocol.T_PING, ByteArray(0))
                        await(c3.sec, "link10: host dropped the guest after touch/key frames") { tt, _ -> if (tt == LinkProtocol.T_PONG) pong = true; pong }
                        linkHost.setAccess(dev3, LinkProtocol.ACCESS_TERMINAL)
                        await(c3.sec, "link10: no T_LEVEL terminal after demotion within 6s") { tt, payload ->
                            if (tt == LinkProtocol.T_LEVEL) lvlTerm = LinkProtocol.decodeText(payload).trim() == LinkProtocol.ACCESS_TERMINAL
                            lvlTerm
                        }
                        await(c3.sec, "link10: no terminal screen after demotion within 6s") { tt, _ -> if (tt == LinkProtocol.T_SCREEN) scr = true; scr }
                        linkHost.kick(dev3)
                        Thread.sleep(300)
                        code = linkHost.code
                        c3.sock.close()
                    }
                    val ok = lvlFull && jpeg && pong && lvlTerm && scr
                    android.util.Log.i("KeyPort", "link-mirror " + (if (ok) "ok" else "FAILED level=$lvlFull jpeg=$jpeg pong=$pong demoted=$lvlTerm screen=$scr") + " jpegBytes=$jpegBytes")
                }

                // LINK4: a client whose HMAC proof is wrong never gets a session
                val tampered = dial(code, goodAuth = false)
                var cryptoRejected = false
                tampered.sock.soTimeout = 3000
                try { LinkProtocol.readFrame(tampered.rawR) } catch (e: Throwable) { cryptoRejected = true }
                if (!cryptoRejected) cryptoRejected = tampered.sock.isClosed
                tampered.sock.close()
                android.util.Log.i("KeyPort", "link-crypto " + (if (cryptoRejected) "ok" else "FAILED: bad HMAC accepted"))
                c1.sock.close()

                // LINK6: five wrong codes lock new joins for a minute, even with the right code
                repeat(5) { dial(if (linkHost.code == "000000") "000001" else "000000").sock.close() }
                Thread.sleep(300)
                val locked = dial(linkHost.code)
                val lockout = locked.helloType == LinkProtocol.T_HELLO_FAIL
                locked.sock.close()
                android.util.Log.i("KeyPort", "link-lockout " + (if (lockout) "ok" else "FAILED: joins still open after 5 wrong codes"))
                linkHost.stop()
            } catch (e: Throwable) {
                android.util.Log.e("KeyPort", "link-selftest FAILED: ${e.message}")
                runCatching { linkHost.stop() }
            } finally {
                // The self-test stopped the room: put hosting back the way it was.
                if (wasRunning) runCatching { linkHost.start(prevAccess) }
            }
        }.start()
    }

    /** F6 cycles the keyboard focus through every visible part: file tree, editor, terminal (and back). */
    /** The file tree is only a keyboard target while the Files section of the sidebar is showing. */
    private fun treeVisible() = sidebar && sidePanel == SidePanel.EXPLORER

    private fun focusNextPart(dir: Int) {
        val parts = buildList {
            if (treeVisible()) add(Focus.TREE)
            if (panelVisible()) add(Focus.PANEL)
            add(Focus.EDITOR)
            if (termOpen) add(Focus.TERMINAL)
        }
        val i = parts.indexOf(focus).let { if (it < 0) parts.indexOf(Focus.EDITOR) else it }
        goFocus(parts[(i + dir + parts.size) % parts.size])
    }

    private fun goFocus(f: Focus) {
        focus = f
        if (f == Focus.EDITOR) {
            editor?.requestFocus()
            // A chord that opened another mode may have hidden the modifier release from the editor;
            // clear any stuck meta state so plain arrows keep moving the caret.
            editor?.keyMetaStates?.clearMetaStates(android.text.method.MetaKeyKeyListener.META_SHIFT_ON or android.text.method.MetaKeyKeyListener.META_ALT_ON or android.text.method.MetaKeyKeyListener.META_SYM_ON)
        }
        if (f == Focus.TERMINAL) {
            // The handoff starts here, not wherever the claim happens to get started: the pane does not exist yet on a
            // first Ctrl+J, and a later reordering of who calls claimFocus must not move what a row measures. PTY0f reads
            // this line and the pane's 'focus ok' line and subtracts, so the number is the interval a person waits.
            android.util.Log.i("KeyPort", "term: handoff start t=${android.os.SystemClock.uptimeMillis()}")
            term?.claimFocus()
        }
    }

    /**
     * CTRL+` SHOWS OR HIDES THE TERMINAL, WHATEVER THE FOCUS IS. It used to hide the panel only when the focus was
     * already the terminal: with the panel open and the focus anywhere else - the Git panel, the tree, the editor after
     * a tab tap - it set termOpen = true again and moved the focus to the terminal, so the press looked like nothing
     * happened and the editor stayed uncomposed behind the panel. A user who alternated "Ctrl+`, tap the file" could
     * never get out; a restart was the only exit they found.
     *
     * The old shape was a focus toggle, and this layout cannot have one: an open terminal REPLACES the editor column
     * (showTerm, :1808), so "move focus between editor and terminal" has no second half to perform - there is no
     * editor view to focus while the panel is up. It is now the same thing as Ctrl+J, one behaviour for both commands.
     */
    private fun toggleTerminal() = togglePanel()

    /** Ctrl+\: show the current file in a second pane (same text, edits stay in sync); again closes the second pane. */
    /** After recomposition the focused pane may be a new view; give it focus once it exists. */
    private fun refocusEditor() {
        val h = android.os.Handler(android.os.Looper.getMainLooper())
        h.post { editor?.requestFocus() }
        h.postDelayed({ if (focus == Focus.EDITOR) editor?.requestFocus() }, 150)
    }

    private fun toggleSplit() {
        if (splitActive()) { otherDoc = null; focusRight = false; goFocus(Focus.EDITOR); refocusEditor(); return }
        val d = docs.getOrNull(active) ?: return
        otherDoc = d
        focusRight = false
        goFocus(Focus.EDITOR)
        refocusEditor()
    }

    /** Ctrl+1 / Ctrl+2: move the cursor to the left or right pane. The tab bar then belongs to that pane. */
    private fun focusPane(right: Boolean) {
        if (!splitActive()) { say("pane.nosplit", "No split. Ctrl+\\ splits the editor"); return }
        if ((focusRight && splitActive()) == right) { goFocus(Focus.EDITOR); return }
        val cur = docs.getOrNull(active)
        val o = otherDoc ?: return
        val idx = docs.indexOf(o)
        if (idx < 0 || cur == null) return
        active = idx
        otherDoc = cur
        focusRight = right
        snippetSession = null
        goFocus(Focus.EDITOR)
        editor?.requestFocus()
    }

    /** The open local project's real path, when it lives on primary/shared storage (SAF tree URI decode). */
    private fun projectFsPath(): String? {
        val ws = workspace ?: return null
        val docId = runCatching { ws.rootDocId }.getOrNull() ?: return null
        val i = docId.indexOf(':')
        if (i < 0) return null
        val base = when (docId.substring(0, i)) { "primary" -> "/storage/emulated/0"; "home" -> "/storage/emulated/0/Documents"; else -> return null }
        val rel = docId.substring(i + 1)
        val path = if (rel.isEmpty()) base else base + "/" + android.net.Uri.decode(rel)
        return path.takeIf { java.io.File(it).isDirectory }
    }

    private fun openAllFilesSettings() {
        runCatching { startActivity(Intent(android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:$packageName"))) }
            .onFailure { runCatching { startActivity(Intent(android.provider.Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)) } }
    }

    private fun maybeAskAllFiles(force: Boolean) {
        val granted = allFilesGranted()
        if (force) { if (granted) toast("All-files access is on") else openAllFilesSettings(); return }
        if (!AllFilesAccess.shouldAsk(android.os.Build.VERSION.SDK_INT, granted, projectFsPath(), prefs.getBoolean("allfiles_asked", false))) return
        prefs.edit().putBoolean("allfiles_asked", true).apply()
        // A DIALOG OWNS THE WINDOW WHILE IT IS UP, so keys go to it and not to dispatchKeyEvent - which is invisible
        // unless it says so. Two lines bracket the interval a row can subtract, and a dialog that shows and never
        // dismisses is the shape of a window that keeps the keyboard after the user is back in the editor.
        showTrackedDialog("allfiles", android.app.AlertDialog.Builder(this)
            .setTitle("Allow all files access?")
            .setMessage(AllFilesAccess.ASK_MESSAGE)
            .setPositiveButton("Allow") { _, _ -> openAllFilesSettings() }
            .setNegativeButton("Not now", null)
            .create())
    }

    private fun newPane(): TerminalPane = TerminalPane(this, vault, LocalShell.sizeSp(fontSize)).also { p ->
        p.projectPathProvider = { projectFsPath() }
        // Input belongs to the terminal only when the terminal is what the person is looking at. An open Settings overlay draws
        // over the pane while the IME can still be bound to it, so keystrokes typed there must not reach the shell.
        p.ownsFocus = { focus == Focus.TERMINAL && !showSettingsUi }
        p.onNotice = { toast(it) }
        // THE SHELL TELLS THE ACTIVITY IT IS READY, and the run that started it goes in here. Queuing it in the pane's
        // own start buffer would only work on the path that unpacks applets; this covers every way a shell starts.
        p.onShellReady = {
            val cmd = pendingRun
            if (cmd != null) { pendingRun = null; p.sendCommand(cmd) }
        }
        p.onTapped = {
            if (focus == Focus.EDITOR || focus == Focus.TERMINAL || focus == Focus.TREE || focus == Focus.PANEL) {
                focus = Focus.TERMINAL
                getSystemService(android.view.inputmethod.InputMethodManager::class.java)?.let { imm -> p.post { imm.showSoftInput(p, 0); keyboardUp = true } }
            }
        }
    }

    private fun newTerminal() {
        // A terminal opened after the switch is the advice the notice gave, so the notice has done its job.
        termNotice = ""
        terms.add(newPane())
        termIdx = terms.size - 1
        termOpen = true
        goFocus(Focus.TERMINAL)
    }

    private fun switchTerminal(d: Int) {
        if (terms.size < 2) { toast("Only one terminal. Ctrl+Shift+\u0060 opens another"); return }
        termIdx = (termIdx + d + terms.size) % terms.size
        goFocus(Focus.TERMINAL)
    }

    private fun closeTerminal() {
        val t = terms.getOrNull(termIdx) ?: return
        if (debugTerm === t) debugTerm = null
        terms.removeAt(termIdx)
        t.shutdown()
        termIdx = termIdx.coerceIn(0, (terms.size - 1).coerceAtLeast(0))
        if (terms.isEmpty()) {
            // No terminals left: close the panel too. A fresh shell starts the next time it opens.
            termOpen = false
            termNotice = ""
            if (focus == Focus.TERMINAL) goFocus(Focus.EDITOR)
        } else if (focus == Focus.TERMINAL) goFocus(Focus.TERMINAL)
    }

    /**
     * THE USER ASKED TO SEE A DOCUMENT, SO SHOW THE EDITOR COLUMN.
     *
     * In this layout an open terminal REPLACES the editor (showTerm, :1808), so opening a file or tapping its tab while
     * the panel was up changed the active document and nothing on screen: the file was open and invisible, and every
     * chord that needs a caret answered `noeditor` until a restart. "Open this file" and "keep the terminal filling the
     * column" cannot both be honoured, and the file is what the user asked for.
     *
     * HIDING IS A COMPOSITION CHANGE, NOT A TEARDOWN. The panes live in `terms`, and the terminal's AndroidView is
     * composed with `factory = { cur }` and no onRelease (:1917-1922), so leaving the tree detaches the view and
     * nothing else: the PTY, the shell and anything running in it keep going, and the panel comes back with the
     * session when it is shown again. That is the same thing the panel's own Hide button has always done.
     */
    private fun showEditorColumn() {
        if (!termOpen) return
        termOpen = false
        if (focus == Focus.TERMINAL) goFocus(Focus.EDITOR)
    }

    private fun togglePanel() {
        if (termOpen) { termOpen = false; if (focus == Focus.TERMINAL) goFocus(Focus.EDITOR); return }
        // CTRL+J WITH SETTINGS OPEN CLOSES THE OVERLAY FIRST, THEN TAKES THE TERMINAL, AND THE ORDER IS WHAT MAKES IT WORK.
        // Closing the overlay runs SettingsScreen's onDispose, which hands the keyboard back to the pane the panel was
        // opened from and posts its own requestFocus. Claiming the terminal in this same call is overtaken by that posted
        // work - which is how the old shape ended with focus=TERMINAL under a panel that still covered the window, every
        // keystroke dropped by the guard (ownsFocus = focus == TERMINAL && !showSettingsUi, :3688) and nothing on screen
        // saying why. So the chord closes the panel, parks the claim, and the claim runs when the restore has finished.
        if (showSettingsUi) {
            afterSettingsRestore = { claimTerminalAfterSettings() }
            showSettingsUi = false
            return
        }
        termOpen = true; goFocus(Focus.TERMINAL)
    }

    override fun onDestroy() {
        ed1 = null
        ed2 = null
        terms.forEach { it.shutdown() }
        remoteFs.close()
        // Free the room's port and stop advertising; touching linkHost here would lazily start it on the way out.
        if (linkHostLazy.isInitialized()) runCatching { linkHost.stop() }
        super.onDestroy()
    }

    private fun toggleSidebar() {
        val opening = !sidebar
        sidebar = opening
        // "Ctrl+B File tree" is printed on the Welcome page itself, so the chord has to work while that page is up.
        if (opening) clearWelcomeForTree()
        if (!sidebar && (focus == Focus.TREE || focus == Focus.PANEL)) goFocus(Focus.EDITOR)
    }

    private fun focusTree() {
        sidebar = true; sidePanel = SidePanel.EXPLORER   // the tree lives in the Explorer panel: another open panel would hide it while keys still reach it
        if (workspace == null && !(showRemoteTree && remoteTree != null)) launchFolderPicker(null)
        else { clearWelcomeForTree(); goFocus(Focus.TREE) }
    }

    /** Ask for a folder path and open the picker inside it, so the only control left to reach is USE THIS FOLDER. */
    private fun openFolderAtPathPrompt() {
        val preset = projectFsPath() ?: prefs.getString("folder_path", null) ?: "/storage/emulated/0/Documents"
        // THE PRESET IS A STARTING POINT HERE, NOT A NAME TO EDIT, so it opens selected. See promptInput's selectPreset.
        promptInput("Folder path", preset, selectPreset = true) { p -> openFolderAtPath(p) }
    }

    /**
     * The tree URI for a path on the shared volume, or null when the path is not on it. The external storage provider
     * names that volume "primary", so /storage/emulated/0/Documents/KpFlow is primary:Documents/KpFlow.
     */
    private fun treeUriForPath(path: String): Uri? {
        val p = path.trim().trimEnd('/')
        val rel = when {
            p == "/storage/emulated/0" || p == "/sdcard" -> ""
            p.startsWith("/storage/emulated/0/") -> p.removePrefix("/storage/emulated/0/")
            p.startsWith("/sdcard/") -> p.removePrefix("/sdcard/")
            else -> return null
        }
        if (rel.isNotEmpty() && rel.split('/').any { it == ".." || it.isEmpty() }) return null
        val docId = if (rel.isEmpty()) "primary:" else "primary:$rel"
        return runCatching {
            android.provider.DocumentsContract.buildTreeDocumentUri("com.android.externalstorage.documents", docId)
        }.getOrNull()
    }

    private fun openFolderAtPath(path: String) {
        val p = path.trim()
        if (p.isEmpty()) { say("folder.nopath", "No path given"); return }
        val uri = treeUriForPath(p)
        if (uri == null) {
            say("folder.notshared", "Only shared storage is opened here (/storage/emulated/0 or /sdcard): $p")
            return
        }
        prefs.edit().putString("folder_path", p).apply()
        // The picker opens inside the folder; the project still comes back through the SAF callback, so the grant is the
        // same persistable permission every other open takes and nothing about the workspace changes.
        //
        // A DOCUMENT URI INSIDE THE TREE, NOT THE TREE URI. EXTRA_INITIAL_URI is documented for a document URI, and a
        // picker handed a tree URI may quietly fall back to its own root - which is exactly what the landscape flow's
        // first hinge reading saw on 568243d0: the path prompt held /storage/emulated/0/Documents/KpFlow and the picker
        // still opened at the volume root with "Can't use this folder". Both this change and the log line below are one
        // commit and neither proves the other: the log says what was passed and what the picker did with it, and a green
        // run does not establish that the URI form was the cause.
        val launchUri = android.provider.DocumentsContract.buildDocumentUriUsingTree(
            uri, android.provider.DocumentsContract.getTreeDocumentId(uri))
        // THE ONLY PLACE THIS QUESTION CAN BE ANSWERED. The flow already captures logcat, so this line travels with the
        // evidence: the path, the tree URI, the URI actually launched, whether each is a tree URI, and the id the picker
        // is being asked to open.
        android.util.Log.i("KeyPort", "openFolderAtPath path=$p tree=$uri launching=$launchUri " +
            "treeIsTree=${android.provider.DocumentsContract.isTreeUri(uri)} " +
            "launchIsTree=${android.provider.DocumentsContract.isTreeUri(launchUri)} " +
            "launchId=${android.provider.DocumentsContract.getDocumentId(launchUri)}")
        launchFolderPicker(launchUri, "The folder picker could not open at $p")
    }

    /** Folder names with unsaved edits: the tab's bytes belong to the file it came from, so a root switch waits for them. */
    private fun dirtyNames(): List<String> = docs.filter { it.dirty }.map { it.name }

    /**
     * Keyboard-only project switching inside the granted folder. Lists the subfolders of [docId] (the workspace root on
     * the first call), Enter descends, the first row makes the folder the project root, ".." walks back up - and ".." is
     * only offered when there is a parent INSIDE the grant, so this can never climb above what the user granted.
     */
    private fun subfolderPicker(docId: String? = null, path: String = "", parentDocId: String? = null, parentPath: String = "") {
        val ws = workspace ?: run { say("folder.none", "No folder open. Ctrl+Shift+O opens one"); return }
        val root = docId ?: ws.rootDocId
        Thread {
            val kids = runCatching { ws.list(root, path).filter { it.isDir } }.getOrDefault(emptyList())
            runOnUiThread {
                if (workspace !== ws) return@runOnUiThread   // the project changed while this list was loading
                val rows = ArrayList<PRow>()
                rows.add(PRow("Use this folder: /" + (if (path.isEmpty()) ws.name else path)) { switchRoot(ws, root, path) })
                // A CHILD FOLDER IS A ONE-WAY TRIP WITHOUT THIS. The picker opens at the folder the project is on, so from
                // sub/ its top list held one row - "Use this folder: /sub" - and nothing else to press (run 49079409992,
                // dirty-list.xml). The system picker cannot help: it can only hand out the granted tree, and it opens
                // wherever it likes. This row is the way back with no new grant and no second picker: the same tree, the
                // same grant, the folder the user originally opened.
                if (!ws.atGrantedRoot) rows.add(PRow("Back to project root: /" + ws.grantedName) { switchRoot(ws, ws.grantedRootDocId, "") })
                for (e in kids) rows.add(PRow(e.name + "/", stay = true) { subfolderPicker(e.docId, e.path, root, path) })
                if (parentDocId != null) rows.add(PRow("../", stay = true) { subfolderPicker(parentDocId, parentPath) })
                showList(rows, "Subfolders of /" + (if (path.isEmpty()) ws.name else path) + "  -  Enter opens, the first row makes it the project")
            }
        }.start()
    }

    /** Move the workspace root to [docId], a folder inside the same granted tree. Takes no new permission. */
    private fun switchRoot(ws: Workspace, docId: String, path: String) {
        if (docId == ws.rootDocId) { say("folder.same", "Already the project folder"); goFocus(Focus.TREE); return }
        val dirty = dirtyNames()
        if (dirty.isNotEmpty()) {
            // A ROOT SWITCH DOES NOT TOUCH OPEN TABS, but their save targets move under them: an unsaved edit made in the
            // old folder would be written into the new one. Refusing while anything is unsaved keeps every byte where the
            // user put it. The terminal is not part of this reason - a running shell is restarted in the new root, see below.
            say("folder.dirty", "Save or close unsaved files first: " + dirty.joinToString(", ")); goFocus(Focus.EDITOR); return
        }
        if (linkHostLazy.isInitialized() && linkHost.running) {
            // A LINKED DEVICE IS READING THIS PROJECT. Moving the root under it would change what its file operations mean
            // without telling it, so the switch waits until the room is closed.
            say("folder.linked", "A device is linked to this project. Close the link before switching folders"); goFocus(Focus.EDITOR); return
        }
        val next = Workspace(this, ws.treeUri, docId)
        next.openProject()
        workspace = next
        sidebar = true
        prefs.edit().putString("tree_root", docId).apply()
        goFocus(Focus.TREE)
        toast("Project folder: /" + (if (path.isEmpty()) next.name else path))
        // THE SHELL MOVES WITH THE ROOT. A shell started at the project root kept that directory, so after a switch the
        // tree listed the child folder and the terminal was still in the parent - `cat inner.py` produced nothing and
        // the pane looked broken. The device proved it from /proc/<pid>/cwd, not from a screenshot.
        //
        // Restart, not cd, and the reasoning is in TerminalPane.rootMoved: a cd is a command the user did not type and it
        // lands wherever the shell happens to be, including inside vim or a REPL. VS Code makes the same call for a
        // workspace change. The cost is named to the user in the pane, in one line, rather than left to be discovered.
        val where = if (path.isEmpty()) next.name else path
        val moved = terms.count { it.rootMoved(where) }
        if (moved > 0) {
            // The status line keeps it for a dump taken with the terminal hidden, and the log carries the id a row can
            // assert: term.notice is stable where the sentence is not, so a better sentence does not red a row.
            val said = "Terminal restarted in /$where - the project folder moved"
            say("term.cwd", said)
            logSaid("term.notice", said)
            termNotice = said
        }
    }

    private fun openFolder(uri: Uri, remember: Boolean) {
        try {
            contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: SecurityException) {
        }
        recordRecent("recent_folders", uri)
        // A notice about the folder the project left is about a folder the project is no longer in.
        termNotice = ""
        val ws = Workspace(this, uri)
        ws.openProject()
        workspace = ws
        sidebar = true
        window.decorView.post { maybeAskAllFiles(false) }
        if (remember) {
            prefs.edit().putString("tree", uri.toString()).putString("tree_root", null).apply()
            clearWelcomeForTree()
            goFocus(Focus.TREE)
        }
    }

    /**
     * THE TREE CANNOT BE SHOWN UNDER THE WELCOME PAGE, so every route that shows it closes an untouched Welcome tab first.
     *
     * On a phone the explorer is a floating drawer and that drawer is not composed while the Welcome page is up
     * (:2187, `sidebar && cfg.screenWidthDp < 600 && !welcomePanelUp()`): the page's own buttons sit inside the drawer's
     * full-screen tap catcher, so drawing the drawer over the page takes them. The guard is right, and it was only half
     * the rule. Opening a folder never touched the tabs, so on a fresh install - where the Welcome page is the first
     * screen - the picker returned, openFolder took the grant, built the Workspace, set `sidebar = true` and moved the
     * focus to the tree, and every one of those was invisible: the person was back on the Welcome page with no tree, no
     * project, and a Ctrl+B that toggled a flag with no drawer to draw. The page also advertises that chord ("Ctrl+B File
     * tree"), and the Explorer icon sits on screen beside it, so all three doors were dead the same way.
     *
     * THIS REUSES THE ONE PATH THAT IS ALREADY EXERCISED ON DEVICE. closeWelcomeTabs() is exactly what the page's own
     * "Don't show this again" button runs, and rows have typed into the editor right after it for weeks - so closing the
     * page here is not a new editor state, it is the state that button already produces. It closes only a tab that is not
     * dirty, so a page the user has typed into is left alone (and a typed-into page is not a Welcome page anyway).
     *
     * A LAUNCH IS NOT A ROUTE. Nothing here runs on start: a start that restores a project keeps its Welcome page, which
     * is the rule he set - Welcome on every launch unless "Don't show this again" is saved.
     */
    private fun clearWelcomeForTree() {
        if (!welcomePanelUp()) return
        android.util.Log.i("KeyPort", "welcome.close reason=tree")
        closeWelcomeTabs()
    }

    /** Enter or tap on local tree row [i]: toggle a folder, open a file. */
    private fun activateTree(i: Int) {
        val ws = workspace ?: return
        val row = ws.rows.getOrNull(i) ?: return
        if (row.entry.isDir) ws.toggle(i) else { openUri(row.entry.uri); goFocus(Focus.EDITOR); closeOverlaySidebar() }
    }

    private fun activateRemoteTree(i: Int) {
        val rt = remoteTree ?: return
        val row = rt.rows.getOrNull(i) ?: return
        if (row.isDir) { if (row.expanded) rt.collapse(i) else rt.expand(i) } else { openRemote(row.path); goFocus(Focus.EDITOR); closeOverlaySidebar() }
    }

    /** On phone widths the sidebar floats over the editor, so opening a file from it closes it. */
    private fun closeOverlaySidebar() {
        if (sidebar && resources.configuration.screenWidthDp < 600) sidebar = false
        // A PANEL FOCUS WITH NO PANEL ON SCREEN IS A STATE THAT SAYS ONE THING WHILE THE SCREEN SAYS ANOTHER. This is
        // not the blackout fix and does not claim to be: the stale state heals on the next key (the guard in
        // dispatchKeyEvent restores the editor when the panel is gone), so it cannot explain a keyboard that received
        // nothing at all. It is removed so the real fix does not have to reason around a focus value that outlived the
        // thing it pointed at.
        if (!panelVisible() && focus == Focus.PANEL) goFocus(Focus.EDITOR)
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
            KeyEvent.KEYCODE_MOVE_HOME -> ws.selected = 0
            KeyEvent.KEYCODE_MOVE_END -> ws.selected = (ws.rows.size - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_PAGE_DOWN -> ws.selected = (i + 10).coerceAtMost((ws.rows.size - 1).coerceAtLeast(0))
            KeyEvent.KEYCODE_PAGE_UP -> ws.selected = (i - 10).coerceAtLeast(0)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_SPACE -> {
                activateTree(i)
            }
            KeyEvent.KEYCODE_N -> treeNew(ws, i, event.isShiftPressed)
            KeyEvent.KEYCODE_F2 -> treeRename(ws, i)
            KeyEvent.KEYCODE_FORWARD_DEL, KeyEvent.KEYCODE_DEL -> treeDelete(ws, i)
            KeyEvent.KEYCODE_C -> ws.rows.getOrNull(i)?.let {
                (getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager).setPrimaryClip(android.content.ClipData.newPlainText("path", it.entry.path))
                toast("Copied ${it.entry.path}")
            }
            KeyEvent.KEYCODE_R -> { ws.refresh(); toast("Refreshing") }
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> goFocus(Focus.EDITOR)
        }
    }

    /** Alt+E: show the server folder (the folder last browsed with Ctrl+Shift+R, or the home folder) in the sidebar; again to go back to the local tree. */
    private fun toggleRemoteTree() {
        if (showRemoteTree) { showRemoteTree = false; if (focus == Focus.TREE && workspace == null) goFocus(Focus.EDITOR); return }
        sidebar = true; sidePanel = SidePanel.EXPLORER   // the server tree renders in the Explorer panel only
        toast("Connecting...")
        Thread {
            try {
                if (remoteFs.cwd.isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = remoteFs.cwd
                runOnUiThread {
                    val rt = RemoteTree(remoteFs, root)
                    rt.load()
                    remoteTree = rt
                    showRemoteTree = true
                    goFocus(Focus.TREE)
                }
            } catch (e: Throwable) { runOnUiThread { toast("Server tree failed: ${e.message}") } }
        }.start()
    }

    private fun remoteTreeOp(rt: RemoteTree, done: String, f: () -> Unit) {
        Thread {
            try { f(); runOnUiThread { toast(done); rt.refresh() } }
            catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun remoteTreeKey(event: KeyEvent) {
        val rt = remoteTree ?: return
        if (event.isCtrlPressed || event.isAltPressed) return
        val i = rt.selected
        val row = rt.rows.getOrNull(i)
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_J -> rt.selected = (i + 1).coerceAtMost(rt.rows.size - 1)
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_K -> rt.selected = (i - 1).coerceAtLeast(0)
            KeyEvent.KEYCODE_DPAD_RIGHT -> rt.expand(i)
            KeyEvent.KEYCODE_DPAD_LEFT ->
                if (row != null && row.isDir && row.expanded) rt.collapse(i) else rt.parentOf(i).let { if (it >= 0) rt.selected = it }
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_SPACE -> {
                activateRemoteTree(i)
            }
            KeyEvent.KEYCODE_N -> remoteTreeNew(rt, i, event.isShiftPressed)
            KeyEvent.KEYCODE_F2 -> remoteTreeRename(rt, i)
            KeyEvent.KEYCODE_FORWARD_DEL, KeyEvent.KEYCODE_DEL -> remoteTreeDelete(rt, i)
            KeyEvent.KEYCODE_C -> row?.let {
                (getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager).setPrimaryClip(android.content.ClipData.newPlainText("path", it.path))
                toast("Copied ${it.path}")
            }
            KeyEvent.KEYCODE_R -> { rt.refresh(); toast("Refreshing") }
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> goFocus(Focus.EDITOR)
        }
    }

    /** New file/folder in the server tree: the keyboard route's n/Shift+N body, shared with the palette. */
    private fun remoteTreeNew(rt: RemoteTree, i: Int, isDir: Boolean) {
        val dir = rt.targetDir(i)
        treePrompt(if (isDir) "New folder" else "New file", "") { n ->
            if (!validName(n)) { toast("Invalid name"); return@treePrompt }
            remoteTreeOp(rt, "Created $n") { if (isDir) remoteFs.mkdir("$dir/$n") else remoteFs.create("$dir/$n") }
        }
    }

    /** Rename the selected server tree row, re-pointing open remote tabs as the keyboard route does. */
    private fun remoteTreeRename(rt: RemoteTree, i: Int) {
        val r = rt.rows.getOrNull(i) ?: return
        treePrompt("Rename to", r.name) { n ->
            if (!validName(n)) { toast("Invalid name"); return@treePrompt }
            val to = r.path.substringBeforeLast('/') + "/" + n
            remoteTreeOp(rt, "Renamed") {
                remoteFs.rename(r.path, to)
                runOnUiThread { docs.forEach { d -> val rp = d.remote; if (rp == r.path) { d.remote = to; d.name = n } else if (rp != null && rp.startsWith(r.path + "/")) d.remote = to + rp.removePrefix(r.path) } }
            }
        }
    }

    /** Delete the selected server tree row after typing y, the same confirmation the keyboard route asks for. */
    private fun remoteTreeDelete(rt: RemoteTree, i: Int) {
        val r = rt.rows.getOrNull(i) ?: return
        treePrompt("Delete ${r.name}${if (r.isDir) " (folder must be empty)" else ""}? type y", "") { a ->
            if (a == "y") remoteTreeOp(rt, "Deleted ${r.name}") { remoteFs.remove(r.path, r.isDir) } else toast("Cancelled")
        }
    }

    /**
     * Remote: New File / New Folder / Rename / Delete in the Server Tree - the remote tree's n, Shift+N, F2 and Del
     * from the palette, for the same reason the local Explorer commands exist: a phone tree row tap only opens or
     * selects. The selected row is `RemoteTree.selected`; each command delegates to remoteTreeNew/Rename/Delete so the
     * SFTP work and prompt rules stay the keyboard route's own. No server tree or empty strip is refused out loud.
     */
    private fun remoteExplorerCommand(cmd: String) {
        val rt = remoteTree ?: run { say(cmd, "No server folder is shown in the sidebar"); return }
        val i = rt.selected
        if (rt.rows.getOrNull(i) == null) { say(cmd, "No item is selected in the server tree"); return }
        when (cmd) {
            "remote.treeNewFile" -> remoteTreeNew(rt, i, false)
            "remote.treeNewFolder" -> remoteTreeNew(rt, i, true)
            "remote.treeRename" -> remoteTreeRename(rt, i)
            "remote.treeDelete" -> remoteTreeDelete(rt, i)
            else -> say(cmd, "Unknown server tree command")
        }
    }

    /**
     * File: New File / New Folder / Rename Selected / Delete Selected in Explorer - the tree's own keyboard commands
     * (n, Shift+N, F2, Del) reached from the palette, because a phone has no hardware keyboard and a tree row's tap
     * only opens or selects it. The selected row is `Workspace.selected`, which every row tap sets before activating;
     * each command delegates to the existing treeNew/treeRename/treeDelete so the SAF work, prompts, validation and
     * open-tab updates stay one implementation. No folder open or an empty strip is said out loud.
     */
    /**
     * The long-press menu on a file-tree row: the actions [TreeRowMenu] says that kind of row has, run against the ROW
     * that was pressed (the press selects it first, so the explorer commands act on it and the copies read its own uri).
     * A folder therefore never offers "Copy This File's Folder" - a folder's folder is not the thing the reader pressed.
     */
    private fun treeRowMenu(i: Int) {
        val ws = workspace ?: run { say("tree.menu", "No folder is open"); return }
        val row = ws.rows.getOrNull(i) ?: return
        ws.selected = i
        goFocus(Focus.TREE)
        val ids = TreeRowMenu.actions(row.entry.isDir)
        showList(ids.map { id -> PRow(TreeRowMenu.label(id)) { runTreeRowAction(id, i) } }, row.entry.name)
    }

    /** One row action: the copies read the row's own uri, the explorer commands run on the selection the press set. */
    private fun runTreeRowAction(id: String, i: Int) {
        val ws = workspace ?: return
        val row = ws.rows.getOrNull(i) ?: return
        when (id) {
            "file.copyFileFolder" -> {
                // THE ROW'S OWN URI, NOT THE ACTIVE TAB: the reader pressed THIS row, and the folder they want is the one
                // it sits in. A uri the app cannot turn into a device path is REFUSED rather than answered with the
                // tree's relative path - "sub" looks like a path and is not one, and a wrong path on the clipboard is
                // worse than a message.
                val folder = DocPath.folder(row.entry.uri.toString())
                if (folder == null || folder.isEmpty()) { say(id, "This row has no device path"); return }
                setClipboard(folder)
                say(id, "Copied " + folder)
            }
            "file.copyPath" -> {
                val path = row.entry.path
                if (path.isEmpty()) { say(id, "This row has no path"); return }
                setClipboard(path)
                say(id, "Copied " + path)
            }
            "file.copyFileName" -> {
                setClipboard(row.entry.name)
                say(id, "Copied " + row.entry.name)
            }
            "file.copyFileStem" -> {
                // THE ROW'S OWN NAME, through the same DocPath.fileStem the palette row uses: `sym_a.py` -> `sym_a`,
                // `pat_b.md` -> `pat_b`, and a name with no dot (or a dot-name like `.gitignore`) is its own stem.
                val stem = DocPath.fileStem(row.entry.name)
                if (stem.isEmpty()) { say(id, "This row has no name"); return }
                setClipboard(stem)
                say(id, "Copied " + stem)
            }
            else -> explorerCommand(id)
        }
    }

    private fun explorerCommand(cmd: String) {
        val ws = workspace ?: run { say(cmd, "No folder is open"); return }
        val i = ws.selected
        if (ws.rows.getOrNull(i) == null) { say(cmd, "No item is selected in the explorer"); return }
        when (cmd) {
            "file.explorerNewFile" -> treeNew(ws, i, false)
            "file.explorerNewFolder" -> treeNew(ws, i, true)
            "file.explorerRename" -> treeRename(ws, i)
            "file.explorerDelete" -> treeDelete(ws, i)
            else -> say(cmd, "Unknown explorer command")
        }
    }

    /** File: Copy Explorer Path - the selected local tree row's path, the `c` key without a keyboard. */
    private fun explorerCopySelectedPath() {
        val ws = workspace ?: run { say("file.explorerCopyPath", "No folder is open"); return }
        val row = ws.rows.getOrNull(ws.selected)
        if (row == null) { say("file.explorerCopyPath", "No item is selected in the explorer"); return }
        setClipboard(row.entry.path)
        say("file.explorerCopyPath", "Copied ${row.entry.path}")
    }

    /** File: Refresh Explorer - the `r` key without a keyboard: re-list the open folder, keeping selection/state. */
    private fun refreshExplorer() {
        val ws = workspace ?: run { say("file.explorerRefresh", "No folder is open"); return }
        ws.refresh()
        toast("Refreshing")
    }

    /** Remote: Copy Server Tree Path - the selected server row's path, the remote `c` key without a keyboard. */
    private fun remoteCopySelectedPath() {
        val rt = remoteTree ?: run { say("remote.treeCopyPath", "No server folder is shown in the sidebar"); return }
        val row = rt.rows.getOrNull(rt.selected)
        if (row == null) { say("remote.treeCopyPath", "No item is selected in the server tree"); return }
        setClipboard(row.path)
        say("remote.treeCopyPath", "Copied ${row.path}")
    }

    /**
     * File: Collapse All Folders - fold every expanded folder in the local tree. The loop runs from the last row
     * upward because collapse removes the rows below the folder, so every index below the current one still names
     * its own row; a folder already removed as a descendant is skipped. No folder open or nothing expanded is said.
     */
    private fun collapseExplorerAll() {
        val ws = workspace ?: run { say("file.explorerCollapseAll", "No folder is open"); return }
        var n = 0
        for (i in ws.rows.size - 1 downTo 0) {
            val row = ws.rows.getOrNull(i) ?: continue
            if (row.expanded) { ws.collapse(i); n++ }
        }
        say("file.explorerCollapseAll", if (n == 0) "No folder is expanded" else "Collapsed $n folder(s)")
    }

    /**
     * Remote: Collapse All Server Folders - the same bottom-up fold for the server tree; rows below a collapsed folder
     * disappear with it, and a descendant already gone is skipped. No server tree or nothing expanded is said.
     */
    private fun collapseServerTreeAll() {
        val rt = remoteTree ?: run { say("remote.treeCollapseAll", "No server folder is shown in the sidebar"); return }
        var n = 0
        for (i in rt.rows.size - 1 downTo 0) {
            val row = rt.rows.getOrNull(i) ?: continue
            if (row.expanded) { rt.collapse(i); n++ }
        }
        say("remote.treeCollapseAll", if (n == 0) "No folder is expanded" else "Collapsed $n folder(s)")
    }

    /** Remote: Refresh Server Tree - the remote `r` key without a keyboard. */
    private fun refreshServerTree() {
        val rt = remoteTree ?: run { say("remote.treeRefresh", "No server folder is shown in the sidebar"); return }
        rt.refresh()
        toast("Refreshing")
    }

    private fun treePrompt(label: String, preset: String, action: (String) -> Unit) {
        promptInput(label, preset, false, false, action = action)
        inputReturn = Focus.TREE
        focus = Focus.PALETTE
    }

    private fun validName(n: String) = n.isNotBlank() && !n.contains('/') && n != "." && n != ".."

    private fun treeNew(ws: Workspace, i: Int, dir: Boolean) {
        val parent = ws.targetDirDocId(i)
        treePrompt(if (dir) "New folder" else "New file", "") { n ->
            if (!validName(n)) { toast("Invalid name"); return@treePrompt }
            Thread {
                if (runCatching { ws.nameTaken(parent, n) }.getOrDefault(false)) { runOnUiThread { toast("$n already exists") }; return@Thread }
                val u = ws.create(parent, n, dir)
                val real = if (u != null) runCatching { displayName(u) }.getOrDefault(n) else n
                runOnUiThread {
                    if (u == null) toast("Create failed") else { toast(if (real == n) "Created $n" else "Created $real (the name $n was taken)"); ws.refresh(); if (!dir) openUri(u) }
                }
            }.start()
        }
    }

    private fun treeRename(ws: Workspace, i: Int) {
        val e = ws.rows.getOrNull(i)?.entry ?: return
        treePrompt("Rename to", e.name) { n ->
            if (!validName(n)) { toast("Invalid name"); return@treePrompt }
            Thread {
                if (n == e.name) { runOnUiThread { toast("Same name") }; return@Thread }
                val parentId = if (e.docId.contains('/')) e.docId.substringBeforeLast('/') else null
                if (parentId != null && runCatching { ws.nameTaken(parentId, n, e.docId) }.getOrDefault(false)) { runOnUiThread { toast("$n already exists") }; return@Thread }
                val u = ws.rename(e, n)
                val real = if (u != null) runCatching { displayName(u) }.getOrDefault(n) else n
                // Renaming a folder changes the address of every file inside it: re-point open tabs at the moved files.
                val moved = ArrayList<Pair<Doc, Uri>>()
                if (u != null && e.isDir) runCatching {
                    val oldId = android.provider.DocumentsContract.getDocumentId(e.uri)
                    val newId = android.provider.DocumentsContract.getDocumentId(u)
                    val snapshot = runOnUiThreadResult { docs.toList() }
                    for (d in snapshot) {
                        val du = d.uri ?: continue
                        if (!android.provider.DocumentsContract.isDocumentUri(this, du) || !android.provider.DocumentsContract.isTreeUri(du)) continue
                        val id = android.provider.DocumentsContract.getDocumentId(du)
                        if (!id.startsWith("$oldId/")) continue
                        val tree = android.provider.DocumentsContract.buildTreeDocumentUri(du.authority, android.provider.DocumentsContract.getTreeDocumentId(du))
                        val nu = android.provider.DocumentsContract.buildDocumentUriUsingTree(tree, newId + id.removePrefix(oldId))
                        if (diskMtimeOf(nu) > 0L) moved.add(d to nu)
                    }
                }
                runOnUiThread {
                    if (u == null) toast("Rename failed") else {
                        moved.forEach { (d, nu) -> d.uri = nu }
                        docs.filter { it.uri == e.uri }.forEach { it.uri = u; it.name = real }
                        pruneRecent(e.uri, u)
                        toast(if (real == n) "Renamed to $n" else "Renamed to $real (the name $n was taken)"); ws.refresh()
                    }
                }
            }.start()
        }
    }

    private fun treeDelete(ws: Workspace, i: Int) {
        val e = ws.rows.getOrNull(i)?.entry ?: return
        treePrompt("Delete ${e.name}${if (e.isDir) " and everything in it" else ""}? type y", "") { a ->
            if (a != "y") { toast("Cancelled"); return@treePrompt }
            Thread {
                val ok = ws.delete(e)
                runOnUiThread {
                    if (!ok) toast("Delete failed") else {
                        pruneRecent(e.uri, null)
                        val under = if (e.isDir) docs.filter { d -> val du = d.uri; du != null && runCatching { android.provider.DocumentsContract.isTreeUri(du) && android.provider.DocumentsContract.getDocumentId(du).startsWith(e.docId + "/") }.getOrDefault(false) } else emptyList()
                        // Tabs of files inside a deleted folder point at dead addresses: close the ones without unsaved changes.
                        val closing = under.filter { !it.dirty }
                        closing.forEach { d -> docs.indexOf(d).takeIf { it >= 0 }?.let { idx -> closeTab(idx) } }
                        val kept = under.size - closing.size
                        val open = docs.count { it.uri == e.uri } + kept
                        val msg = when {
                            open > 0 -> "Deleted. $open open tab(s) keep their unsaved text; save as to keep them."
                            closing.isNotEmpty() -> "Deleted ${e.name}; closed ${closing.size} open tab(s)"
                            else -> "Deleted ${e.name}"
                        }
                        // When the message is that unsaved text survived, a two-second toast is the wrong surface:
                        // it is not in the accessibility tree and it is gone before it can be read. Status line.
                        if (open > 0) say("tree.deleted", msg) else toast(msg)
                        ws.refresh()
                    }
                }
            }.start()
        }
    }

    /**
     * Search: Find from Clipboard - the find bar opened with a selection as its query, so a string copied from the
     * terminal or another app still had to be typed or pasted into the field by hand. Reads the clipboard, folds
     * newlines to spaces (the field is single-line), refuses an empty clipboard, opens FIND in find mode with the
     * text as its query and runs the search with the jump to the first match at or after the caret.
     */
    private fun findFromClipboard() {
        val clip = clipboardText().replace('\n', ' ').replace('\r', ' ').trim()
        if (clip.isEmpty()) { say("find.clipboard", "The clipboard is empty"); return }
        replMode = false
        inReplField = false
        findText = clip
        findFresh = false
        findInfo = ""
        focus = Focus.FIND
        runSearch(jump = true)
    }

    /**
     * Search: Find in Selection... - prompt for a query and search only inside the selected text (the selection is
     * the scope captured on a new query). Enter alone advances to the next match in the same scope, wrapping at the
     * end; each hit is selected and the status line shows its index/count. Current case/regex/whole-word flags apply
     * through FindPattern; no selection, no saved query, invalid range or no match are said on the status line.
     */
    private fun findInSelection() {
        val ed = editor ?: return
        val c = ed.cursor
        val hadSelection = c.isSelected
        val scopeStart = if (hadSelection) minOf(c.left, c.right) else -1
        val scopeEnd = if (hadSelection) maxOf(c.left, c.right) else -1
        promptInput("find in selection (Enter alone = next match)", allowEmpty = true) { q ->
            val query: String
            val start: Int
            val end: Int
            if (q.isBlank()) {
                if (findSelQuery.isEmpty() || findSelStart < 0) { say("find.inSelection", "Nothing searched in a selection yet"); return@promptInput }
                if (findSelEdits != edits) { say("find.inSelection", "The buffer changed; select the range and enter the query again"); return@promptInput }
                query = findSelQuery; start = findSelStart; end = findSelEnd
            } else {
                if (!hadSelection) { say("find.inSelection", "Select the text to search inside first"); return@promptInput }
                query = q.trim(); start = scopeStart; end = scopeEnd
                findSelQuery = query; findSelStart = start; findSelEnd = end
                findSelEdits = edits
            }
            val t = ed.text
            val p = FindPattern.build(query, useRegex, wholeWord)
            val from = if (q.isBlank()) maxOf(ed.cursor.right, start) else start
            val hit = FindInSelection.next(t.toString(), start, end, p.pattern, p.regex, !caseSens, from)
            if (hit == null) { say("find.inSelection", "No match for \"$query\" in the selection"); return@promptInput }
            val a = t.indexer.getCharPosition(hit.start)
            val b = t.indexer.getCharPosition(hit.end)
            ed.setSelectionRegion(a.line, a.column, b.line, b.column)
            ed.ensureSelectionVisible()
            say("find.inSelection", "${hit.index + 1}/${hit.count}" + (if (hit.truncated) "+" else "") + " in selection")
        }
    }

    /**
     * Search: Find Previous in Selection... - the backward walk of [findInSelection] over the same remembered
     * query/scope: a new query captures the selection and starts from the range end (the last match), Enter alone
     * steps to the match before the current selection's start and wraps to the last match when none is before it. A
     * changed buffer refuses the stale scope; each hit is selected and reported as `n/N in selection`.
     */
    private fun findInSelectionPrev() {
        val ed = editor ?: return
        val c = ed.cursor
        val hadSelection = c.isSelected
        val scopeStart = if (hadSelection) minOf(c.left, c.right) else -1
        val scopeEnd = if (hadSelection) maxOf(c.left, c.right) else -1
        promptInput("find previous in selection (Enter alone = previous match)", allowEmpty = true) { q ->
            val query: String
            val start: Int
            val end: Int
            if (q.isBlank()) {
                if (findSelQuery.isEmpty() || findSelStart < 0) { say("find.inSelectionPrev", "Nothing searched in a selection yet"); return@promptInput }
                if (findSelEdits != edits) { say("find.inSelectionPrev", "The buffer changed; select the range and enter the query again"); return@promptInput }
                query = findSelQuery; start = findSelStart; end = findSelEnd
            } else {
                if (!hadSelection) { say("find.inSelectionPrev", "Select the text to search inside first"); return@promptInput }
                query = q.trim(); start = scopeStart; end = scopeEnd
                findSelQuery = query; findSelStart = start; findSelEnd = end
                findSelEdits = edits
            }
            val t = ed.text
            val p = FindPattern.build(query, useRegex, wholeWord)
            val from = if (q.isBlank()) minOf(ed.cursor.left, ed.cursor.right) else end
            val hit = FindInSelection.prev(t.toString(), start, end, p.pattern, p.regex, !caseSens, from)
            if (hit == null) { say("find.inSelectionPrev", "No match for \"$query\" in the selection"); return@promptInput }
            val a = t.indexer.getCharPosition(hit.start)
            val b = t.indexer.getCharPosition(hit.end)
            ed.setSelectionRegion(a.line, a.column, b.line, b.column)
            ed.ensureSelectionVisible()
            say("find.inSelectionPrev", "${hit.index + 1}/${hit.count}" + (if (hit.truncated) "+" else "") + " in selection")
        }
    }

    /** Scope/query remembered by Find in Selection so Enter alone can walk to the next match (offsets in the buffer). */
    private var findSelQuery = ""
    private var findSelStart = -1
    private var findSelEnd = -1
    private var findSelEdits = -1

    /**
     * Search: Find in Files from Clipboard - a token copied from the terminal opens the project search palette with
     * that text as the query and starts the search immediately (the same runSearch Enter would start, using the
     * current case/regex/whole-word flags). Newlines fold to spaces (the palette query is one line); an empty
     * clipboard is refused with a message; no folder open is reported by runSearch itself.
     */
    private fun searchInFilesFromClipboard() {
        val clip = clipboardText().replace('\n', ' ').replace('\r', ' ').trim()
        if (clip.isEmpty()) { say("search.clipboard", "The clipboard is empty"); return }
        openPalette(PalMode.SEARCH)
        query = clip
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    /**
     * Search: Find in Files for the Selection - the selected text becomes the project query, without the copy step the
     * clipboard route needs: a reader who has just selected a token in the editor is asking where else it appears, and
     * on a phone the copy-then-run-palette-then-paste path is three gestures for one question. The selection is folded
     * to one line (the palette's field is single-line), the scope is cleared so this is the whole workspace, and the
     * existing runSearch does the work. No selection or a selection that folds to nothing is refused.
     */
    /**
     * Search: Find in Files for the Current Line - a reader looking at a line that looks familiar is asking where else it
     * appears: a duplicated helper, a copied config row, the same sentence in two notes. `Find in Files for the
     * Selection` needs a selection first, and on a phone selecting a whole line exactly is a drag of two handles; the
     * caret is already there. [LineQuery.of] trims the ends and leaves the inside exactly as it is - collapsing runs of
     * spaces would turn a literal search into a different search - and refuses a blank line, which is the one line that
     * appears everywhere. The scope is cleared so this is the whole workspace, and the existing runSearch does the work.
     */
    private fun searchInFilesForLine() {
        val ed = editor ?: run { say("search.forLine", "No editor to search from"); return }
        val c = ed.cursor
        val q = LineQuery.of(ed.text.getLineString(c.leftLine))
        if (q == null) { say("search.forLine", "This line is blank: there is nothing to search for"); return }
        searchScope = null
        openPalette(PalMode.SEARCH)
        query = q
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    private fun searchInFilesForSelection() {
        val ed = editor ?: run { say("search.forSelection", "No editor to search from"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("search.forSelection", "Select the text to search for first"); return }
        val q = ed.text.substring(c.left, c.right).replace('\n', ' ').replace('\r', ' ').trim()
        if (q.isEmpty()) { say("search.forSelection", "The selection is empty"); return }
        searchScope = null
        openPalette(PalMode.SEARCH)
        query = q
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    /**
     * Search: Copy the Last Find-in-Files Results - the hit list of the last project search on the clipboard, one
     * `path:line  text` per line, for a message or a note. The palette shows those rows but there is no way to get them
     * OUT of the app on a phone short of retyping, and a reader who searched in order to tell someone where something is
     * has the answer on screen and nowhere to put it. [lastSearchLines] is filled when a search finishes, so this copies
     * what the last run found - nothing at all is refused with a message.
     */
    private fun copySearchResults() {
        if (lastSearchLines.isEmpty()) { say("search.copyResults", "No find-in-files results to copy"); return }
        setClipboard(lastSearchLines.joinToString("\n"))
        say("search.copyResults", "Copied " + lastSearchLines.size + " result(s)")
    }

    /**
     * Search: Find in Files for the Word at the Caret - the selection route without the selection: the word the caret
     * is in or touches (MultiOps.wordAt's rule, the same one Copy Word uses) becomes the project query. A reader reading
     * a call site wants "where else is this name used" without selecting the name first, which on a phone is a
     * double-tap-and-hope. The scope is cleared so this is the whole workspace, and a caret over whitespace or
     * punctuation is refused rather than searching for nothing.
     */
    private fun searchInFilesForWord() {
        val ed = editor ?: run { say("search.forWord", "No editor to search from"); return }
        val text = ed.text.toString()
        val at = MultiOps.wordAt(text, ed.cursor.left)
        if (at == null) { say("search.forWord", "No word at the caret"); return }
        val q = text.substring(at.first, at.second).trim()
        if (q.isEmpty()) { say("search.forWord", "No word at the caret"); return }
        searchScope = null
        searchNameFilter = null
        openPalette(PalMode.SEARCH)
        query = q
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    /**
     * Search: Find References to This File - the active file's NAME as a project query, which is the question a reader
     * asks before renaming or deleting it: who mentions this file? The name is the basename (imports and links use the
     * name, not the device path), the scope and the name filter are cleared so it is the whole workspace, and the
     * existing runSearch does the work. A tab with no name is refused.
     */
    private fun searchFileReferences() {
        val doc = docs.getOrNull(active) ?: run { say("search.fileRefs", "No file is open"); return }
        val name = DocPath.fileName(doc.name)
        if (name.isEmpty()) { say("search.fileRefs", "This tab has no name to search for"); return }
        searchScope = null
        searchNameFilter = null
        openPalette(PalMode.SEARCH)
        query = name
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    /**
     * Search: Replace with Clipboard - copy the replacement text from elsewhere, then open the replace bar with that
     * text in the Repl field and the find field active (so the query can be typed next). Newlines are folded to spaces
     * like the bar's own paste does (the field is single-line); an empty clipboard is refused with a message. Applying
     * is the existing Find: Replace All (preview) or Find: Edit Replacement Text -> Enter.
     */
    private fun replaceWithClipboard() {
        val clip = clipboardText().replace('\r', ' ').replace('\n', ' ').trim()
        if (clip.isEmpty()) { say("find.replaceClipboard", "The clipboard is empty"); return }
        openFind(true)
        replText = clip
        replSel = false
    }

    /**
     * Find: Toggle Case Sensitivity / Regex / Whole Word - the find bar's flags were shown as text (`[Aa] [.*] [ab]`)
     * and toggled only by Alt+C/R/W, keys a phone keyboard does not have. Each palette command flips the same shared
     * flag the bar's branch flips, reruns the live search when the bar is focused, and says the new state in a toast;
     * the setting persists for the next find and for find-in-files, which read the same three fields.
     */
    private fun toggleFindCase() { caseSens = !caseSens; findFlagChanged("Case sensitive", caseSens) }
    private fun toggleFindRegex() { useRegex = !useRegex; findFlagChanged("Regex", useRegex) }
    private fun toggleFindWholeWord() { wholeWord = !wholeWord; findFlagChanged("Whole word", wholeWord) }

    private fun findFlagChanged(name: String, on: Boolean) {
        if (focus == Focus.FIND) runSearch(false)
        toast("$name: " + if (on) "on" else "off")
    }

    /**
     * Find: Edit Replacement Text - the replace field of the find bar was reachable only by pressing Tab while the bar
     * was open (`inReplField` flips in barKey), a key a phone keyboard does not have, so Search: Replace let a phone
     * type the query and never the replacement. This opens the replace bar (keeping the query when nothing is
     * selected) and puts the active field in the replacement, so typing goes to replText; pair it with the existing
     * Find: Replace All (preview) to apply from the palette without Ctrl+Enter.
     */
    private fun editFindReplacement() {
        openFind(true)
        inReplField = true
        replSel = false
    }

    private fun openFind(replace: Boolean) {
        val ed = editor ?: return
        replMode = replace
        inReplField = false
        val c = ed.cursor
        findApply(findField().also { it.open(if (c.isSelected) ed.text.substring(c.left, c.right) else null) })
        focus = Focus.FIND
        runSearch(jump = true)
    }

    private fun closeBar() {
        runCatching { editor?.searcher?.stopSearch() }
        findInfo = ""
        goFocus(Focus.EDITOR)
    }

    /** The cap for one search: unbounded on a normal document, bounded on a large one. */
    private fun findLimit(ed: CodeEditor): Int = if (ed.text.length > largeFindChars) findMatchCap else Int.MAX_VALUE

    /**
     * The typing path. One search after the keystrokes settle, instead of one search, one buffer copy and one match
     * index per keystroke: every keystroke used to cancel the previous search thread and start a new one over the
     * whole document.
     */
    private fun searchSoon() {
        handler.removeCallbacks(findSearchSoon)
        handler.postDelayed(findSearchSoon, 120)
    }

    private val findSearchSoon = Runnable { runSearch(true) }

    private fun runSearch(jump: Boolean) {
        // THE PANE IS WHAT IS ON SCREEN. With the preview open the editor sits behind it, so a search that ran in the
        // editor reported matches the reader could not see and jumped a caret nobody was looking at. The pane's model
        // carries every item's text, including what has never been composed.
        val shown = preview
        if (shown != null) {
            if (findText.isEmpty()) { previewCtl.clearFind(); findInfo = "" }
            else findInfo = previewCtl.find(findText)
            return
        }
        val ed = editor ?: return
        if (findText.isEmpty()) {
            runCatching { ed.searcher.stopSearch() }
            findInfo = ""
            return
        }
        try {
            val p = FindPattern.build(findText, useRegex, wholeWord)
            val type = if (p.regex) EditorSearcher.SearchOptions.TYPE_REGULAR_EXPRESSION
            else EditorSearcher.SearchOptions.TYPE_NORMAL
            val opts = EditorSearcher.SearchOptions(type, !caseSens)
            opts.maxResults = findLimit(ed)
            ed.searcher.search(p.pattern, opts)
        } catch (e: Exception) {
            findInfo = "bad pattern"
            return
        }
        handler.postDelayed({
            if (focus != Focus.FIND) return@postDelayed
            if (jump && openJump(ed)) return@postDelayed
            if (jump) runCatching { ed.searcher.gotoNext() }
            refreshInfo()
        }, 150)
    }

    /** Select the first match at or after the caret, so a fresh search reads 1/n. False when it could not (Sora's own jump is used). */
    private fun openJump(ed: CodeEditor): Boolean = runCatching {
        // On a large document this path costs a full copy of the buffer plus a regex pass over it, on the main thread,
        // on every keystroke. The searcher has already found the matches off the main thread, so gotoNext places the
        // caret from those instead and the copy never happens.
        if (ed.text.length > largeFindChars || ed.searcher.isResultTruncated) return false
        val p = FindPattern.build(findText, useRegex, wholeWord)
        val r = FindIndex.firstAtOrAfter(ed.text.toString(), p.pattern, p.regex, !caseSens, ed.cursor.left) ?: return false
        if (ed.searcher.matchedPositionCount != r.count) return false
        val p1 = ed.text.indexer.getCharPosition(r.start); val p2 = ed.text.indexer.getCharPosition(r.end)
        ed.setSelectionRegion(p1.line, p1.column, p2.line, p2.column, true)
        findInfo = "${r.index + 1}/${r.count}"
        true
    }.getOrDefault(false)

    private fun refreshInfo() {
        val ed = editor ?: return
        findInfo = runCatching {
            val n = ed.searcher.matchedPositionCount
            // A count the finder stopped counting is a floor: "1/2000+" never reads as a total it did not compute.
            val more = if (ed.searcher.isResultTruncated) "+" else ""
            if (n == 0) "no matches" else "${ed.searcher.currentMatchedPositionIndex + 1}/$n$more"
        }.getOrDefault("")
    }

    /**
     * Go to a 1-based line, and say so when a capped preview does not hold it.
     *
     * A truncated tab holds the file's prefix and its status line already carries the note ("read-only, first 1 of 14 MB"), but
     * this path coerced the request into the loaded range and said nothing: asking for line 400000 of a 14 MB file put the caret on
     * the last loaded line, and the screen then read exactly as if the jump had landed where it was asked. The caret now stays where
     * it is and the status line names the line that was asked for beside the range the tab actually holds, which is a statement the
     * user can read instead of a clamp they cannot see. A tab that is not truncated keeps the old clamp: that one is a jump inside a
     * document the app holds in full, not a jump past a limit.
     */
    /**
     * Go: Go to Line from Clipboard - read a copied position (the field's `42:10` or a copied line reference's
     * `path:42:10`), parse it with GotoInput.parseClipboard, and jump through the existing gotoLine (which clamps to the
     * loaded range and says when a truncated tab does not hold the line). Empty clipboard and text without a position
     * are refused with messages; gotoLine already puts the 1-based column into the editor's zero-based selection.
     */
    private fun gotoLineFromClipboard() {
        val clip = clipboardText().trim()
        if (clip.isEmpty()) { say("goto.clipboard", "The clipboard is empty"); return }
        val at = GotoInput.parseClipboard(clip)
        if (at == null) { say("goto.clipboard", "No line:column position in the clipboard"); return }
        gotoLine(at.first, at.second)
    }

    /**
     * Go: Go to Line from Selection - with a `42:10` or `path:42:10` position selected in the buffer (a line reference
     * in a note, copied text, a log), parse it with the same GotoInput.parseClipboard and jump via gotoLine. No
     * selection or no position in it is refused with a message; the selection is replaced by the jump's caret.
     */
    private fun gotoLineFromSelection() {
        val ed = editor ?: return
        val c = ed.cursor
        if (!c.isSelected) { say("goto.selection", "Select a line:column position first"); return }
        val at = GotoInput.parseClipboard(ed.text.subSequence(c.left, c.right).toString())
        if (at == null) { say("goto.selection", "No line:column position in the selection"); return }
        gotoLine(at.first, at.second)
    }

    /** Go: Next/Previous Blank Line - delegates to the editor and names the missing direction when there is none. */
    private fun gotoBlankLine(down: Boolean) {
        val ed = editor as? KpEditor ?: return
        if (!ed.gotoBlankLine(down)) say("go.blankLine", if (down) "No blank line below" else "No blank line above")
    }

    private fun gotoLine(n: Int, col: Int? = null) {
        val ed = editor ?: return
        val want = n - 1
        val last = ed.text.lineCount - 1
        val note = (ed.tag as? Doc)?.statusNote
        if (want > last && note != null) {
            say("goto.past-loaded", "Line $n is past what this file loaded: lines 1-${last + 1} are here")
            return
        }
        val target = want.coerceIn(0, last)
        ed.jumpToLine(target)
        if (col == null) return
        // THE COLUMN IS PLACED AFTER THE JUMP AND AGAINST THE LINE THE TAB HOLDS, so it is clamped by the same line the
        // caret landed on: a position past the end of a shortened line puts the caret at that end rather than nowhere.
        val c = (col - 1).coerceIn(0, ed.text.getColumnCount(target))
        ed.setSelectionRegion(target, c, target, c)
        ed.ensureSelectionVisible()
    }

    /** Key handling while the find or go-to bar is open. True when consumed. */
    private fun barKey(event: KeyEvent): Boolean {
        val ctrl = event.isCtrlPressed
        val alt = event.isAltPressed
        val shift = event.isShiftPressed
        val k = event.keyCode
        if (focus == Focus.GOTO) {
            if (ctrl && !alt) {
                when (k) {
                    KeyEvent.KEYCODE_A -> { gotoSelected = gotoText.isNotEmpty(); return true }
                    KeyEvent.KEYCODE_C -> { if (gotoText.isNotEmpty()) setClipboard(gotoText); return true }
                    KeyEvent.KEYCODE_X -> { if (gotoText.isNotEmpty()) { setClipboard(gotoText); gotoText = ""; gotoSelected = false }; return true }
                    KeyEvent.KEYCODE_V -> {
                        val t = GotoInput.filter(clipboardText())
                        if (t.isNotEmpty()) { gotoText = (if (gotoSelected) "" else gotoText) + t; gotoSelected = false }
                        return true
                    }
                }
            }
            when (k) {
                KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> { gotoSelected = false; goFocus(Focus.EDITOR) }
                KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                    val at = GotoInput.parse(gotoText)
                    gotoSelected = false
                    goFocus(Focus.EDITOR)
                    if (at != null) gotoLine(at.first, at.second)
                }
                KeyEvent.KEYCODE_DEL -> { gotoText = if (gotoSelected) "" else gotoText.dropLast(1); gotoSelected = false }
                else -> if (!ctrl && !alt) {
                    val c = event.unicodeChar
                    // THE COLON IS PART OF THE POSITION, not a typo: `42:10` is what a log prints and what a reader types.
                    if (c in '0'.code..'9'.code || c == ':'.code) { gotoText = (if (gotoSelected) "" else gotoText) + c.toChar(); gotoSelected = false } else return true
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
        if (alt && k == KeyEvent.KEYCODE_W) { wholeWord = !wholeWord; runSearch(false); return true }
        if (ctrl) return when (k) {
            KeyEvent.KEYCODE_A -> { if (inReplField) replSel = replText.isNotEmpty() else findApply(findField().also { it.selectAll() }); true }
            KeyEvent.KEYCODE_C -> { setClipboard(if (inReplField) replText else findText); true }
            KeyEvent.KEYCODE_X -> {
                setClipboard(if (inReplField) replText else findText)
                if (inReplField) { replText = ""; replSel = false } else { findApply(findField().also { it.cut() }); searchSoon() }
                true
            }
            KeyEvent.KEYCODE_V -> {
                val t = clipboardText().replace("\n", " ")
                if (t.isNotEmpty()) {
                    if (inReplField) { replText = (if (replSel) "" else replText) + t; replSel = false }
                    else { findApply(findField().also { it.paste(t) }); searchSoon() }
                }
                true
            }
            // Ctrl+F on a bar that is already open selects the query again, as it does from the editor (and in VS Code):
            // without it the next typing is appended to the old query ('l' + 'line of text 9000' read 'lline of text 9000').
            KeyEvent.KEYCODE_F -> { replMode = false; inReplField = false; findApply(findField().also { it.selectAll() }); true }
            KeyEvent.KEYCODE_H -> { replMode = true; true }
            else -> false // other shortcuts (save, tabs, ...) keep working
        }
        when (k) {
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> closeBar()
            KeyEvent.KEYCODE_TAB -> if (replMode) { inReplField = !inReplField; replSel = false }
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                // the same rule as the search itself: with the pane open, Enter walks the pane's matches
                if (preview != null) {
                    findInfo = if (shift) previewCtl.previousMatch() else previewCtl.nextMatch()
                    return true
                }
                val s = editor?.searcher ?: return true
                runCatching {
                    if (inReplField) { s.replaceCurrentMatch(replText); s.gotoNext() }
                    else if (shift) s.gotoPrevious() else s.gotoNext()
                }
                handler.postDelayed({ refreshInfo() }, 100)
            }
            KeyEvent.KEYCODE_DEL -> {
                if (inReplField) { replText = if (replSel) "" else TextOps.dropLastCodePoint(replText); replSel = false } else { findApply(findField().also { it.backspace() }); searchSoon() }
            }
            else -> if (!alt) {
                val c = event.unicodeChar
                if (c > 31 && c != 127) {
                    if (inReplField) { replText = (if (replSel) "" else replText) + c.toChar(); replSel = false } else { findApply(findField().also { it.type(c.toChar()) }); searchSoon() }
                }
            }
        }
        return true
    }

    /**
     * View: Set the Font Size... - ask for a size in sp and apply it through the same path Zoom In/Out use, clamped to
     * the range the settings page offers. A reader who knows they want 18 does not want to press Zoom In four times, and
     * the size is the app's (editor AND terminals), so this is the one place it is set. A number it cannot read or one
     * out of range is refused with the accepted range.
     */
    /**
     * Settings: Set the Line Spacing... - a multiplier on the font's own line height, asked for and clamped to
     * [Settings.SPACING_MIN]..[Settings.SPACING_MAX]. On a phone the default is tight enough that a long line of code is
     * hard to track, and the fix is one number rather than a new font. The value goes through [changeSettings], so it
     * travels the same path the settings page uses (live state, prefs and settings.json), and both editors get it.
     */
    /**
     * Edit: Duplicate the Selected Lines - `Duplicate Line` copies the CARET's line and `Duplicate Selection` copies the
     * selected TEXT in place, so a reader with three lines selected who wants them again underneath has to copy, move the
     * caret past the block and paste. [LineDuplicate.plan] answers the block's range and the text that replaces it (the
     * block, a newline, the block again), so the whole thing is one replacement, one batch edit and one undo, with the
     * COPY left selected - a second run therefore duplicates the copy, which is what pressing it twice means. A range
     * that is not a range is refused out loud.
     */
    /**
     * Edit: Copy the Selection as a Single Line - the fold `Flatten the Selection to One Line` makes, WITHOUT the edit:
     * a paragraph pasted into a chat box, a form field or a commit subject wants one line, and the source has to stay as
     * it was, because an undo in the middle of other work is a way to lose the other work. [CopyFlat.of] answers the
     * folded text and refuses only an empty or all-whitespace selection - text that was already flat is still copied,
     * which is the one case the editing command answers null for.
     */
    /**
     * File: Copy the File's Statistics - a commit message, a bug report or a review comment wants a file's size and
     * shape, and `Edit: Count Words and Characters` counts a SELECTION, not a file: the size on disk is not in the buffer
     * at all, because the buffer is decoded text while the file carries an encoding, a BOM and a line-ending convention
     * that change the byte count. [FileStats.line] takes the bytes the caller has (the file's, when there is one) and the
     * text from the buffer, and answers one sentence. A tab with no file is refused out loud.
     */
    private fun copyFileStatistics() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyStats", "No file is open"); return }
        val text = doc.content.toString()
        val bytes = runCatching { doc.uri?.let { contentResolver.openInputStream(it)?.use { s -> s.readBytes().size.toLong() } } }.getOrNull()
        val line = FileStats.line(bytes ?: text.toByteArray().size.toLong(), text)
        setClipboard(line)
        say("file.copyStats", line)
    }

    private fun copySelectionFlat() {
        val ed = editor ?: run { say("edit.copyFlattened", "No editor to read"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.copyFlattened", "Select the text to copy first"); return }
        val out = CopyFlat.of(ed.text.subSequence(c.left, c.right).toString())
        if (out == null) { say("edit.copyFlattened", "Nothing to copy: the selection is blank"); return }
        setClipboard(out)
        say("edit.copyFlattened", "Copied " + out.length + " character(s) on one line")
    }

    private fun duplicateSelectedLines() {
        val ed = editor ?: run { say("edit.duplicateLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.duplicateLines", "No file is open"); return }
        val c = ed.cursor
        val first = minOf(c.leftLine, c.rightLine)
        val last = maxOf(c.leftLine, c.rightLine)
        val t = ed.text
        val plan = LineDuplicate.plan(t.toString(), first, last)
        if (plan == null) { say("edit.duplicateLines", "Nothing to duplicate: that line range is not in the document"); return }
        t.beginBatchEdit()
        try {
            t.replace(plan.start, plan.end, plan.text)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(plan.copyStart)
        val q = t.indexer.getCharPosition(plan.copyEnd)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.duplicateLines", "Duplicated " + (last - first + 1) + " line(s)")
    }

    private fun setLineSpacing() {
        promptInput("line spacing (" + Settings.SPACING_MIN + "-" + Settings.SPACING_MAX + ")") { spec ->
            val v = spec.trim().toFloatOrNull()
            if (v == null || v < Settings.SPACING_MIN || v > Settings.SPACING_MAX) {
                say("settings.lineSpacing", "Use a spacing from " + Settings.SPACING_MIN + " to " + Settings.SPACING_MAX)
                return@promptInput
            }
            changeSettings { it.copy(lineSpacing = v) }
            listOf(ed1, ed2).forEach { it?.setLineSpacing(0f, lineSpacing) }
            say("settings.lineSpacing", "Line spacing " + lineSpacing)
        }
    }

    private fun setFontSize() {
        promptInput("font size in sp (" + Settings.FONT_MIN.toInt() + "-" + Settings.FONT_MAX.toInt() + ")") { spec ->
            val v = spec.trim().toFloatOrNull()
            if (v == null || v < Settings.FONT_MIN || v > Settings.FONT_MAX) {
                say("view.fontSize", "Use a size from " + Settings.FONT_MIN.toInt() + " to " + Settings.FONT_MAX.toInt())
                return@promptInput
            }
            fontSize = v
            listOf(ed1, ed2).forEach { it?.setTextSize(fontSize) }
            terms.forEach { it.setTextSize(LocalShell.sizeSp(fontSize)) }
            prefs.edit().putFloat("font", fontSize).apply()
            say("view.fontSize", "Font size " + (if (fontSize == fontSize.toInt().toFloat()) fontSize.toInt().toString() else fontSize.toString()) + " sp")
        }
    }

    /**
     * Settings: Set the Tab Size... - ask for a width in columns and apply it through [changeSettings], so the setting
     * goes through the same path the settings page uses (live state, prefs and settings.json) and the indent unit the
     * Tab key, Ctrl+] and the bracket helpers read is the one that changed. A reader who knows they want two columns does
     * not want to open the settings page and drag a slider. A number it cannot read or one outside
     * `Settings.TAB_MIN`..`TAB_MAX` is refused with the accepted range.
     */
    private fun setTabSize() {
        promptInput("tab size in columns (" + Settings.TAB_MIN + "-" + Settings.TAB_MAX + ")") { spec ->
            val n = spec.trim().toIntOrNull()
            if (n == null || n < Settings.TAB_MIN || n > Settings.TAB_MAX) {
                say("settings.tabSize", "Use a size from " + Settings.TAB_MIN + " to " + Settings.TAB_MAX)
                return@promptInput
            }
            changeSettings { it.copy(tabSize = n) }
            say("settings.tabSize", "Tab size " + n)
        }
    }

    /**
     * Settings: Set the Autosave Delay... - ask for the delay in milliseconds and apply it through [changeSettings], the
     * same path the settings page uses, clamped to `Settings.DELAY_MIN`..`DELAY_MAX`. The delay only matters when
     * autosave is on the AFTER_DELAY mode, and the status line says so when it is not, rather than pretending the number
     * did something. A number it cannot read or one out of range is refused with the accepted range.
     */
    private fun setAutosaveDelay() {
        promptInput("autosave delay in ms (" + Settings.DELAY_MIN + "-" + Settings.DELAY_MAX + ")") { spec ->
            val n = spec.trim().toIntOrNull()
            if (n == null || n < Settings.DELAY_MIN || n > Settings.DELAY_MAX) {
                say("settings.autosaveDelay", "Use a delay from " + Settings.DELAY_MIN + " to " + Settings.DELAY_MAX + " ms")
                return@promptInput
            }
            changeSettings { it.copy(autosaveDelayMs = n) }
            val seconds = if (n % 1000 == 0) " (" + (n / 1000) + "s)" else ""
            say("settings.autosaveDelay", "Autosave delay " + n + " ms" + seconds + (if (autosaveMode == AutosaveMode.AFTER_DELAY) "" else " - autosave is off"))
        }
    }

    /**
     * Settings: Toggle Insert Spaces - what the Tab key inserts, spaces or a real tab, through [changeSettings] so the
     * setting goes through the same path the settings page uses and `IndentStyle.insertSpaces` (which the Tab key,
     * Ctrl+] and the bracket helpers read) is what changed. The width of the spaces is the tab size, and the status line
     * names the new mode so a reader can see which one they are in.
     */
    private fun toggleInsertSpaces() {
        val next = !IndentStyle.insertSpaces
        changeSettings { it.copy(insertSpaces = next) }
        say("settings.toggleInsertSpaces", if (next) "Tab inserts spaces (" + IndentStyle.tabSize + ")" else "Tab inserts a tab character")
    }

    /**
     * Settings: Set the Autosave Mode... - the three modes as a list with the current one marked, instead of two toggles
     * that each flip one mode and leave the reader guessing which is on. Picking one goes through [setAutoSaveMode], the
     * same path the toggles use, so the preference, the mode and the status line all move together.
     */
    private fun pickAutosaveMode() {
        val modes = AutosaveMode.values().toList()
        showList(modes.map { m ->
            val label = when (m) {
                AutosaveMode.OFF -> "Off"
                AutosaveMode.AFTER_DELAY -> "After a delay (" + autosaveDelayMs + " ms)"
                AutosaveMode.ON_FOCUS_CHANGE -> "When the app goes to the background"
            }
            PRow(if (m == autosaveMode) label + "  (current)" else label) { setAutoSaveMode(m) }
        }, "auto save")
    }

    private fun zoom(d: Float) {
        fontSize = (fontSize + d).coerceIn(8f, 40f)
        listOf(ed1, ed2).forEach { it?.setTextSize(fontSize) }   // both split panes
        terms.forEach { it.setTextSize(LocalShell.sizeSp(fontSize)) }   // and every terminal: the size setting is the app's, not the editor's
        prefs.edit().putFloat("font", fontSize).apply()
    }

    /**
     * View: Reset Zoom - zoom in/out persist, so on a phone a reader who enlarged a file had no way back to the
     * normal size except pressing Zoom Out until the cap. Reset goes through the SAME [zoom] path with the delta to
     * the Settings default (not an assignment of its own), so both split editors, every terminal, the state and the
     * saved `font` pref agree exactly as after a Zoom In, and the status toast names the size.
     */
    private fun resetZoom() {
        zoom(Settings().fontSize - fontSize)
        toast("Zoom reset to ${fontSize.toInt()} sp")
    }

    private fun toggleWrap() {
        wrap = !wrap
        listOf(ed1, ed2).forEach { it?.setWordwrap(wrap, true, true) }
        toast(if (wrap) "Word wrap on" else "Word wrap off")
    }

    /**
     * View: Toggle Line Numbers - the gutter is a column of digits the reader needs against a stack trace and does not
     * need in prose, where the width is worth more than the numbers. The state is persisted with the rest of the
     * settings (`lineNumbers` in settings.json, `lineNumbers` in prefs) and applied to BOTH editors, because a split
     * with one gutter and one not is not a state anyone asked for.
     */
    private fun toggleLineNumbers() {
        lineNumbersOn = !lineNumbersOn
        listOf(ed1, ed2).forEach { it?.setLineNumberEnabled(lineNumbersOn) }
        prefs.edit().putBoolean("lineNumbers", lineNumbersOn).putFloat("lineSpacing", lineSpacing).apply()
        persistSettingsFile()
        toast(if (lineNumbersOn) "Line numbers on" else "Line numbers off")
    }

    /** The status line follows the caret itself after an indent, so a late selection event or a stale saved caret cannot leave an old column. */
    private fun syncCaretStatus(ed: CodeEditor) {
        val l = ed.cursor.leftLine; val c = ed.cursor.leftColumn
        cursorText = "Ln ${l + 1}, Col ${c + 1}"
        docs.getOrNull(active)?.takeIf { ed.tag === it }?.let { it.setCaret((ed as? KpEditor)?.primaryPane ?: true, l, c, true) }
        (ed as? KpEditor)?.let { caretRead(it) }
    }

    /**
     * Ctrl+/ from all three ways it arrives - the palette command, the key binding and the raw key - so the answer is
     * the same from each. [EditOps.toggleComment] returns false for a language with no comment at all, and every caller
     * used to drop that value: the chord did nothing and said nothing, which is indistinguishable from a key that never
     * reached the editor. [CommentSyntax.noComment] is the sentence instead, on the status line and under one log id.
     */
    private fun toggleCommentHere() {
        val doc = docs.getOrNull(active)
        editOp { if (!EditOps.toggleComment(it, doc?.scope)) say("edit.comment", CommentSyntax.noComment(doc?.scope)) }
    }

    /**
     * Shift+Alt+A from the palette, a user binding and the raw key all arrive here. A language with no block
     * delimiters says why instead of dropping the press, and a language that has line comments points at Ctrl+/.
     */
    private fun toggleBlockCommentHere() {
        val doc = docs.getOrNull(active)
        editOp { if (!EditOps.toggleBlockComment(it, doc?.scope)) say("edit.blockComment", CommentSyntax.noBlockComment(doc?.scope)) }
    }

    /**
     * Edit: Detect Indentation From This File - read the shape the document already has and adopt it as the editor's.
     *
     * THE ADOPTION GOES THROUGH changeSettings, not around it, so the three places that answer "what does Tab insert" -
     * [IndentStyle], the settings panel's toggle and settings.json - cannot end up disagreeing. It is one app-wide
     * setting and the message says so: the reader is told what was read and what Tab now does, rather than finding out
     * on the next keystroke. A file the detector cannot read changes nothing and says that too, because a default
     * applied silently is worse than no answer.
     */
    /**
     * Edit: Convert Indentation to Spaces / to Tabs - rewrite the whole document's indentation at the settings' width,
     * as one undo step, and say how many lines changed.
     *
     * THE COUNT IS THE REPORT because the file itself may not show it: a two-line file converting to what it already is
     * produces no visible change at all, and "0 lines" is the answer that says the command ran rather than the key being
     * swallowed.
     */
    /**
     * File: Copy Path / Copy Relative Path - the two answers [DocPath] defines, on the clipboard and said out loud.
     *
     * THE MESSAGE NAMES WHAT WAS COPIED, because a clipboard write is invisible: "Copied sub/a.py" is the only way the
     * reader knows which of the two answers they got. When there is no relative path the reason is said rather than an
     * empty clipboard - no folder open, or a file outside it - since a path that silently fell back to the name would
     * resolve somewhere the reader did not mean.
     */
    /**
     * Edit: Copy / Copy Line - the selection when there is one, the caret's line when there is not.
     *
     * A PHONE CANNOT SELECT ONE LINE BY HAND, so "no selection" is the normal state of these keys, and both of them used to do
     * nothing at all there. The line copy takes its newline with it ([LineClip]) and says what it copied, because a clipboard
     * write is otherwise invisible - the reader's next paste is where they find out which of the two happened.
     */
    private fun copyLineOrSelection() {
        val ed = editor ?: return
        if (ed.cursor.isSelected) { ed.copyText(); return }
        val line = ed.cursor.leftLine
        setClipboard(LineClip.lineText(ed.text.getLineString(line), line == ed.text.lineCount - 1))
        say("edit.copy", "Copied line ${line + 1}")
    }

    /**
     * Edit: Insert Current File Name / Path - the active tab's basename or full device path inserted at the caret (or
     * over the selection) through [EditOps.insertAtCaret], so a note or command can reference the open file without
     * typing the path. No file/no name is refused; the doc is marked dirty and the insert is reported.
     */
    private fun insertFileInfo(fullPath: Boolean) {
        val id = if (fullPath) "edit.insertFilePath" else "edit.insertFileName"
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val ed = editor ?: run { say(id, "No editor to insert into"); return }
        val text = if (fullPath) DocPath.full(doc.uri?.toString(), doc.name) else DocPath.fileName(doc.name)
        if (text.isEmpty() || !EditOps.insertAtCaret(ed, text)) { say(id, "This tab has no file name"); return }
        doc.dirty = true
        say(id, "Inserted $text")
    }

    /**
     * Edit: Insert Date / Insert Date and Time - the stamp a note, changelog line or log entry starts with, inserted at
     * the caret (or over the selection) through [EditOps.insertAtCaret] so it is one undo. The clock is read here and
     * handed to [StampText], which only decides the shape; a tab with no editor is refused and the insert is reported.
     */
    private fun insertStamp(withTime: Boolean) {
        val id = if (withTime) "edit.insertDateTime" else "edit.insertDate"
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val ed = editor ?: run { say(id, "No editor to insert into"); return }
        val now = java.time.LocalDateTime.now()
        val text = if (withTime) StampText.dateTime(now.year, now.monthValue, now.dayOfMonth, now.hour, now.minute)
        else StampText.date(now.year, now.monthValue, now.dayOfMonth)
        if (!EditOps.insertAtCaret(ed, text)) { say(id, "Nothing to insert"); return }
        doc.dirty = true
        say(id, "Inserted $text")
    }

    /**
     * Edit: Copy Word at Caret - the word the caret is in or touches on its left ([MultiOps.wordAt]'s rule) on the
     * clipboard, without selecting it first: on a phone selecting one word by hand is the awkward gesture this avoids.
     * A caret over whitespace/punctuation is refused with a message rather than copying an empty string.
     */
    private fun copyWordAtCaret() {
        val ed = editor ?: run { say("edit.copyWord", "No editor to copy from"); return }
        val text = ed.text.toString()
        val at = MultiOps.wordAt(text, ed.cursor.left)
        if (at == null) { say("edit.copyWord", "No word at the caret"); return }
        val word = text.substring(at.first, at.second)
        setClipboard(word)
        say("edit.copyWord", "Copied $word")
    }

    /**
     * Edit: Copy the Selection with Line Numbers - the selected lines with their real document line numbers in front,
     * right-aligned and separated by `: `, through [NumberedCopy.format]: "here is the loop that fails, lines 41 to 47"
     * is how a reader asks for help, and the numbers are the part a phone cannot give them by copying. The whole
     * document is used when nothing is selected; the count is reported.
     */
    private fun copyNumberedSelection() {
        val ed = editor ?: run { say("edit.copyNumbered", "No editor to copy from"); return }
        val t = ed.text
        val c = ed.cursor
        val first = c.leftLine
        val text = if (c.isSelected) t.substring(c.left, c.right) else t.toString()
        if (text.isEmpty()) { say("edit.copyNumbered", "Nothing to copy"); return }
        val out = NumberedCopy.format(text, first)
        setClipboard(out)
        say("edit.copyNumbered", "Copied " + out.count { it == '\n' } + " numbered line(s)")
    }

    /**
     * Edit: Copy the Selection as a Code Block - the selection wrapped in a fenced block whose language tag comes from
     * the tab's own scope, so a snippet pasted into a chat, an issue or a note is highlighted without the reader typing
     * the tag. The fence and the tag are [MdCodeBlock]'s (the same builder Wrap in Code Block uses, so a tag that would
     * break the fence is sanitised the same way) and the language is [Syntax.languageName]'s answer lower-cased, which
     * is what a fence in the wild carries. Nothing selected is refused: an empty fence is not a snippet.
     */
    private fun copySelectionAsCodeBlock() {
        val doc = docs.getOrNull(active) ?: run { say("edit.copyFence", "No file is open"); return }
        val ed = editor ?: run { say("edit.copyFence", "No editor to copy from"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.copyFence", "Select the code to copy first"); return }
        val body = ed.text.substring(c.left, c.right)
        if (body.isBlank()) { say("edit.copyFence", "Nothing to copy"); return }
        val tag = MdCodeBlock.infoString(Syntax.languageName(doc.scope, doc.name))
        val out = MdCodeBlock.wrap(body, tag)
        setClipboard(out)
        say("edit.copyFence", if (tag.isEmpty()) "Copied as a plain code block" else "Copied as a " + tag + " code block")
    }

    /** Edit: Cut / Cut Line - the selection when there is one, the whole line otherwise, in one undo step. */
    private fun cutLineOrSelection() {
        val ed = editor ?: return
        if (ed.cursor.isSelected) { ed.cutText(); return }
        val t = ed.text
        val line = ed.cursor.leftLine
        val last = t.lineCount - 1
        val len = t.getLineString(line).length
        val prev = if (line > 0) t.getLineString(line - 1).length else 0
        setClipboard(LineClip.lineText(t.getLineString(line), line == last))
        val del = LineClip.deleteSpan(line, t.lineCount, len, prev) ?: return
        t.beginBatchEdit()
        try {
            t.delete(del.fromLine, del.fromCol, del.toLine, del.toCol)
        } finally {
            t.endBatchEdit()
        }
        say("edit.cut", "Cut line ${line + 1}")
    }

    /**
     * File: Copy Line Reference - `path:line:col` for the caret, the shape a message, a compiler and a `file:line` link all use.
     *
     * The column is the caret's, not the selection's start, so a reader who selected a word and then asked for the reference gets the
     * place they are looking at. It says what it copied, because a clipboard write is otherwise invisible.
     */
    /**
     * File: Copy Folder Path - the directory the open file sits in, which is the one thing a reader needs to `cd` there or to point a
     * picker at it. A file the app cannot place (a remote tab, another provider) says why instead of copying a guess.
     */
    private fun copyFolderPath() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyFolderPath", "No file is open"); return }
        val folder = DocPath.folder(doc.uri?.toString())
        if (folder == null) { say("file.copyFolderPath", "This file has no folder the app can name"); return }
        setClipboard(folder)
        say("file.copyFolderPath", "Copied $folder")
    }

    /** File: Copy Folder Name - just the folder's own last segment, on the clipboard and said out loud. */
    private fun copyFolderName() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyFolderName", "No file is open"); return }
        val name = DocPath.folderName(DocPath.folder(doc.uri?.toString()))
        if (name == null) { say("file.copyFolderName", "This file has no folder name the app can name"); return }
        setClipboard(name)
        say("file.copyFolderName", "Copied $name")
    }

    /**
     * Terminal: Copy Output - the last rows the pane can show, on the clipboard, so a build error or a stack trace leaves the app
     * without twenty rows of finger-selection. [TerminalText] trims only the empty tail the screen keeps below the prompt.
     */
    /**
     * Terminal: Find in Output - search the rows the pane can show and name the one that matched.
     *
     * THE ANSWER IS THE LINE, not a jump: the pane's scrolling belongs to its own view, so this says "line N: <text>" on the status
     * line and leaves the reader where they are. That is honest and it is still the thing a phone reader needs - which line of a long
     * build said the thing - and a jump can be added when a device row can judge it (BLOCKED.md).
     */
    private fun findInTerminal() {
        val t = term ?: run { say("terminal.find", "No terminal is open"); return }
        promptInput("find in the terminal output (Enter alone = next match)") { q ->
            // ENTER ALONE ASKS FOR THE NEXT MATCH. A string that appears five times in a build log was unreachable past its first
            // occurrence: the command always started at row 0, so the answer never changed however often it was run.
            val needle = if (q.isBlank()) termFindQ else q.trim()
            if (needle.isEmpty()) { say("terminal.find", "Nothing searched yet"); return@promptInput }
            val from = if (q.isBlank()) termFindRow + 1 else 0
            termFindQ = needle
            val rows = t.recentLines(200)
            val hit = TerminalText.find(rows, needle, from) ?: TerminalText.find(rows, needle, 0)
            if (hit == null) {
                termFindRow = -1
                say("terminal.find", "No match for \"$needle\"")
                return@promptInput
            }
            termFindRow = hit.first
            say("terminal.find", "Line ${hit.first + 1}: " + rows[hit.first].trim().take(120))
        }
    }

    /**
     * Terminal: Find Previous in Output - the backward walk over the same 200 rows and the same remembered query as
     * [findInTerminal]. Enter alone steps to the row before the last match and wraps to the bottom when there is none
     * above; a fresh query starts from the last row. Reports "Line N: <text>" (or 'No match') on the status line.
     */
    private fun findInTerminalPrev() {
        val t = term ?: run { say("terminal.findPrev", "No terminal is open"); return }
        promptInput("find previous in the terminal output (Enter alone = previous match)") { q ->
            val rows = t.recentLines(200)
            val needle = if (q.isBlank()) termFindQ else q.trim()
            if (needle.isEmpty()) { say("terminal.findPrev", "Nothing searched yet"); return@promptInput }
            val before = if (q.isBlank() && termFindRow >= 0) termFindRow else rows.size
            val hit = TerminalText.findBack(rows, needle, before) ?: TerminalText.findBack(rows, needle, rows.size)
            if (hit == null) {
                termFindRow = -1
                say("terminal.findPrev", "No match for \"$needle\"")
                return@promptInput
            }
            termFindQ = needle
            termFindRow = hit.first
            say("terminal.findPrev", "Line ${hit.first + 1}: " + rows[hit.first].trim().take(120))
        }
    }

    /** The last search the terminal find ran, so Enter alone can walk to the next match (see findInTerminal). */
    private var termFindQ = ""
    private var termFindRow = -1

    private fun copyTerminalOutput() {
        val t = term ?: run { say("terminal.copyOutput", "No terminal is open"); return }
        val text = TerminalText.copy(t.recentLines(200))
        if (text.isEmpty()) { say("terminal.copyOutput", "The terminal has no output to copy"); return }
        setClipboard(text)
        say("terminal.copyOutput", "Copied ${text.count { it == '\n' } + 1} line(s) of terminal output")
    }

    /**
     * Terminal: Paste from Clipboard - the phone's route for a command or path copied elsewhere: with no hardware
     * keyboard there is no Ctrl+Shift+V to reach [TerminalPane.paste]. Empty clipboard and a missing terminal are said
     * out loud rather than swallowed; a real paste brings the terminal on screen and leaves the caret focused there.
     */
    private fun pasteIntoTerminal() {
        val t = term ?: run { say("terminal.paste", "No terminal is open"); return }
        val text = clipboardText()
        if (text.isEmpty()) { say("terminal.paste", "The clipboard is empty"); return }
        termOpen = true
        goFocus(Focus.TERMINAL)
        t.paste()
        say("terminal.paste", "Pasted ${text.length} character(s) into the terminal")
    }

    /** Terminal: Home / End - delegates to the pane's CSI sequence and names the missing terminal. */
    private fun terminalEdge(end: Boolean) {
        if (term?.sendEdge(end) != true) say("terminal.edge", if (end) "No terminal to send End to" else "No terminal to send Home to")
    }

    /** Terminal: Cursor Up/Down/Left/Right - delegates to the pane's CSI sequence and names the missing terminal. */
    private fun terminalCursor(direction: Char) {
        if (term?.sendCursor(direction) != true) say("terminal.cursor", "No terminal to send a cursor key to")
    }

    private fun copyLineRef() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyLineRef", "No file is open"); return }
        val ed = editor ?: run { say("file.copyLineRef", "No editor to read a position from"); return }
        val ref = DocPath.lineRef(doc.uri?.toString(), doc.name, ed.cursor.leftLine, ed.cursor.leftColumn)
        setClipboard(ref)
        say("file.copyLineRef", "Copied $ref")
    }

    /** File: Copy File Name - just the basename, on the clipboard and said out loud. */
    private fun copyFileName() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyFileName", "No file is open"); return }
        val name = DocPath.fileName(doc.name)
        if (name.isEmpty()) { say("file.copyFileName", "This tab has no file name"); return }
        setClipboard(name)
        say("file.copyFileName", "Copied $name")
    }

    /**
     * File: Copy Shell-Quoted Path - the active file's full path through [DocPath.shellQuote], so a path with spaces or
     * quotes pastes into a terminal command as one word. Uses the same [DocPath.full] fallback as Copy Path; the
     * quoted string is copied and named on the status line.
     */
    private fun copyShellPath() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyShellPath", "No file is open"); return }
        val path = DocPath.full(doc.uri?.toString(), doc.name)
        if (path.isEmpty()) { say("file.copyShellPath", "This tab has no path to quote"); return }
        val quoted = DocPath.shellQuote(path)
        setClipboard(quoted)
        say("file.copyShellPath", "Copied $quoted")
    }

    /**
     * File: Copy as Markdown Link - `[name](path)` on the clipboard, for a note, a wiki page or a commit message that
     * points at another file. The label is the file's name and the target is the same [DocPath.full] Copy Path uses;
     * [MdInline.link] shapes the answer, so a name with brackets is escaped and a path with spaces gets the `<...>`
     * form, exactly as Insert Link would write it. A tab with no file or no name is refused.
     */
    private fun copyMarkdownLink() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyMarkdownLink", "No file is open"); return }
        val name = DocPath.fileName(doc.name)
        val path = DocPath.full(doc.uri?.toString(), doc.name)
        if (name.isEmpty() || path.isEmpty()) { say("file.copyMarkdownLink", "This tab has no path to link"); return }
        val link = MdInline.link(name, path) ?: run { say("file.copyMarkdownLink", "This tab has no path to link"); return }
        setClipboard(link)
        say("file.copyMarkdownLink", "Copied " + link)
    }

    /**
     * File: Copy This File's Folder - the folder the OPEN file sits in, on the clipboard. Copy Folder Path is the
     * explorer's selected folder, which is a different thing when the reader is working in a tab; a command that has to
     * be run in the folder of the file it is about is the case this serves. No file or no folder in the path is refused.
     */
    private fun copyThisFileFolder() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyFileFolder", "No file is open"); return }
        val folder = DocPath.folder(doc.uri?.toString())
        if (folder == null) { say("file.copyFileFolder", "This tab has no folder"); return }
        setClipboard(folder)
        say("file.copyFileFolder", "Copied " + folder)
    }

    /**
     * File: Copy This File's Name Without Extension - `notes.md` -> `notes`, through [DocPath.fileStem]: a note that
     * refers to another file by its stem, or a command that builds a name from it, needs this and the phone has no way
     * to select part of a file name. A tab with no name is refused.
     */
    private fun copyThisFileStem() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyFileStem", "No file is open"); return }
        val stem = DocPath.fileStem(doc.name)
        if (stem.isEmpty()) { say("file.copyFileStem", "This tab has no name"); return }
        setClipboard(stem)
        say("file.copyFileStem", "Copied " + stem)
    }

    /**
     * File: Copy the Selection's Line Range - `path:40-52` (or `path:40` for one line) on the clipboard, the shape a
     * review comment uses, through [DocPath.rangeRef]. Copy Line Reference gives a single line:col; a reader who has
     * selected the block they are talking about has the range already and should not have to type its end. The caret's
     * own line is used when nothing is selected.
     */
    private fun copySelectionRangeRef() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyRangeRef", "No file is open"); return }
        val ed = editor ?: run { say("file.copyRangeRef", "No editor to read a selection from"); return }
        val c = ed.cursor
        val ref = DocPath.rangeRef(doc.uri?.toString(), doc.name, c.leftLine, c.rightLine)
        setClipboard(ref)
        say("file.copyRangeRef", "Copied " + ref)
    }

    /**
     * File: Copy the Open Tabs - the tab strip as text, one tab per line, through [TabListText.format]: "what am I
     * working on?" is a question a reader answers by scrolling a strip that shows three tabs at a time on a phone, and
     * the answer belongs in a message rather than in a description of one. Each line carries the tab's name, a `*` when
     * it has unsaved changes and its path when the app can name one; no tabs open is refused.
     */
    private fun copyOpenTabs() {
        val tabs = docs.map { d ->
            TabListText.Tab(d.name, DocPath.full(d.uri?.toString(), d.name).takeIf { it != d.name }, d.dirty)
        }
        val text = TabListText.format(tabs)
        if (text == null) { say("file.copyTabs", "No tabs are open"); return }
        setClipboard(text)
        say("file.copyTabs", "Copied " + tabs.size + " tab(s)")
    }

    /**
     * File: Copy This File's URI - the active file's device path as a `file://` URI through [FileUri.of], for a browser, a
     * `curl` command or a share sheet. A plain path is not a URI: a space ends the URL and a `#` starts a fragment, so a
     * path with either in it opens the wrong file or nothing. A tab with no path is refused.
     */
    private fun copyThisFileUri() {
        val doc = docs.getOrNull(active) ?: run { say("file.copyFileUri", "No file is open"); return }
        val uri = FileUri.of(DocPath.full(doc.uri?.toString(), doc.name))
        if (uri == null) { say("file.copyFileUri", "This tab has no path"); return }
        setClipboard(uri)
        say("file.copyFileUri", "Copied " + uri)
    }

    private fun copyDocPath(relative: Boolean) {
        val doc = docs.getOrNull(active) ?: run { say("file.copyPath", "No file is open"); return }
        val root = projectFsPath()
        val uri = doc.uri?.toString()
        if (!relative) {
            val path = DocPath.full(uri, doc.name)
            setClipboard(path)
            say("file.copyPath", "Copied $path")
            return
        }
        val rel = DocPath.relative(root, uri, doc.name)
        if (rel == null) {
            say("file.copyRelativePath", if (root == null) "No folder is open, so there is no relative path" else "This file is outside the open folder, so there is no relative path")
            return
        }
        setClipboard(rel)
        say("file.copyRelativePath", "Copied $rel")
    }

    private fun convertIndent(ed: CodeEditor, toSpaces: Boolean, selectionOnly: Boolean = false) {
        val hadSelection = ed.cursor.isSelected
        val n = if (selectionOnly) EditOps.convertIndentSelection(ed, toSpaces, IndentStyle.tabSize)
                else EditOps.convertIndent(ed, toSpaces, IndentStyle.tabSize)
        val what = if (toSpaces) "spaces" else "tabs"
        val scope = if (selectionOnly && hadSelection) "selected " else ""
        toast(if (n == 0) "Already indented with $what" else "Converted $n ${scope}line(s) to $what")
    }

    private fun detectIndentation() {
        val text = editor?.text?.toString()
        if (text == null) { say("edit.detectIndent", "No editor to read"); return }
        val g = IndentDetect.detect(text)
        if (g == null) {
            say("edit.detectIndent", "This file's indentation is not clear, so the setting was left alone")
            return
        }
        if (g.tabs) {
            changeSettings { it.copy(insertSpaces = false) }
            say("edit.detectIndent", "This file indents with tabs; Tab now inserts a tab")
        } else {
            changeSettings { it.copy(tabSize = g.width, insertSpaces = true) }
            say("edit.detectIndent", "This file indents with ${g.width} spaces; Tab now inserts ${g.width} spaces")
        }
    }

    private fun editOp(f: (CodeEditor) -> Unit) {
        editor?.let { f(it) }
    }

    /**
     * Edit: Show Completions - the same request Ctrl+Space makes, reachable from the palette because a phone
     * keyboard has no Ctrl. The editor's own completion component is asked (word completion outside Python, jedi in
     * Python), so the popup, its Up/Down/Enter/Esc handling and the snippet session stay the one implementation.
     */
    private fun requestCompletions() {
        editor?.getComponent(io.github.rosemoe.sora.widget.component.EditorAutoCompletion::class.java)?.requireCompletion()
    }

    private fun openPalette(mode: PalMode = PalMode.FILES) {
        query = ""
        paletteSel = 0
        palMode = mode
        palInfo = ""
        searchedQuery = ""
        palRows = emptyList()
        updateMatches()
        // Esc returns to the pane the palette was opened from: a terminal chord (Ctrl+Shift+P/G) must not
        // leave the next keystrokes in the file. Non-terminal callers keep the editor as before.
        palReturn = if (focus == Focus.TERMINAL) Focus.TERMINAL else Focus.EDITOR
        focus = Focus.PALETTE
        // CTRL+P DOES NOT WALK THE PROJECT. The quick-open list is fed by the tree's own listings (Workspace.loadRoot
        // and Workspace.refresh append what they found - see FileIndex), so a file that arrived after open is in the
        // list as soon as the tree has listed its folder, and opening the palette costs a match, not a scan.
        if (mode == PalMode.REMOTE) remoteCd(remoteFs.cwd.ifEmpty { null })
        if (mode == PalMode.GIT) loadGit()
        if (mode == PalMode.SYMBOLS) ensureSymbolIndex()
        if (mode == PalMode.RFILES) {
            palInfo = "Listing files..."
            Thread {
                try {
                    if (remoteFs.cwd.isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                    val out = remoteFs.exec("find ${shq(remoteFs.cwd)} -type f -not -path '*/.git/*' -not -path '*/node_modules/*' -not -path '*/__pycache__/*' 2>/dev/null | head -8000")
                    val l = out.lines().filter { it.isNotBlank() }
                    runOnUiThread { remoteAll = l; palInfo = "${l.size} files under ${remoteFs.cwd}"; updateMatches() }
                } catch (e: Throwable) { runOnUiThread { palInfo = "Failed: ${e.message}" } }
            }.start()
        }
    }

    private fun updateMatches() {
        // THE APP TIMES ITS OWN ANSWER, BECAUSE NOTHING ELSE ON THIS TREE CAN RESOLVE ONE SECOND. F03 claims Ctrl+P
        // lists a file out of a 5000-file folder in under 1 s, and the row that measures it (R16a-QUICKOPEN-1S) reads
        // this line: the row's own external instrument is a uiautomator dump, ~1 s per poll, which is wider than the
        // threshold it would have to judge - the same defect as the 8000 ms tripwire, one layer down. The number is the
        // match pass over the list the scan has published so far, which is the work the chord asks for. The row still
        // requires the file on screen and a tab after Enter, so this line cannot pass on its own word, and it carries
        // paths= so a query over a half-published list is not read as a slow search.
        val pt0 = if (perfLog) System.nanoTime() else 0L
        when (palMode) {
            PalMode.FILES -> {
                val ws = workspace
                if (ws != null && ws.files !== filesSrc) { filesSrc = ws.files; filePaths = ws.files.map { it.path } }
                // AN EMPTY QUERY IS NOT A SEARCH, IT IS "THE FILE I WAS JUST IN". A blank query used to take the first
                // eight paths the scan published, so Enter opened whichever file the scanner reached first and the list
                // read as a suggestion it was not. The session's own recent files come first, in the order they were
                // opened, and the scan order fills the rest - see FuzzySearch.recentFirst.
                matches = if (ws == null) emptyList() else if (query.isBlank())
                    FuzzySearch.recentFirst(filePaths, recentPathsIn(ws)).map { ws.files[it] }
                else FuzzySearch.filter(query, filePaths, 8, recentPathsIn(ws)).map { ws.files[it.index] }
                palRows = matches.map { e -> PRow(e.path) { openUri(e.uri) } }
            }
            PalMode.COMMANDS -> {
                // THE FIELD RANKS, AND A GROUP PREFIX CANNOT DECIDE THE TOP ROW. This filter was a bare subsequence test
                // in declaration order, and the query had its spaces stripped while the name did not: 'wrap' matched
                // "View: Show / Hide Terminal Panel" (the w in "View", r in "Terminal", a and p in "Panel") and that
                // command, declared above "View: Toggle Word Wrap", sat on top, so Enter ran it (run 48659090959's
                // F08-RUN, two dumps a second apart carrying the same list). Three tiers now, strongest first, with the
                // scorer the file list already uses as the tiebreaker inside a tier:
                //   0  the query is a whole word of the name ("Wrap")
                //   1  the query occurs consecutively in the name, case and spaces ignored ("gotoline")
                //   2  a loose subsequence, ordered by FuzzySearch's score
                // Both substring tiers compare stripped query against stripped name. Tier 2 still lets a prefix supply a
                // letter, which is right - a query naming the group ("view", "file") must find those commands - but it
                // can no longer outrank a command whose own words carry the query. An empty field keeps declaration
                // order: the list the palette opens with is not a ranking question.
                val q = query.lowercase().replace(" ", "")
                val ranked = if (q.isEmpty()) commands.take(10) else
                    commands.mapIndexedNotNull { i, c ->
                        val n = c.name.lowercase()
                        val score = FuzzySearch.score(q, n) ?: return@mapIndexedNotNull null
                        val tier = when {
                            n.split(' ', ':', '/', '-', '_').any { it == q } -> 0
                            n.replace(" ", "").contains(q) -> 1
                            else -> 2
                        }
                        Triple(tier, -score, i)
                    }.sortedWith(compareBy({ it.first }, { it.second }, { it.third }))
                        .take(10).map { commands[it.third] }
                // THE PALETTE'S ENTER IS A DOOR TOO, AND IT WAS THE ONE DOOR NOTHING COULD SEE. It called the entry's
                // own lambda, so a command reachable only from the palette ran without passing through runCmdId - the
                // one place that says which command ran. Naming the entry by its label is exactly what runCmdId's own
                // fallback already resolves (the Welcome page's shortcut rows come through the same fallback), so this
                // is the same command down the same path, with a line in the log that a row can read.
                // THE CHORD ON THIS ROW COMES FROM THE TABLE, AT DRAW TIME. It used to be `c.keys`, a literal
                // written beside the label - a second copy of a fact the table owns, and the two drifted: the palette
                // advertised Ctrl+Alt+T for "View: Cycle Color Theme" while the table bound ctrl+k ctrl+t, so the row
                // promised a chord keybindings.json could not reach and the table had never heard of.
                palRows = ranked.map { c -> PRow(c.name + chordSuffix(c.id)) { runCmdId(c.name) } }
            }
            PalMode.SEARCH -> {}
            PalMode.PROBLEMS -> palRows = ProblemsList.order(problems).also { palInfo = ProblemsList.header(it) }.map { d ->
                PRow(ProblemsList.row(d)) {
                    // THE COLUMN IS PART OF THE POSITION: jumping to the line alone dropped the reader at column 0 of a diagnostic that
                    // named column 20, which on a long line is a hunt. The row says line:col, so picking it lands there - clamped to the
                    // line the tab holds, the same rule gotoLine uses for a position past the end of a shortened line.
                    editor?.let { ed ->
                        val l = d.line.coerceIn(0, ed.text.lineCount - 1)
                        ed.jumpToLine(l)
                        val c = d.col.coerceIn(0, ed.text.getColumnCount(l))
                        ed.setSelectionRegion(l, c, l, c)
                    }
                }
            }
            PalMode.SYMBOLS -> palRows = symbolRows(query)
            PalMode.GIT -> {}
            // A SHORT LIST IS SEARCHED BY CONTAINS, A LONG ONE BY THE SCORER: see FuzzySearch.usesFuzzyForList. The same
            // palette shows a folder's children (a handful) and a file's symbols (hundreds), so the decision is per list
            // and not per mode.
            PalMode.LIST -> palRows = when {
                query.isEmpty() -> listAll.take(40)
                FuzzySearch.usesFuzzyForList(listAll.size) ->
                    FuzzySearch.filter(query, listAll.map { it.label }, 40).map { listAll[it.index] }
                else -> listAll.filter { it.label.contains(query, ignoreCase = true) }.take(40)
            }
            PalMode.INPUT -> palRows = emptyList()
            PalMode.RGREP -> {}
            PalMode.RFILES -> {
                // AN EMPTY QUERY IS NOT A SEARCH, AND A REMOTE TREE HAS NO RECENT LIST TO STAND IN FOR ONE. The local
                // list answers a blank query with the session's recent files (FuzzySearch.recentFirst), read from the
                // stored recent URIs and matched against this workspace's files; there is no such record for a remote
                // tree, and feeding the local one in would show files from another machine under a remote heading -
                // worse than saying nothing. So it says what it has: how many files, and that typing is how to search.
                palRows = if (query.isBlank())
                    listOf(PRow("type to search ${remoteAll.size} file(s) under ${remoteFs.cwd}") {})
                else FuzzySearch.filter(query, remoteAll, 10).map { m -> val pth = m.text; PRow(pth.removePrefix(remoteFs.cwd).trimStart('/')) { openRemote(pth) } }
            }
            PalMode.REMOTE -> {
                val q = query.lowercase()
                val base = remoteFs.cwd
                val up = PRow("../", true) { remoteCd(parentOf(base)) }
                palRows = (if (q.isEmpty()) listOf(up) else emptyList()) + remoteList.filter { q.isEmpty() || it.name.lowercase().contains(q) }.take(30).map { e ->
                    val full = (if (base.endsWith("/")) base else "$base/") + e.name
                    if (e.isDir) PRow(e.name + "/", true) { remoteCd(full) } else PRow(e.name) { openRemote(full) }
                }
            }
        }
        paletteSel = paletteSel.coerceIn(0, (palRows.size - 1).coerceAtLeast(0))
        // gen= AND scanning= ARE THE POINT OF THIS LINE. `paths=35 rows=0` cannot say whether the list was stale or the
        // scan had simply not finished; with the generation the published list came from, a line that reports the old
        // generation next to a new one on the tree is the defect, visible in the log instead of inferred from a count.
        if (perfLog) android.util.Log.d("KpPerf", "perf: quickopen mode=$palMode q=${query.replace(' ', '_')} paths=${filePaths.size} rows=${palRows.size} gen=${workspace?.filesGeneration ?: 0} scanning=${workspace?.scanning == true} ms=${(System.nanoTime() - pt0) / 1_000_000}")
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

    /** A binary file is not dumped into a viewer unasked: confirm first. Cancel is the default (Enter on "Open anyway" needs a deliberate move). */
    private fun askBinary(name: String, open: () -> Unit) {
        runOnUiThread {
            showTrackedDialog("binary", android.app.AlertDialog.Builder(this)
                .setTitle("Binary file")
                .setMessage("$name looks like a binary file (not text). Opening it shows unreadable characters. Open it in the read-only viewer anyway?")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Open anyway") { _, _ -> open() }
                .create())
        }
    }

    private fun showBigViewer(title: String, copy: (java.io.File) -> Unit) {
        runOnUiThread { toast("Large file: copying for the read-only viewer...") }
        Thread {
            try {
                val dir = java.io.File(cacheDir, "bigview").also { it.mkdirs(); it.listFiles()?.forEach { f -> f.delete() } }
                val f = java.io.File(dir, "view.dat")
                copy(f)
                runOnUiThread { bigViewer = BigViewerState(title, f) }
            } catch (e: Throwable) {
                runOnUiThread { toast("Open failed: ${e.message}") }
            }
        }.start()
    }

    private fun openRemote(path: String, line: Int = 0) {
        closeOverlaySidebar()
        val ex = docs.indexOfFirst { it.remote == path }
        if (ex >= 0) { active = ex; if (line > 0) handler.postDelayed({ editor?.let { it.jumpToLine((line - 1).coerceIn(0, it.text.lineCount - 1)) } }, 200); return }
        toast("Downloading...")
        Thread {
            try {
                // The prefix, not nothing: an over-cap remote file is a truncated editor tab with its note, the same
                // rule as the local path, and the viewer stays the destination for binary only.
                val (raw, size) = remoteFs.readPrefix(path)
                val pr = LargeOpen.prepare(raw, size)
                if (pr == null) { val nm = path.substringAfterLast('/'); askBinary(nm) { showBigViewer(nm) { remoteFs.download(path, it) } }; return@Thread }
                val text = pr.text
                val mt = runCatching { remoteFs.mtime(path) }.getOrDefault(0L)
                runOnUiThread {
                    val first = docs.singleOrNull()
                    if (first != null && first.uri == null && first.remote == null && !first.dirty && first.content.length == 0) docs.clear()
                    docs.add(Doc(null, path.substringAfterLast('/'), text).also { it.remote = path; it.remoteMtime = mt; LargeOpen.apply(it, pr) }); pr.policy.takeIf { it.mode != FileMode.NORMAL }?.let { toast(it.reason) }
                    active = docs.size - 1
                    if (line > 0) handler.postDelayed({ editor?.let { it.jumpToLine((line - 1).coerceIn(0, it.text.lineCount - 1)) } }, 300)
                }
            } catch (e: Throwable) {
                runOnUiThread { toast("Open failed: ${e.message}") }
            }
        }.start()
    }

    /** TextMate highlighting; remote tabs (TypeScript/JavaScript/Go/Kotlin on the server) also get LSP member completion. */
    /**
     * The project root jedi is told about for this document, for both questions it answers.
     *
     * One call site for the value, so the popup and the signature bar cannot drift apart again: the bar was added with
     * no root at all while the popup had one, and the two disagree only in the files where the answer matters.
     */
    private fun jediRootFor(doc: Doc): String? = SharedStorage.rootFor(projectFsPath(), doc.uri?.toString())

    /** The real path jedi is told the file is, for the same two questions. The tab's name when nothing else is known. */
    private fun jediPathFor(doc: Doc): String? = SharedStorage.pathFor(doc.uri?.toString(), doc.name)

    private fun editorLanguage(doc: Doc): io.github.rosemoe.sora.lang.Language {
        // THE DOCUMENT'S NAME GOES WITH THE SCOPE. A language is chosen from the scope, but the snippet pack is chosen
        // from the file's extension, and this call passed only the scope - so Syntax.language's wrapper test was
        // always false and every local .kt, .go, .rs, .java, .sh, .sql, .c and dockerfile got the bare TextMate
        // language. The popup then offered identifiers that matched the prefix and nothing else, which is exactly
        // what run 51073685453 measured: in probe.kt, "fun" plus Ctrl+Space gave items=none, because the only word
        // in that buffer is "Probe" and no pack row existed to match the prefix.
        val filePath = doc.name
        val lang: io.github.rosemoe.sora.lang.Language
        if (doc.remote == null || RemoteLangs.forScope(doc.scope) == null) {
            // THE PROJECT ROOT GOES WITH THE FILE. jedi resolves `import mym` from the document's directory or the
            // environment's sys.path, and a tab NAME has neither: the open workspace's root when there is one, else the
            // file's own folder, else nothing - and nothing is what it had before, so an unknown root changes no
            // behaviour.
            // THE REAL PATH GOES WITH THE FILE, and it is not the same thing as the root above: the root resolves a
            // module at the project root, the path resolves a module beside the file in a subfolder, and each answers ''
            // where the other works (measured on jedi 0.19.2 - see SharedStorage.pathFor).
            lang = Syntax.language(doc.scope, filePath, pythonRoot = jediRootFor(doc), jediPath = jediPathFor(doc))
        } else {
            val uri = lspUri(doc)
            // Passive clientFor everywhere on the completion path: no error toasts and no retry-storm per keystroke.
            lang = Syntax.language(doc.scope,
                remoteClient = { clientFor(doc, false) },
                remoteUri = uri,
                // A THROW HERE IS NOT SILENT ANY MORE. RemoteCompletion catches it and falls back to word completion, so
                // a server that is behind shows a popup that looks like everything it has: the same note and the same
                // once-per-uri line cover this site, and the rethrow keeps the fallback that already worked.
                remoteSync = { txt -> try { clientFor(doc, false)?.let { lspSync(it, uri, txt, lspLangId(doc)) } } catch (t: Throwable) { noteLspSyncFailure(uri, t); throw t } })
        }
        // WHAT THE EDITOR IS ACTUALLY HOLDING, SAID ONCE PER APPLICATION. Every argument about a completion popup that
        // never appeared has had to infer this line from greps, because nothing between setEditorLanguage and the
        // language's own body logs anything. An editor holding EmptyLanguage passes every gate in EditorAutoCompletion,
        // calls a requireAutoComplete that is an empty body (EmptyLanguage.java:64) and publishes nothing, so the popup
        // never opens, Enter is a newline, and no line anywhere says why. light is the fact that decides it and leaves no
        // trace: LargeOpen.apply sets it from pr.policy.mode != FileMode.NORMAL, openRemote calls exactly that on a
        // remote open, and the non-NORMAL reason is a toast, which never reaches logcat, so a light remote tab is
        // invisible in an artifact. The fields are the four that choose the branch and the class that came out, and
        // nothing else: a null scope and a null remote both mean "not the remote wrapper", and only the class says
        // which language the keystrokes actually reach.
        android.util.Log.i("KeyPort", "lang name=${doc.name} scope=${doc.scope} remote=${doc.remote != null} light=${doc.light} ro=${doc.readOnly} -> ${lang.javaClass.simpleName}")
        return lang
    }

    /** Alt+H: pylsp hover (docs/signature) at the cursor, Python tabs only. */
    private fun hoverAtCursor() {
        val doc = docs.getOrNull(active) ?: return
        val ed = editor ?: return
        val line = ed.cursor.leftLine
        val col = ed.cursor.leftColumn
        val text = doc.content.toString()
        val uri = lspUri(doc)
        if (!hasLspFor(doc)) { lspSay("hover", "unsupported", line, col, uri, text); toast("Hover works in Python files, and on the server for TypeScript, JavaScript, Go and Kotlin"); return }
        hoverText = "Loading..."
        Thread {
            try {
                val c = clientFor(doc)
                if (c == null) { lspSay("hover", "nostart", line, col, uri, text); runOnUiThread { hoverText = "Language server failed to start" }; return@Thread }
                lspSync(c, uri, text, lspLangId(doc))
                val reqV = lspSentVersion(uri)
                val h = kotlinx.coroutines.runBlocking { c.hover(uri, line, col) }
                val t = h?.text?.trim()
                lspSay("hover", if (t.isNullOrEmpty()) "empty" else "ok", line, col, uri, text)
                runOnUiThread { hoverText = (t?.take(600) ?: "No info") + LspApply.note(lspSentVersion(uri) != reqV) }
            } catch (e: Throwable) {
                lspSay("hover", "error", line, col, uri, text, e.message ?: e.javaClass.simpleName)
                runOnUiThread { hoverText = "Hover failed: ${e.message}" }
            }
        }.start()
    }

    /** Index of the argument the cursor is in for the innermost unclosed '(' on this line, or null when not inside a call. */
    private fun callContext(lineText: String, col: Int): Pair<Int, Int>? {
        val s = lineText.substring(0, minOf(col, lineText.length))
        val stack = ArrayList<IntArray>() // [parenIndex, commas]
        var quote = 0.toChar()
        var i = 0
        while (i < s.length) {
            val ch = s[i]
            if (quote != 0.toChar()) { if (ch == '\\') i++ else if (ch == quote) quote = 0.toChar() }
            else when (ch) {
                '"', '\'' -> quote = ch
                '#' -> return stack.lastOrNull()?.let { it[0] to it[1] }
                '(', '[', '{' -> stack.add(intArrayOf(i, 0, if (ch == '(') 1 else 0))
                ')', ']', '}' -> if (stack.isNotEmpty()) stack.removeAt(stack.size - 1)
                ',' -> stack.lastOrNull()?.let { it[1]++ }
            }
            i++
        }
        val top = stack.lastOrNull { it[2] == 1 } ?: return null
        if (stack.last() !== top) return null
        return top[0] to top[1]
    }

    /** Python signature help: shows the function signature in a bar while the cursor is inside call parentheses. */
    private var hlSeq = 0
    private val hlFailLogged = HashSet<String>()

    /**
     * Where else the identifier under the caret appears in this document, from textDocument/documentHighlight.
     *
     * The server answers this (pylsp: documentHighlightProvider true) and the app never asked, so the only way to see
     * another use of a name was Shift+F12 - a list that moves the caret away - or reading the file. Debounced and
     * sequence-guarded like the signature bar: the caret moves on every keystroke, and an answer that arrives after
     * the caret has moved again must not paint over the new word.
     */
    private fun scheduleHighlight() {
        val doc0 = docs.getOrNull(active) ?: return
        if (!hasLspFor(doc0)) { clearHighlights(); return }
        val seq = ++hlSeq
        handler.postDelayed({
            if (seq != hlSeq) return@postDelayed
            val doc = docs.getOrNull(active) ?: return@postDelayed
            // KpEditor, not CodeEditor: highlightRanges is the editor's own field, and `editor` is declared as Sora's
            // base type here. A member added to the base type would compile and paint nothing.
            val ed = editor as? KpEditor ?: return@postDelayed
            val line = ed.cursor.leftLine
            val col = ed.cursor.leftColumn
            val text = doc.content.toString()
            val word = LspOutcome.wordAt(text, line, col)
            if (word.isEmpty()) { clearHighlights(); return@postDelayed }
            Thread {
                try {
                    val c = clientFor(doc, false) ?: return@Thread
                    // THE HIGHLIGHT ASKS ABOUT TEXT THE SERVER HAS. This path never synced: clientFor returns a client and
                    // nothing else, so the server answered about whatever the last command handed it - during typing, text
                    // from many keystrokes ago - and the marks were painted as if they described this buffer. The sync is
                    // free when the text has not changed (lspSync compares first), which is the common case on a caret move.
                    lspSync(c, lspUri(doc), text, lspLangId(doc))
                    val ranges = kotlinx.coroutines.runBlocking { LspFeatures(c.asRpc(), 8_000).documentHighlights(lspUri(doc), line, col) }
                    logSaid("highlight.ranges", "ranges=" + ranges.size + " word=" + word)
                    // Highlights.after says what the editor holds: this answer when it is still the newest request, nothing
                    // when the answer carried no ranges, and null - leave it alone - when a newer request owns the marks.
                    Highlights.after(ranges, seq == hlSeq, false)?.let { paint ->
                        runOnUiThread { ed.highlightRanges = paint; ed.postInvalidate() }
                    }
                } catch (t: Throwable) {
                    // A FAILED REQUEST IS NOT A MISSING ONE, AND THE MARKS GO. One line per uri, so a server that is down
                    // costs one line rather than one per caret move.
                    if (hlFailLogged.add(lspUri(doc))) android.util.Log.e("KeyPort", "lsp.highlight failed uri=" + lspUri(doc) + " word=" + word + " msg=" + t.message, t)
                    // A FAILED REQUEST CLEARS THE MARKS. They used to stay painted, which leaves a mark on a word the buffer
                    // has moved past - this comment said a wrong mark is worse than no mark, and then kept them anyway.
                    Highlights.after<LspRange>(null, seq == hlSeq, true)?.let { paint ->
                        runOnUiThread { if (seq == hlSeq) { ed.highlightRanges = paint; ed.postInvalidate() } }
                    }
                }
            }.start()
        }, 350)
    }

    private fun clearHighlights() {
        hlSeq++
        (editor as? KpEditor)?.let { if (it.highlightRanges.isNotEmpty()) { it.highlightRanges = emptyList(); it.postInvalidate() } }
    }

    private fun scheduleSignature() {
        val doc0 = docs.getOrNull(active) ?: return
        if (doc0.scope != "source.python") { if (sigText.isNotEmpty()) sigText = ""; return }
        val seq = ++sigSeq
        // Evaluate the caret when the timer fires, so auto-closed brackets and fast typing settle first.
        handler.postDelayed({
            if (seq != sigSeq) return@postDelayed
            val doc = docs.getOrNull(active) ?: return@postDelayed
            val ed = editor ?: return@postDelayed
            val line = ed.cursor.leftLine
            val col = ed.cursor.leftColumn
            val lineText = try { ed.text.getLineString(line) } catch (_: Throwable) { return@postDelayed }
            val ctx = callContext(lineText, col)
            android.util.Log.i("KeyPort", "sig: line=$line col=$col ctx=$ctx")
            if (ctx == null) { if (sigText.isNotEmpty()) sigText = ""; return@postDelayed }
            val text = doc.content.toString()
            val uri = lspUri(doc)
            val (parenCol, commas) = ctx
            Thread {
                try {
                    val c = ensureLsp()
                    if (c == null) {
                        // NO SERVER IS NOT NO SIGNATURE. jedi is in-process and answers the same question from the same
                        // stubs, so a plain folder, a server still starting, or a folder with no Python project at all
                        // used to log that it had no server and leave the bar empty - the reader had no way to know a
                        // signature was ever available. Same bar, same timer, same seq guard; only where the text comes
                        // from
                        // changes. dev C owns the language-server path in this function: if a hunk of this and a hunk
                        // of its ever meet, its side goes first and this one is rebased onto it.
                        // THE BAR IS ASKED IN THE SAME PROJECT AS THE POPUP. jedi answers get_signatures from the
                        // document's directory or from sys.path, and this call passed neither: a tab name has no
                        // directory and nothing supplied the root, so a call into a module at the project root answered
                        // "" and the bar looked like "not inside a call". Measured on jedi 0.19.2: the same buffer at the
                        // same position answers 0 signatures without the root and greet(name, punct="!") with it.
                        val jsig = runCatching {
                            PythonRuntime.module?.callAttr("signature", text, line + 1, col, jediPathFor(doc), jediRootFor(doc))?.toString()
                        }.getOrNull().orEmpty()
                        android.util.Log.i("KeyPort", "sig: jedi fallback sigs='${jsig.take(120)}'")
                        runOnUiThread {
                            if (seq != sigSeq) return@runOnUiThread
                            // THE BAR IS CAPPED, and the cap is applied after the marker was picked: see
                            // SignatureText.bar. A twelve-parameter stub wrote 214 characters into a line that holds
                            // about forty, and the marker - the only thing the bar exists to say - was off the screen.
                            sigText = if (jsig.isBlank()) "" else SignatureText.bar(jsig, commas)
                        }
                        return@Thread
                    }
                    lspSync(c, uri, text)
                    var h: SignatureHelp? = null
                    for (attempt in 0..1) {
                        h = kotlinx.coroutines.runBlocking { LspFeatures(c.asRpc(), 15_000).signatureHelp(uri, line, parenCol + 1) }
                        if (h != null || seq != sigSeq) break
                    }
                    android.util.Log.i("KeyPort", "sig: result sigs=${h?.signatures?.size}")
                    runOnUiThread {
                        if (seq != sigSeq) return@runOnUiThread
                        val sig = h?.signatures?.getOrNull(h.activeSignature.coerceAtLeast(0))
                        sigText = if (sig == null) "" else {
                            val ap = if (h.activeParameter >= 0) h.activeParameter else commas
                            val p = sig.params.getOrNull(ap)?.label
                            // THE SAME CAP ON THE SERVER PATH: a limit honoured on one of two paths is the defect this
                            // pair was fixed for, so the label is capped by the same rule rather than by a second one.
                            SignatureText.cap(sig.label + if (p != null) "   > $p" else "", markerAt = sig.label.length)
                        }
                    }
                } catch (t: Throwable) { android.util.Log.e("KeyPort", "sig: failed", t) }
            }.start()
        }, 250)
    }

    /** One URI per tab: same-named files and names that differ only by a space must not share a language-server document. */
    private fun lspUri(doc: Doc) =
        if (doc.remote != null && RemoteLangs.forScope(doc.scope) != null) RemoteLangs.fileUri(doc.remote!!)   // the server sees real paths
        else if (doc.remote != null) "file:///keyport/remote/" + Uri.encode(doc.remote!!.trimStart('/'), "/")
        else Uri.fromFile(java.io.File(lspStageDir(doc), doc.name)).toString()

    /**
     * A LOCAL DOCUMENT IS STAGED AT A REAL PATH, BECAUSE ONE SERVER FEATURE READS THE FILE.
     *
     * Definition, type definition and hover answer on any uri at all: they resolve inside the buffer the server was
     * handed. documentHighlight does not - pylsp's plugin calls jedi's get_references, which reads the MODULE from disk
     * to find usages - so with a virtual uri (`file:///keyport/local/<uuid>/hl.py`, a path no filesystem has) jedi
     * raises FileNotFoundError, the server logs it, and the request comes back with no ranges. Measured on the device:
     * `highlight.py", line 13, in pylsp_document_highlight` and `highlight.ranges ranges=0 word=class`.
     *
     * So a local document gets a path the server can actually open, under this app's own files directory, one directory
     * per tab so two documents never share a file. The buffer stays the source of truth: lspSync rewrites the staged
     * copy on every sync, so what is on disk is what the user last typed, the directory is deleted when the tab closes,
     * and the whole root is cleared once per process before the first staged write - never from the client-start path,
     * which runs after a document has already been staged.
     */
    private fun lspStageDir(doc: Doc): java.io.File = java.io.File(java.io.File(filesDir, "lsp"), doc.hotId)

    /** The staged root, so lspSync can tell a local document's uri from a remote one's without being handed the Doc. */
    private val lspStageRoot: String by lazy { "file://" + java.io.File(filesDir, "lsp").absolutePath + "/" }

    private fun stagedFileOf(uri: String): java.io.File? =
        try { java.io.File(java.net.URI(uri)) } catch (_: Throwable) { null }

    /**
     * THE STAGED COPY IS NOT THE FILE, and a reference that lands in one must not be opened as if it were.
     *
     * A local document is handed to the server at a real path under this app's own files directory ([lspStageDir]), and
     * that copy is rewritten from the buffer on every sync. So the server answers a location inside that document with the
     * staged path, and a row built from the raw uri would name `lib.py:12:5` - indistinguishable from the real file - open
     * a second tab on the copy, and take edits the next sync throws away. That is a silent data loss, not a wrong label.
     *
     * This maps a staged uri back to the open document that owns the directory it sits in, and null when no open document
     * does. Null is not "no answer": a staged path no tab owns is still a copy, so the caller says where the location is
     * instead of opening it.
     */
    private fun docOwningLocation(locUri: String): Doc? {
        if (!locUri.startsWith(lspStageRoot)) return null
        val dir = locUri.removePrefix(lspStageRoot).substringBefore('/')
        if (dir.isEmpty()) return null
        return docs.firstOrNull { it.hotId == dir }
    }

    /**
     * ONE NAME PER FILE, WHICHEVER WAY IT IS SPELLED.
     *
     * The server is handed a rootUri on the shared volume ([lspRootPath]), so every location it reports inside a real
     * file comes back as file:///storage/emulated/0/... . The same file opened from the tree carries a SAF uri,
     * content://com.android.externalstorage.documents/document/primary%3ADocuments%2Fkpproj%2Fapp.py . Two strings, one
     * file - and a references answer that names the open document both ways counted it twice and called the second
     * spelling a second file. Measured on the device: a name used three times read n=7 files=3 with the open document
     * counted as two of the three files, because the uri comparison could not see that the two names are one file.
     *
     * A SAF document id and a shared-volume path name the same thing in the same form - primary:Documents/kpproj/app.py -
     * so both spellings reduce to that. Anything else (a remote uri, a provider that does not answer to this rule) is
     * returned unchanged: a wrong merge would hide a real second file, which is worse than a duplicate row.
     */
    private fun fileKey(u: String): String {
        if (u.startsWith("file://")) {
            val p = Uri.decode(u.removePrefix("file://"))
            val rel = when {
                p.startsWith("/storage/emulated/0/") -> p.removePrefix("/storage/emulated/0/")
                p.startsWith("/storage/self/primary/") -> p.removePrefix("/storage/self/primary/")
                p.startsWith("/sdcard/") -> p.removePrefix("/sdcard/")
                else -> return u
            }
            return "primary:" + rel
        }
        if (u.startsWith("content://")) {
            val id = runCatching { android.provider.DocumentsContract.getDocumentId(Uri.parse(u)) }.getOrNull()
            return if (id != null && id.startsWith("primary:")) id else u
        }
        return u
    }

    /** One reference location as the file it belongs to: [uri] is what a row opens, [serverCopy] marks a staged path no tab owns. */
    private class RefLoc(val uri: String, val range: LspRange, val serverCopy: Boolean)

    private fun resolveRef(l: LspLocation): RefLoc {
        val owner = docOwningLocation(l.uri)
        return when {
            owner != null -> RefLoc(owner.uri.toString(), l.range, false)
            l.uri.startsWith(lspStageRoot) -> RefLoc(l.uri, l.range, true)
            else -> RefLoc(l.uri, l.range, false)
        }
    }

    /**
     * The project folder as a path the language server can be given as its workspace root, or null.
     *
     * WHY THE SERVER NEEDS ONE. Without a root it can only see the document it was handed, so a cross-file rename answers
     * with edits for that file alone: measured against the real server (python-lsp-server 1.15.0), a staged document with
     * no rootUri and the server's cwd outside the project came back `files=1` - the staged copy - while the same document
     * with rootUri = the project folder came back `files=3`: the real app.py, the real lib.py and the staged copy. That is
     * the `edits=1` the rename row measured while lib.py's bytes never moved.
     *
     * The mapping is the one this app already uses in the other direction (treeUriForPath): shared storage names its
     * volume "primary", so /storage/emulated/0/Documents/kpproj is primary:Documents/kpproj. A root on another volume or
     * behind a provider that does not answer to that rule gets null, because a wrong root is worse than none - it would
     * resolve a rename against a project that is not the one on screen and write files the user is not looking at.
     */
    private fun lspRootPath(): String? {
        val id = workspace?.rootDocId ?: return null
        if (id.startsWith("/")) return id.trimEnd('/')                                  // opened by path
        if (id.startsWith("primary:")) return "/storage/emulated/0/" + id.removePrefix("primary:").trimEnd('/')
        return null
    }

    private companion object {
        /**
         * Process-wide, deliberately not an instance field. A recreated activity would otherwise clear the staging root a
         * second time while the running server is reading the files in it - the same defect one lifecycle later.
         */
        @Volatile private var lspStageCleared = false
    }

    /**
     * Clears the staging root once per process, and only from the first staged write, so the delete is ordered before
     * every write in the process by construction rather than by a caller remembering to run it early. A crash leaves
     * copies behind that nothing reads, and this is what keeps the directory bounded without depending on every close
     * path; the per-document delete on close (lspStageDir's parent) is unchanged.
     */
    private fun clearLspStageOnce() {
        if (lspStageCleared) return
        lspStageCleared = true
        runCatching { java.io.File(filesDir, "lsp").listFiles()?.forEach { it.deleteRecursively() } }
    }

    /**
     * Stages a local document and tells the server about it the moment its tab is shown, so a feature that READS THE FILE
     * finds one. documentHighlight does: pylsp's highlight plugin resolves the document's path and reads it through jedi,
     * so it needs the bytes on disk, not just the text the server was sent.
     *
     * WITHOUT THIS A TAB THAT IS ONLY LOOKED AT IS NEVER STAGED. The document used to reach the server from request paths
     * only - a language command, or the signature bar when the caret sits inside a call - so opening a file and moving the
     * caret over a word asked for highlights of a document the server had never been sent and a path that had never been
     * written. Measured: files/lsp absent at four samples across a run, and pylsp answering with FileNotFoundError rather
     * than an empty list.
     *
     * A WRITE PER TAB SWITCH IS THE PRICE, and it is bounded: anything over 1 MB opens as a read-only preview, so the
     * largest buffer staged here is that cap. A stale file would be the quietest kind of wrong - the answer would be
     * about text the user has already changed - and it is the case this app has been burned by once already.
     *
     * TWO THREADS CAN REACH ensureLsp() AT ONCE and that is deliberate rather than overlooked: the warm-up three lines
     * above this call starts the server, and so does the thread below when the server is not up yet. They serialise on
     * lspLock, and clientFor returns the same instance to both, so the staged write always happens after the client
     * exists - which thread started it makes no difference to what lands on disk. Written down because "which thread
     * starts pylsp" is no longer guaranteed by the code, only by that lock.
     */
    private fun lspStageOpen(doc: Doc) {
        if (doc.remote != null || !hasLspFor(doc)) return
        // NOTHING ON THE CALLER'S THREAD. This is called from the block that gives a tab its editor, and it used to read
        // doc.content.toString() there - before ed.setText(doc.content). Two things could go wrong in that one call and
        // both abort the block before the text is set: it can throw, and Content.toString() takes the content's read lock
        // (sora Content.appendToStringBuilder -> lock(false)), so it can block behind a writer. Either leaves the editor
        // without its text on every recomposition, which is a far worse failure than a missing staged file. The text is
        // read inside the thread instead, so the caller does two field reads and starts a thread and nothing else.
        Thread {
            try {
                val text = doc.content.toString()
                clientFor(doc, false)?.let { lspSync(it, lspUri(doc), text, lspLangId(doc)) }
            } catch (t: Throwable) { noteLspSyncFailure(lspUri(doc), t) }
        }.start()
    }

    private val lspLock = Any()
    private val lspOpen = HashSet<String>()
    private val lspVersions = HashMap<String, Int>()
    /**
     * THE TEXT THE SERVER WAS LAST GIVEN, per uri, so a sync of unchanged text costs a comparison instead of a staged-file
     * rewrite and a whole-document didChange. Highlight asks on every caret move and now syncs first; without this, moving
     * the caret would rewrite the staged file and resend the document every 350 ms. Cleared wherever the versions are,
     * because a restarted server holds nothing.
     */
    private val lspSyncedText = HashMap<String, String>()

    /** The version this app last sent for a uri, read under lspLock: lspSync writes the map under that lock, and the
     *  diagnostics path runs on the reader thread while the chrome runs on the UI thread. Narrow read, not a wider lock. */
    private fun lspSentVersion(uri: String): Int? = synchronized(lspLock) { lspVersions[uri] }

    /**
     * Whether an answer computed for [requestedVersion] may still be written to this buffer.
     *
     * ONE PLACE FOR THE THREE QUESTIONS THE APPLY PATHS ASK, because they are asked in three commands (rename, format, a
     * quick fix) and a rule copied three times is three rules. [LspApply] holds the decision and the sentence; this only
     * reads the state it needs: the version recorded for the uri now, and whether the last sync for it failed - which is
     * the state a text comparison cannot see, because the buffer did not move while the server fell behind.
     */
    /**
     * SAYS, ON THE STATUS LINE, THAT THE SERVER WAS HANDED NEWER TEXT WHILE THIS ANSWER WAS ON ITS WAY.
     *
     * WHY NOT "THE SERVER IS BEHIND", WHICH IS WHAT THIS FIRST SAID. Every command that shows an answer syncs the buffer to
     * the server immediately before it asks, and a sync that throws aborts the command - so at the moment an answer is
     * displayed the server has just been handed this exact text. A note keyed on "the last sync failed" therefore could not
     * fire on any display path: it was dead code, and dead code in a warning is worse than none because it reads as
     * coverage. What IS observable is the version moving between the request and the display: a background sync (the
     * debounced typing path) can hand the server newer text while the answer is in flight, and then the answer really does
     * describe older text.
     *
     * Appended rather than replacing, so the answer keeps its own sentence ("Defined outside this file: ...") and gains the
     * warning instead of losing it.
     */
    private fun sayIfMoved(uri: String, requestedVersion: Int?) {
        val now = lspSentVersion(uri)
        if (requestedVersion == null || now == null || now == requestedVersion) return
        say("lsp.moved", statusMsg.ifEmpty { "Language server has newer text" } + LspApply.note(true))
    }

    private fun applyRefusal(uri: String, requestedVersion: Int?, snapshot: String, current: String, what: String): ApplyRefusal? =
        LspApply.refusal(requestedVersion, lspSentVersion(uri), synchronized(lspLock) { uri in lspStale },
            snapshot == current, what)

    /**
     * What pylsp is told once, at initialize. Both choices were measured against the real server (python-lsp-server
     * 1.15.0 with the pip set in app/build.gradle.kts) before they were made:
     *
     * - pycodestyle.ignore drops E226 from autopep8's default ignore list (E226,E24,W50,W690), so formatting turns
     *   `x=1+2` into `x = 1 + 2` instead of leaving the `+` alone. Nothing else changes - the rest of the default
     *   profile still runs, so the blank line before a top-level statement is still added. Sending `select` instead
     *   would have restricted formatting to the listed codes and dropped everything else.
     * - signature.formatter "" stops pylsp shelling out to black for every hover signature. black is not in the
     *   APK (it would pull five packages and cold-start cost for a formatter we do not use), so each hover spawned
     *   `python -m black`, failed, and logged "Formatter black was requested but it does not appear to be
     *   installed" - a line that reads like a formatting failure and is not one.
     */
    private val PYTHON_LSP_OPTIONS: Map<String, Any?> = mapOf("pylsp" to mapOf(
        "plugins" to mapOf("pycodestyle" to mapOf("ignore" to listOf("E24", "W50", "W690"))),
        "signature" to mapOf("formatter" to ""),
    ))

    /** One shared pylsp client; created once, restarted if it died. */
    /** The root the live client was created with, so a folder change can be seen rather than silently kept. */
    private var lspRootUri: String? = null

    /** One shared pylsp client; created once, restarted if it died, restarted again if the project folder changed. */
    private fun ensureLsp(): LspClient? = synchronized(lspLock) {
        val root = lspRootPath()?.let { "file://" + it }
        lsp?.let { if (it.isRunning && root == lspRootUri) return it }
        // A STALE ROOT IS A SILENT WRONG ANSWER. After opening a different folder, every cross-file rename would resolve
        // against the old project and write files the user is not looking at, so a changed root stops the client and the
        // next request starts one on the new root. Folder changes are rare and a cold start is cheap; a wrong write is not.
        if (lsp != null && root != lspRootUri) {
            android.util.Log.i("KeyPort", "lsp: root changed, restarting client root=${root ?: "none"} was=${lspRootUri ?: "none"}")
            runCatching { lsp?.stop() }
            lsp = null
            lspOpen.clear()
            lspVersions.clear()
            lspSyncedText.clear()
        }
        lspRootUri = root
        lspOpen.clear()
        lspSyncedText.clear()

        // NOT HERE. The staging root used to be cleared at this line, on the reasoning that a crash leaves copies behind
        // and they are only ever read by the server for an open document. But this is the FIRST-REQUEST path: a document
        // is staged when its tab opens, the first LSP request started the client and deleted files/lsp wholesale, and
        // pylsp was then asked to read the files that had just been removed. Measured on device: 19 FileNotFoundError
        // lines naming files/lsp/<hotId>/hl.py, with the staging root itself absent. The clear now runs before the first
        // staged write instead - see clearLspStageOnce() - where it provably cannot delete a file the server is about to
        // read.
        android.util.Log.i("KeyPort", "lsp: starting pylsp")
        val c = LspClient(LspServers.localSocketServer(onError = { android.util.Log.e("KeyPort", "lsp: pylsp crashed", it) }) { port ->
            synchronized(com.chaquo.python.Python::class.java) {
                if (!com.chaquo.python.Python.isStarted()) com.chaquo.python.Python.start(com.chaquo.python.android.AndroidPlatform(applicationContext))
            }
            com.chaquo.python.Python.getInstance().getModule("keyport_pylsp").callAttr("serve", port)
        }, rootUri = root, requestTimeoutMs = 15_000, initializationOptions = PYTHON_LSP_OPTIONS)
        c.onDisconnected = {
            // THE SERVER FELL OVER, AND THE ANSWERS KEEP COMING FROM A COPY IT WILL NEVER UPDATE. LspClient swallows the
            // write failure itself (notify -> handleDisconnect), so this is where that failure actually surfaces, and it
            // is the only place a dead server reaches the UI: stop() marks itself and does not come through here.
            val gone = synchronized(lspLock) { val g = lspOpen.toList(); lspOpen.clear(); if (lsp === c) lsp = null; g }
            noteLspServerGone(gone)
        }
        if (!c.start()) { android.util.Log.e("KeyPort", "lsp: start failed"); runOnUiThread { toast("Python language server did not start") }; return null }
        android.util.Log.i("KeyPort", "lsp: ready")
        lsp = c
        c
    }

    private fun lspSync(c: LspClient, uri: String, text: String, languageId: String = "python") = synchronized(lspLock) {
        // UNCHANGED TEXT IS NOT A SYNC. The server already holds this exact text at the version recorded for it, so there is
        // nothing to stage and nothing to send - and the callers that sync before every request (highlight, hover,
        // signature) then cost a string comparison rather than a file write and a document send.
        if (lspSyncedText[uri] == text && uri in lspOpen) { noteLspSyncOk(uri); return@synchronized }
        // THE STAGED COPY IS REWRITTEN ON EVERY SYNC, NOT ONLY ON OPEN. A feature that reads the module from disk would
        // otherwise answer about the text the file had when the tab opened, which is the quietest kind of wrong.
        //
        // DIAGNOSTICS, TEMPORARY, AND THE POINT IS THAT THIS BLOCK WAS SILENT. The staged file has never appeared on the
        // device - files/lsp was sampled four times across a run and did not exist at any of them - while the server was
        // asked for exactly that path. Every way this block can fail used to leave no trace: a prefix mismatch fell past
        // the if, a null file left through return@runCatching, and a thrown write was swallowed by it. These lines make
        // the device say which of the three it is, and they come out once the answer is in.
        val staged = uri.startsWith(lspStageRoot)
        android.util.Log.i("KeyPort", "lsp.stage sync uri=$uri staged=$staged root=$lspStageRoot")
        if (staged) {
            val f = stagedFileOf(uri)
            if (f == null) {
                android.util.Log.e("KeyPort", "lsp.stage null uri=$uri")
            } else {
                try {
                    clearLspStageOnce()     // before the write, in this block, so no ordering depends on a caller
                    f.parentFile?.mkdirs()
                    f.writeText(text)
                    android.util.Log.i("KeyPort", "lsp.stage wrote path=${f.absolutePath} bytes=${f.length()} dir=${f.parentFile?.exists()}")
                } catch (t: Throwable) {
                    android.util.Log.e("KeyPort", "lsp.stage write failed path=${f.absolutePath} msg=${t.message}", t)
                }
            }
        }
        val v = (lspVersions[uri] ?: 0) + 1
        lspVersions[uri] = v
        if (lspOpen.add(uri)) c.didOpen(uri, languageId, v, text) else c.didChangeFull(uri, v, text)
        lspSyncedText[uri] = text
        noteLspSyncOk(uri)   // it threw or it did not; this is the line that says the server is level with the buffer again
    }

    // A FAILED SYNC IS NOT "NO ANSWER", IT IS AN ANSWER ABOUT AN OLDER FILE. didOpen/didChangeFull is the only thing
    // that moves the server's copy forward; when it throws, the server keeps the version it last received, and every
    // completion, hover and diagnostic after that describes text the user has already changed - with nothing on screen
    // saying so. So the swallow at each call site leaves one line instead: the uri, whether the server has this document
    // at all (never-sent) or holds an older copy of it, and the last version the client recorded for that uri, which is
    // the version that failed to go out when the throw came from the send. Once per uri and state, so a link that is
    // down costs one line rather than one per keystroke.
    private val lspSyncFailLogged = HashSet<String>()

    // THE USER IS TOLD, NOT ONLY THE LOG - BUT PER ANSWER, NOT BY A BANNER. A sync that failed leaves the server answering
    // about older text. This set is the state of that, and two readers use it: the apply paths refuse to write an answer
    // while the uri is in here, and the display paths append LspApply.note to the answer they are showing. The banner it
    // replaced was one string for the whole app, cleared by the next successful sync of ANY document, so it could not say
    // which answer it was about and an answer that was current carried a warning about one that was not.
    private val lspStale = HashSet<String>()
    private fun noteLspSyncFailure(uri: String, t: Throwable) {
        val (opened, v) = synchronized(lspLock) { (uri in lspOpen) to lspVersions[uri] }
        val state = if (opened) "server-holds-older-copy" else "never-sent"
        // Published before the log line is deduped: the state moved on the first failure and stays moved on the rest.
        val staleSnap = synchronized(lspLock) { lspStale.add(uri); lspStale.toSet() }
        publishLspStale(staleSnap)
        if (!lspSyncFailLogged.add(uri + "|" + state)) return
        android.util.Log.e("KeyPort", "lsp.sync failed uri=" + uri + " state=" + state + " version=" + (v?.toString() ?: "unknown") + " msg=" + t.message, t)
    }

    /** The server went away on its own: every uri it held is now answered from a copy that will never move again. */
    private fun noteLspServerGone(uris: Collection<String>) {
        if (uris.isEmpty()) return
        val staleSnap = synchronized(lspLock) { uris.forEach { lspStale.add(it) }; lspStale.toSet() }
        publishLspStale(staleSnap)
    }

    /** The server is level with this uri again: drop the note, unless another uri is still behind. */
    private fun noteLspSyncOk(uri: String) {
        // The common case is a uri that was never stale: one membership test and no copy, once per keystroke.
        if (!synchronized(lspLock) { uri in lspStale }) return
        val staleSnap = synchronized(lspLock) { lspStale.remove(uri); lspStale.toSet() }
        publishLspStale(staleSnap)
    }

    // ---- Language servers on the SSH server (TypeScript/JavaScript, Go, Kotlin) ----
    private val remoteLsp = HashMap<String, LspClient>()
    private val remoteStartLock = Any()
    private val lspDiags = java.util.concurrent.ConcurrentHashMap<String, List<Diagnostic>>()
    /** The document version each push said it was about - forgotten when the document closes, so a reopened tab cannot
     * inherit a staleness it has nothing to do with. */
    private val lspDiagBook = DiagBook()
    /**
     * THE BAR IS ABOUT THE DOCUMENT ON SCREEN, AND THERE ARE TWO WAYS FOR IT TO BE BEHIND.
     *
     * A push that states an older version than the one this app sent is the server saying its list is behind. A sync that
     * threw is this app knowing the server's copy never moved - and then no push arrives at all, so the version it last
     * published still looks level and the bar went on reading "3 problems" about text the user had already changed.
     *
     * Both facts are kept per uri and mirrored into the chrome as an immutable snapshot, because the label has to name the
     * document it is about: one Boolean for the whole app was the banner defect, and it said "behind" about whichever file
     * happened to be in front. The snapshot is built where the change is made, while lspLock is already held, so the UI
     * thread never takes that lock to draw a label.
     */
    private val lspBehindUris = HashSet<String>()
    private var lspBehindView by mutableStateOf<Set<String>>(emptySet())
    private var lspStaleView by mutableStateOf<Set<String>>(emptySet())
    private fun publishLspBehind(snapshot: Set<String>) { runOnUiThread { lspBehindView = snapshot } }
    private fun publishLspStale(snapshot: Set<String>) { runOnUiThread { lspStaleView = snapshot } }

    /** The bar's answer for the document on screen: a push that said it was behind, or a sync that never got there. */
    private fun lspBarBehind(doc: Doc?): Boolean {
        if (doc == null) return false
        val uri = lspUri(doc)
        return LspFreshness.barBehind(uri in lspBehindView, uri in lspStaleView)
    }

    /** True when features for this tab have a language server at all - the same decision clientFor acts on. */
    private fun hasLspFor(doc: Doc) = lspTargetOf(doc) != null
    private fun lspLangId(doc: Doc) = if (doc.scope == "source.python") "python" else RemoteLangs.languageId(doc.scope)

    /** What LspTarget says this tab is served by, as the one rule hasLspFor and clientFor both read. */
    private fun lspTargetOf(doc: Doc) =
        LspTarget.forDoc(doc.scope, doc.remote != null, RemoteLangs.forScope(doc.scope)?.id)

    /**
     * The language client for a tab: pylsp for Python, the server-side one for a remote document's language, and null
     * when nothing serves it. Call off the UI thread.
     *
     * A LOCAL DOCUMENT THAT IS NOT PYTHON HAS NO SERVER, and this used to hand it the Python one: `null` meant Python and
     * `null` meant no server, so a Markdown or JavaScript tab asked pylsp for completions on a buffer that is not Python.
     * The decision is LspTarget.forDoc's now, and the refusal is logged rather than silent.
     */
    private fun clientFor(doc: Doc, explicit: Boolean = true): LspClient? {
        val target = lspTargetOf(doc)
        if (target == null) {
            if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG,
                "op=client result=noserver scope=" + doc.scope + " remote=" + (doc.remote != null) + " doc=" + doc.name)
            return null
        }
        if (target == LspTarget.PYTHON) return ensureLsp()
        val lang = RemoteLangs.forScope(doc.scope) ?: return null
        return ensureRemoteLsp(doc, lang, explicit)
    }

    private val remoteLspFailedAt = HashMap<String, Long>()
    private val remoteLspRetryMs = 60_000L

    /**
     * EVERY WAY OUT OF ensureRemoteLsp THAT HANDS BACK NULL, SAID OUT LOUD. Four routes return null there and every one of
     * them reported only through a toast guarded by `explicit || failed == null`, so a passive caller inside the
     * sixty-second lock-out left no trace anywhere: completion simply stopped, and nothing in an artifact said which of
     * the four it was. `locked` is the field that matters most, because "returned null because it just failed" and
     * "returned null because it is still inside the window" are the same null and opposite diagnoses. It prints for
     * passive callers too, which is the whole point: a diagnostic that only fired on explicit use would miss the case
     * this exists to find.
     */
    private fun remoteLspSay(key: String, why: String, explicit: Boolean, detail: String = "") {
        val failed = remoteLspFailedAt[key]
        val age = failed?.let { System.currentTimeMillis() - it } ?: -1L
        android.util.Log.i("KeyPort", "remote-lsp key=$key why=$why explicit=$explicit locked=${failed != null && age in 0 until remoteLspRetryMs} failedAgoMs=$age" + (if (detail.isEmpty()) "" else " detail=$detail"))
    }

    /** Passive callers (typing, warm-up) skip a server that failed to start in the last minute; explicit feature use retries at once. */
    private fun ensureRemoteLsp(doc: Doc, lang: RemoteLang, explicit: Boolean = true): LspClient? = synchronized(remoteStartLock) {
        val path = doc.remote
        if (path == null) { remoteLspSay("-", "no-path", explicit, "lang=${lang.id}"); return null }
        val dir = path.substringBeforeLast('/', "/").ifEmpty { "/" }
        val root = doc.lspRoot ?: run {
            val r = runCatching { remoteFs.exec(RemoteLangs.rootCommand(lang, dir)) }
            r.exceptionOrNull()?.let { remoteLspSay(lang.id + "|" + dir, "root-threw", explicit, it.javaClass.simpleName) }
            (r.getOrDefault("").trim().lineSequence().lastOrNull { it.startsWith("/") } ?: dir).also { doc.lspRoot = it }
        }
        val key = lang.id + "|" + root
        remoteLsp[key]?.let { if (it.isRunning) return it }
        val failed = remoteLspFailedAt[key]
        if (!explicit && failed != null && System.currentTimeMillis() - failed < remoteLspRetryMs) { remoteLspSay(key, "locked", explicit); return null }
        val check = runCatching { remoteFs.exec(RemoteLangs.checkCommand(lang)) }
        val present = check.getOrDefault("")
        if (!present.contains("KP_OK")) {
            remoteLspSay(key, if (check.isFailure) "check-threw" else "check-missing", explicit, check.exceptionOrNull()?.javaClass?.simpleName ?: "present=" + present.trim().take(40))
            if (explicit || failed == null) runOnUiThread { toast("${lang.bin} is not installed on the server. Install it with: ${lang.install}") }
            remoteLspFailedAt[key] = System.currentTimeMillis()
            return null
        }
        val tsPath = if (lang.id == "ts") {
            val t = runCatching { remoteFs.exec(RemoteLangs.tsserverPathCommand(root)) }
            t.exceptionOrNull()?.let { remoteLspSay(key, "tsserver-threw", explicit, it.javaClass.simpleName) }
            t.getOrDefault("").trim().lineSequence().lastOrNull { it.startsWith("/") }
        } else null
        val c = LspClient({ remoteFs.openStdio(RemoteLangs.startCommand(lang, root)) }, rootUri = RemoteLangs.fileUri(root), requestTimeoutMs = 30_000, initializationOptions = RemoteLangs.initializationOptions(lang, tsPath))
        c.onDiagnostics = { uri, ds, version -> onServerDiagnostics(uri, ds, version) }
        val rootUri = RemoteLangs.fileUri(root)
        c.onDisconnected = {
            // Same rule as the local client: a remote server that died leaves every uri it held answering from text it
            // will never update. A deliberate stop does not come through here.
            val gone = synchronized(lspLock) {
                val prefix = rootUri.trimEnd('/') + "/"
                val g = lspOpen.filter { it.startsWith(prefix) }
                lspOpen.removeAll { it.startsWith(prefix) }
                if (remoteLsp[key] === c) remoteLsp.remove(key)
                g
            }
            noteLspServerGone(gone)
        }
        if (!c.start()) {
            remoteLspSay(key, "start-failed", explicit, c.lastError?.substringAfter("failed with message: ")?.take(160) ?: "")
            if (explicit || failed == null) runOnUiThread { toast("${lang.bin} did not start on the server" + (c.lastError?.let { ": " + it.substringAfter("failed with message: ").take(140) } ?: "")) }
            remoteLspFailedAt[key] = System.currentTimeMillis()
            return null
        }
        remoteLspSay(key, "started", explicit)
        remoteLspFailedAt.remove(key)
        remoteLsp[key] = c
        c
    }

    /** Server diagnostics for a tab are shown like the Python ones: squiggles in the text and the Problems list. */
    private fun onServerDiagnostics(uri: String, ds: List<Diagnostic>, version: Int?) {
        lspDiags[uri] = ds
        lspDiagBook.note(uri, version)
        // A PUSH ABOUT AN OLDER BUFFER IS NOT AN ANSWER ABOUT THIS ONE. The server states the version its diagnostics are
        // about; this app counts its own on every sync. When the published version is below the sent one, the squiggles
        // and the problems list describe text the user has already changed - and until this line nothing could tell that
        // list from a current one.
        val sent = lspSentVersion(uri)
        val behind = LspFreshness.behind(version, sent)
        if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG,
            "op=diags result=" + (if (behind) "behind" else "current") +
                " published=" + (version ?: -1) + " sent=" + (sent ?: -1) + " n=" + ds.size + " uri=" + uri)
        noteLspSyncOk(uri)   // a push for this uri means the server has read text that reached it
        val behindSnap = synchronized(lspLock) {
            val changed = if (behind) lspBehindUris.add(uri) else lspBehindUris.remove(uri)
            if (changed) lspBehindUris.toSet() else null
        }
        if (behindSnap != null) publishLspBehind(behindSnap)
        runOnUiThread {
            for (doc in listOfNotNull(docs.getOrNull(active), otherDoc).distinct()) {
            if (doc.remote != null && RemoteLangs.forScope(doc.scope) != null && lspUri(doc) == uri) applyProblems(doc, ds.map { Diag(it.range.start.line, it.range.start.character, if (it.severity == 1) 1 else 2, it.message, it.source, it.code, if (it.code == "E999") "parse" else null) })
            }
        }
    }

    private fun warmRemoteLsp(doc: Doc) {
        if (doc.remote == null || RemoteLangs.forScope(doc.scope) == null) return
        val wkey = lspUri(doc)
        if (!lspWarmingRemote.add(wkey)) return
        val text = doc.content.toString()
        Thread {
            try { clientFor(doc, false)?.let { lspSync(it, lspUri(doc), text, lspLangId(doc)) } } catch (t: Throwable) { noteLspSyncFailure(wkey, t) } finally { lspWarmingRemote.remove(wkey) }
        }.start()
    }

    private fun lspClose(doc: Doc) {
        val uri = lspUri(doc)
        val lang = if (doc.remote != null) RemoteLangs.forScope(doc.scope) else null
        val key = lang?.let { it.id + "|" + doc.lspRoot }
        lspDiags.remove(uri)
        lspDiagBook.forget(uri)   // a closed document has no diagnostics, and must not keep the version it last had
        Thread {   // the lock can be held while a server starts, so never take it on the UI thread
            // A CLOSED DOCUMENT IS BEHIND ON NOTHING. Both facts are per uri, so both are dropped with it, and inside this
            // thread rather than above it: lspClose runs on the UI thread from the tab close, and lspLock can be held for
            // as long as a server takes to start.
            val closed = synchronized(lspLock) {
                lspBehindUris.remove(uri); lspStale.remove(uri)
                lspBehindUris.toSet() to lspStale.toSet()
            }
            publishLspBehind(closed.first)
            publishLspStale(closed.second)
            val c = (if (key != null) synchronized(remoteStartLock) { remoteLsp[key] } else lsp) ?: return@Thread
            synchronized(lspLock) {
                lspSyncedText.remove(uri)
                if (lspOpen.remove(uri)) runCatching { c.didClose(uri) }
                // The staged copy exists only while the document is open: one directory per tab, removed with it, so
                // filesDir does not accumulate a directory per document ever opened.
                if (uri.startsWith(lspStageRoot)) runCatching { stagedFileOf(uri)?.parentFile?.deleteRecursively() }
            }
        }.start()
    }

    /** Start the language server in the background when a Python file is first shown, so the first hover is warm. */
    private fun warmLsp() {
        if (lsp != null || lspWarming) return
        lspWarming = true
        Thread { try { ensureLsp() } finally { lspWarming = false } }.start()
    }

    private fun settingsFromPrefs(): Settings = Settings(
        fontSize = fontSize, tabSize = tabSize, insertSpaces = IndentStyle.insertSpaces, theme = themeName, wordWrap = wrap,
        autosave = autosaveMode, autosaveDelayMs = autosaveDelayMs, formatOnSave = formatOnSave,
        linkAccess = linkAccessDefault, showWelcome = showWelcomeOn, lineNumbers = lineNumbersOn, lineSpacing = lineSpacing,
    )

    /**
     * Settings: Copy the Current Settings as Text - the values the app is actually using, one `key: value` per line,
     * on the clipboard: "what are your settings?" is the first question of every bug report about a font, an indent or
     * an autosave, and on a phone the answer meant walking the settings page and retyping each row. [SettingsText] does
     * the formatting with the same names settings.json uses, so the answer pastes straight back into a settings file.
     */
    private fun copySettingsText() {
        val text = SettingsText.format(settingsFromPrefs())
        setClipboard(text)
        say("settings.copyText", "Copied " + text.count { it == '\n' } + 1 + " setting(s)")
    }

    /**
     * Settings: Copy the Keybindings as Text - the chord table the app is actually using (the user's bindings where they
     * exist, the defaults everywhere else) on the clipboard, one `chord  command` per line sorted by chord, with a
     * binding's context in brackets and a removal written as it is. [KeymapText] does the formatting; "which chord runs
     * that?" and "is that key taken?" are the questions this answers without opening the keybindings file.
     */
    private fun copyKeymapText() {
        val text = KeymapText.format(keymap.bindings)
        if (text.isEmpty()) { say("settings.copyKeys", "The keymap is empty"); return }
        setClipboard(text)
        say("settings.copyKeys", "Copied " + (text.count { it == '\n' } + 1) + " binding(s)")
    }

    /**
     * Settings: Copy the Command List as Text - every palette command, one per line, with its chord where it has one,
     * on the clipboard. "Is there a command for X?" is a question a reader asks of the app and of a colleague, and the
     * palette itself is a list you scroll rather than a list you can quote. The order is the palette's own, so the
     * answer reads like the thing it describes.
     */
    private fun copyCommandList() {
        val text = commands.joinToString("\n") { c -> if (c.keys.isEmpty()) c.name else c.name + "  (" + c.keys + ")" }
        if (text.isEmpty()) { say("settings.copyCommands", "No commands to copy"); return }
        setClipboard(text)
        say("settings.copyCommands", "Copied " + commands.size + " command(s)")
    }

    /** Apply a settings change from the GUI: update live state, prefs and settings.json. */
    private fun changeSettings(f: (Settings) -> Settings) {
        val base = runCatching {
            SettingsCodec.parse(if (settingsFile.exists()) settingsFile.readText() else "", settingsFromPrefs()).settings
        }.getOrElse { settingsFromPrefs() }
        applySettings(f(base).sanitized())
        runCatching { settingsFile.writeText(settingsFromPrefs().toJson()) }
    }

    private fun applySettings(s: Settings) {
        fontSize = s.fontSize; tabSize = s.tabSize; wrap = s.wordWrap
        IndentStyle.tabSize = s.tabSize; IndentStyle.insertSpaces = s.insertSpaces; insertSpacesUi = s.insertSpaces
        autosaveMode = s.autosave
        autosaveDelayMs = s.autosaveDelayMs
        formatOnSave = s.formatOnSave
        linkAccessDefault = s.linkAccess
        showWelcomeOn = s.showWelcome
        renamePreviewOn = s.renamePreview
        lineNumbersOn = s.lineNumbers
        lineSpacing = s.lineSpacing
        // renamePreview GOES INTO PREFS WITH THE REST, or the flag is memory only: startup reads it from prefs
        // (onCreate), and nothing else ever writes it, so a settings.json that set it true applied until the next launch and
        // then silently reverted. Found while writing the device reading for the preview, before the reading ran.
        prefs.edit().putBoolean("showWelcome", s.showWelcome).putBoolean("renamePreview", s.renamePreview).putFloat("font", fontSize).putInt("tab", tabSize).putBoolean("insertSpaces", s.insertSpaces).putString("autosaveMode", autosaveMode.id).putInt("autosaveDelayMs", autosaveDelayMs).putBoolean("autosaveRemote", autosaveRemote).putBoolean("formatOnSave", formatOnSave).putBoolean("autosave", autosave).putBoolean("wrap", wrap).putBoolean("lineNumbers", lineNumbersOn).putString("linkAccess", linkAccessDefault).apply()
        listOf(ed1, ed2).forEach { it?.setTextSize(fontSize); it?.tabWidth = tabSize; it?.setWordwrap(wrap, true, true); it?.setLineNumberEnabled(lineNumbersOn); it?.setLineSpacing(0f, lineSpacing) }
        if (s.theme != themeName && s.theme in Syntax.themes) {
            themeName = s.theme
            Pal.name = s.theme
            Syntax.setTheme(s.theme)
            listOfNotNull(ed1, ed2).forEach { ed -> ed.colorScheme = Syntax.colorScheme(); ((ed.tag as? Doc) ?: docs.getOrNull(active))?.let { ed.setEditorLanguage(editorLanguage(it)) } }   // both split panes, live
            prefs.edit().putString("theme", s.theme).apply()
        }
    }

    /**
     * Close the Settings overlay. Handing input back is not done here but in the panel's own onDispose, which is the
     * one place every way out of it goes through - Esc, the Close button, the click-outside layer - so a close path
     * added later cannot silently drop the person's keyboard.
     */
    private fun closeSettings() {
        showSettingsUi = false
    }

    /**
     * RUN ONCE AFTER THE SETTINGS OVERLAY HAS HANDED THE KEYBOARD BACK.
     *
     * The restore is posted work (a requestFocus and, with the IME up, a showSoftInput), so a caller that wants the
     * keyboard after it cannot claim in the same call and win: the posted work runs later on the same handler and takes
     * focus back. This is the one place that runs when the restore is finished, so the order is stated rather than hoped
     * for. Cleared before it runs, so a hook that closes another overlay cannot fire itself twice.
     */
    private var afterSettingsRestore: (() -> Unit)? = null

    private fun runAfterSettingsRestore() {
        val next = afterSettingsRestore
        afterSettingsRestore = null
        next?.invoke()
    }

    /**
     * THE TERMINAL CLAIM THE CTRL+J CHORD MAKES AFTER THE SETTINGS OVERLAY HAS CLOSED, AND WHAT IT SAYS WHEN IT CANNOT
     * BE MADE. It posts for the same reason the hook exists - so it runs after the restore's own posted requestFocus
     * rather than beside it - and then looks at the pane instead of assuming it. A claim that lands is visible in the
     * app's own lines without adding one: goFocus logs `term: handoff start` and the pane answers with `term: focus ok`,
     * so the chord's path reads as the restore's `settings-return ... restored=editor` followed by those two. A chord
     * that ends with the keyboard nowhere says so on the status line and on the said channel, which is the same door
     * every other refusal in this app uses, rather than leaving the silence that made this defect invisible.
     */
    private fun claimTerminalAfterSettings() {
        window.decorView.post {
            // A FIRST Ctrl+J HAS NO PANE TO CLAIM. termOpen alone draws an empty panel and goFocus has nothing to hand the
            // keyboard to, so the chord that was meant to open a terminal opened nothing at all - which is the state the
            // device run found. newTerminal() creates the pane, opens it and claims it, the same call Ctrl+` makes.
            if (term == null) newTerminal() else { termOpen = true; goFocus(Focus.TERMINAL) }
        }
    }

    /**
     * Give input back to the owner the panel was opened from. The panel takes focus when it appears, so whatever had
     * it has to be named and given it back: the terminal, the editor, the tree or the panel. The branch this
     * replaces knew only two answers - the terminal, or "give the editor the focus and the keyboard" - which made a
     * person who opened Settings from the tree type into the document behind it; and it restored nothing at all when
     * the keyboard was already down, so every key landed on the window root. The tree and the panel take their keys
     * through dispatchKeyEvent, so restoring the state is what makes them work, and neither of them types, so the
     * keyboard is not raised over them.
     */
    private fun restoreFocusAfterSettings(owner: Focus, imeWasUp: Boolean) {
        val imm = getSystemService(android.view.inputmethod.InputMethodManager::class.java)
        // No pane to hand the terminal back to: the old branch fell through to the editor here and so does this one.
        val target = if (owner == Focus.TERMINAL && term == null) Focus.EDITOR else owner
        when (target) {
            Focus.TERMINAL -> {
                goFocus(Focus.TERMINAL)
                val t = term
                t?.post { t.requestFocus(); if (imeWasUp) imm?.showSoftInput(t, 0) }
                keyboardUp = imeWasUp
            }
            Focus.EDITOR -> {
                goFocus(Focus.EDITOR)
                val v: android.view.View? = editor
                v?.post { v.requestFocus(); if (imeWasUp) imm?.showSoftInput(v, 0) }
                keyboardUp = imeWasUp
            }
            else -> {
                if (focus != target) focus = target
                keyboardUp = false
            }
        }
        // One line, so a row reads the app's own answer instead of inferring it from a marker that may or may not be
        // in the dump.
        android.util.Log.i("KeyPort", "settings-return prevFocus=$owner restored=$target imeWasUp=$imeWasUp keyboardUp=$keyboardUp")
    }

    private fun openSettings() {
        docs.firstOrNull { it.isSettings }?.let { active = docs.indexOf(it); return }
        val text = if (settingsFile.exists()) settingsFile.readText() else settingsFromPrefs().toJson()
        docs.add(Doc(null, "settings.json", text).also { it.isSettings = true })
        active = docs.size - 1
        saveHot(false); persistOpen()
    }

    private fun saveSettings(doc: Doc) {
        val raw = doc.content.toString()
        val r = SettingsCodec.parse(raw, settingsFromPrefs())
        if (r.warnings.any { it.startsWith("invalid JSON") || it == "settings root must be an object" }) {
            toast("Settings not saved: " + r.warnings.first())
            return
        }
        settingsFile.writeText(raw)
        applySettings(r.settings)
        doc.dirty = false
        toast(if (r.warnings.isEmpty()) "Settings applied" else "Applied. " + r.warnings.first())
    }

    private fun setEol(e: LineEnding) {
        val d = docs.getOrNull(active) ?: return
        val base = d.enc ?: EncodingInfo("UTF-8", false, LineEnding.LF, false, false, true)
        d.enc = base.copy(lineEnding = e, mixedLineEndings = false)
        if (!base.binary) d.content.replace(0, d.content.length, EncodingTools.convertLineEnding(d.content.toString(), e))
        d.dirty = true
        toast("Line endings: ${e.name} (applied on save)")
    }

    private fun reopenAs(cs: String) {
        val d = docs.getOrNull(active) ?: return
        val uri = d.uri ?: run { toast("Only for saved files"); return }
        if (d.dirty) { toast("Save or discard changes first"); return }
        Thread {
            try {
                val bytes = contentResolver.openInputStream(uri)?.use { readLimited(it, 5_000_000) } ?: return@Thread
                val dec = EncodingTools.decode(bytes, cs)
                runOnUiThread {
                    d.content.replace(0, d.content.length, dec.text)
                    d.enc = dec.info
                    d.dirty = false
                }
            } catch (e: Exception) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun selectEnclosingBrackets() {
        val ed = editor ?: return
        val str = ed.text.toString()
        val sc = docs.getOrNull(active)?.scope
        val p = EditOps.commentPrefix(sc)?.trim()
        val mask = BracketTools.codeMask(str, if (p != null) listOf(p) else emptyList(), p == "//")
        val r = BracketTools.selectEnclosing(str, ed.cursor.left, ed.cursor.right, mask) ?: run { say("bracket.enclose-none", "No enclosing brackets"); return }
        val a = ed.text.indexer.getCharPosition(r.first)
        val b = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(a.line, a.column, b.line, b.column)
    }

    private fun toggleAutoBrackets() {
        val ed = editor as? KpEditor ?: return
        ed.autoBrackets = !ed.autoBrackets
        prefs.edit().putBoolean("autoBrackets", ed.autoBrackets).apply()
        toast("Auto-close brackets " + (if (ed.autoBrackets) "on" else "off"))
    }

    private fun jumpBracket() {
        val ed = editor ?: return
        val text = ed.text.toString()
        val line = ed.cursor.leftLine
        val col = ed.cursor.leftColumn
        val uri = docs.getOrNull(active)?.let { lspUri(it) } ?: ""
        val t = BracketTools.jumpTarget(text, ed.cursor.left) ?: run { lspSay("bracket", "none", line, col, uri, text); say("bracket.jump-none", "No matching bracket"); return }
        val p = ed.text.indexer.getCharPosition(t)
        lspSay("bracket", "jumped", line, col, uri, text, "at=" + (p.line + 1) + ":" + (p.column + 1))
        ed.setSelection(p.line, p.column)
    }

    /** Outline for any language: pylsp for Python, regex outline for the rest. */
    private fun outline() {
        val doc = docs.getOrNull(active) ?: return
        // THE PANE IS WHAT IS ON SCREEN, SO THE OUTLINE MOVES THE PANE. With the preview open the editor sits behind it, so
        // every row here used to call editor.jumpToLine and move something the reader could not see - the one thing an
        // outline exists not to do. The pane already holds the heading list it is drawing, so the row scrolls that list.
        // LARGE-FILE MODE IS NOT A REASON TO REFUSE ON THIS PATH: the rows only scroll a pane, they edit nothing, and the
        // guard below is about the editor's own outline.
        val shown = preview
        if (shown != null && doc.scope == "text.html.markdown") { outlineOfPreview(shown); return }
        if (doc.light || doc.readOnly) { toast("Outline is off in large-file mode"); return }
        if (hasLspFor(doc)) { lspOutline(); return }
        val syms = SymbolOutline.extract(doc.content.toString(), doc.name)
        if (syms.isEmpty()) { say("outline.nosyms", "No symbols found"); return }
        showList(syms.map { s -> PRow("  ".repeat(s.level) + s.kind + " " + s.name + "  :" + (s.line + 1)) {
            editor?.let { it.jumpToLine(s.line.coerceIn(0, it.text.lineCount - 1)) }
        } }, "${syms.size} symbols")
    }

    /**
     * Go: Copy the Outline - the file's symbols as text, one `kind name  :line` per line indented by nesting, through
     * the same [SymbolOutline.extract] the outline list uses, so the two cannot disagree about what a symbol is. A
     * commit message, a code review note or a message to a colleague wants that list, and on a phone the only route was
     * reading it off the list row by row. Large-file mode has no outline to copy, and a file with no symbols is refused.
     */
    private fun copyOutline() {
        val doc = docs.getOrNull(active) ?: run { say("go.copyOutline", "No file is open"); return }
        if (doc.light || doc.readOnly) { say("go.copyOutline", "Outline is off in large-file mode"); return }
        val syms = SymbolOutline.extract(doc.content.toString(), doc.name)
        if (syms.isEmpty()) { say("go.copyOutline", "No symbols found"); return }
        val text = syms.joinToString("\n") { s -> "  ".repeat(s.level) + s.kind + " " + s.name + "  :" + (s.line + 1) }
        setClipboard(text)
        say("go.copyOutline", "Copied " + syms.size + " symbol(s)")
    }

    /**
     * Terminal: Run the Selected Text - the command a reader has written in the editor goes to the shell and runs, in one
     * step. On a phone the alternative is select, copy, switch to the terminal, paste, Enter: five gestures for what the
     * reader means as one. The text is folded to ONE line (the shell would otherwise take the first newline as the end of
     * the command and run the rest as separate commands) and sent through [TerminalPane.sendCommand], which appends the
     * Return. No selection, no terminal or a selection that folds to nothing is refused.
     */
    private fun runSelectionInTerminal() {
        val ed = editor ?: run { say("terminal.runSelection", "No editor to read a selection from"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("terminal.runSelection", "Select the command to run first"); return }
        val cmd = ed.text.substring(c.left, c.right).replace('\r', ' ').replace('\n', ' ').trim()
        if (cmd.isEmpty()) { say("terminal.runSelection", "The selection is empty"); return }
        if (term?.sendCommand(cmd) != true) { say("terminal.runSelection", "No terminal to run it in"); return }
        say("terminal.runSelection", "Ran: " + cmd.take(40))
    }

    /**
     * Go: Next / Previous Symbol - jump the caret to the next or previous symbol's line through [SymbolNav.step], the
     * outline's own extractor behind it. The outline is a list a reader scrolls; stepping through it is what a desktop
     * editor does with a chord, and on a phone the list was the only route. Large-file mode has no outline, the ends do
     * not wrap, and the symbol's kind and name are reported.
     */
    /**
     * Go: Next / Previous Comment - a well-commented module has a header block, a paragraph before every function and a
     * note wherever something is surprising; finding them by scrolling on a phone is one long drag, and `Go: Next
     * Symbol` jumps to the code rather than to what was written about it. [CommentNav.step] takes the line prefix from
     * [CommentSyntax] (the same table the comment commands use) and, for a language with no line prefix, its block
     * delimiters; the search starts at the NEXT line so a caret already on a comment moves on, and it does not wrap.
     */
    /**
     * Edit: Select the Comment Block - a docstring, a header or a paragraph of explanation is several lines, and copying
     * it means dragging two selection handles to exactly the first and last one, in a file that scrolls under the finger.
     * [CommentBlock.range] answers the contiguous run of comment lines around the caret, a blank line ending the run
     * because a blank line between two paragraphs is the paragraph break; a caret outside any comment, or a language with
     * no comment, is refused out loud rather than answered with the line the caret happens to be on.
     */
    private fun selectCommentBlock() {
        val doc = docs.getOrNull(active) ?: run { say("edit.selectCommentBlock", "No file is open"); return }
        val ed = editor ?: run { say("edit.selectCommentBlock", "No editor to select in"); return }
        val c = ed.cursor
        val range = CommentBlock.range(ed.text.toString(), c.leftLine, doc.scope)
        if (range == null) { say("edit.selectCommentBlock", "The caret is not in a comment"); return }
        val t = ed.text
        val start = t.getCharIndex(range.first, 0)
        val end = t.getCharIndex(range.second, t.getLineString(range.second).length)
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(end)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.selectCommentBlock", "Selected " + (range.second - range.first + 1) + " comment line(s)")
    }

    /**
     * Go: Next / Previous TODO / FIXME - `TODO`, `FIXME`, `XXX` and `HACK` are how a codebase says "not finished" and
     * "do not trust this", and they are scattered by nature: one in a header, one three hundred lines down, one in a
     * test. `Go: Next Comment` finds comments, not the ones that matter. [TodoNav.step] matches the marker as a WORD
     * bounded by something that is not a letter or a digit, so `todoCount` is a variable rather than a task, starts at
     * the next line and does not wrap - the same rules `Go: Next Comment` follows - and reports which marker it found.
     */
    /**
     * Edit: Copy the TODO List - `Go: Next TODO` walks the markers one at a time; a reader who wants the whole set, to
     * paste into a task list, a review comment or a commit body, has to walk the file and copy each line by hand, on a
     * phone one drag per marker. [TodoList.of] is the same scan collected, in the `path:line  text` shape the Problems
     * list uses, with the line's indentation trimmed and the marker found by the same word-bounded rule the navigation
     * uses. A file with no marker is refused instead of copying an empty clipboard.
     */
    private fun copyTodoList() {
        val doc = docs.getOrNull(active) ?: run { say("edit.copyTodos", "No file is open"); return }
        val list = TodoList.of(doc.content.toString(), doc.name)
        if (list == null) { say("edit.copyTodos", "No TODO, FIXME, XXX or HACK in this file"); return }
        setClipboard(list)
        say("edit.copyTodos", "Copied " + list.count { it == '\n' }.plus(1) + " marker(s)")
    }

    private fun stepTodo(forward: Boolean) {
        val id = if (forward) "go.nextTodo" else "go.prevTodo"
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val ed = editor ?: run { say(id, "No editor to move in"); return }
        val hit = TodoNav.step(ed.text.toString(), ed.cursor.leftLine, forward)
        if (hit == null) { say(id, if (forward) "No TODO below this line" else "No TODO above this line"); return }
        ed.jumpToLine(hit.first.coerceIn(0, ed.text.lineCount - 1))
        ed.ensureSelectionVisible()
        say(id, hit.second + " at line " + (hit.first + 1))
    }

    private fun stepComment(forward: Boolean) {
        val id = if (forward) "go.nextComment" else "go.prevComment"
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val ed = editor ?: run { say(id, "No editor to move in"); return }
        val line = CommentNav.step(ed.text.toString(), ed.cursor.leftLine, forward, doc.scope)
        if (line == null) { say(id, if (forward) "No comment below this line" else "No comment above this line"); return }
        ed.jumpToLine(line.coerceIn(0, ed.text.lineCount - 1))
        ed.ensureSelectionVisible()
        say(id, "Comment at line " + (line + 1))
    }

    private fun stepSymbol(forward: Boolean) {
        val id = if (forward) "go.nextSymbol" else "go.prevSymbol"
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val ed = editor ?: run { say(id, "No editor to move in"); return }
        if (doc.light || doc.readOnly) { say(id, "Outline is off in large-file mode"); return }
        val syms = SymbolOutline.extract(doc.content.toString(), doc.name)
        val sym = SymbolNav.step(syms, ed.cursor.leftLine, forward)
        if (sym == null) { say(id, if (forward) "No symbol below this one" else "No symbol above this one"); return }
        ed.jumpToLine(sym.line.coerceIn(0, ed.text.lineCount - 1))
        ed.ensureSelectionVisible()
        say(id, sym.kind + " " + sym.name)
    }

/**
     * The headings of the pane the reader is looking at. Each row scrolls the pane's lazy list to that item; the index is
     * the pane's own, not the source line, because one item can be several lines and several items can come from one.
     */
    private fun outlineOfPreview(display: MdDisplay) {
        val rows = MdOutline.entries(display.items)
        if (rows.isEmpty()) { say("outline.nosyms", "No symbols found"); return }
        showList(rows.map { e ->
            PRow("  ".repeat(MdOutline.indent(e.level)) + e.text) { previewCtl.jumpTo(e.index) }
        }, "${rows.size} headings")
    }

    private fun showList(rows: List<PRow>, info: String) {
        palMode = PalMode.LIST
        listAll = rows
        query = ""
        paletteSel = 0
        palInfo = info
        updateMatches()
        palReturn = Focus.EDITOR
        focus = Focus.PALETTE
    }

    private fun lspPython(op: String, f: (LspClient, LspFeatures, String, Int, Int, String, Doc) -> Unit) {
        // A LANGUAGE COMMAND THAT CANNOT RUN SAYS SO ON THE OP CHANNEL. These two returns were silent, so a chord that
        // reached the command with no document or no editor attached left no trace at all: the row saw no op= line and
        // read it as a client failure or as a dead key, and both are wrong. Same shape as the dead Ctrl+Shift+Y.
        val doc = docs.getOrNull(active) ?: run {
            if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, "op=$op result=nodoc active=$active docs=${docs.size}")
            return
        }
        val ed = editor ?: run {
            if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, "op=$op result=noeditor doc=${doc.name}")
            return
        }
        val line = ed.cursor.leftLine
        val col = ed.cursor.leftColumn
        val text = doc.content.toString()
        val uri = lspUri(doc)
        if (!hasLspFor(doc)) { lspSay(op, "unsupported", line, col, uri, text); toast("Language features work in Python files, and on the server for TypeScript, JavaScript, Go and Kotlin"); return }
        toast("Asking language server...")
        Thread {
            try {
                val c = clientFor(doc) ?: run { lspSay(op, "nostart", line, col, uri, text); runOnUiThread { toast("Language server failed to start") }; return@Thread }
                lspSync(c, uri, text, lspLangId(doc))
                f(c, LspFeatures(c.asRpc(), 15_000), uri, line, col, text, doc)
            } catch (e: Throwable) { lspSay(op, "error", line, col, uri, text, e.message ?: e.javaClass.simpleName); runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    /**
     * Debug builds only: the line carries file URIs and the identifier under the caret, which is what the QA rows
     * run on and not something to keep in a release log. The rows run app-debug.apk, so they still read it.
     */
    private val lspLogEnabled: Boolean by lazy {
        (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0
    }

    /** One structured line per language-server outcome on logcat (see [LspOutcome]). The toast the user sees is untouched. */
    private fun lspSay(op: String, result: String, line: Int, col: Int, uri: String, text: String? = null, detail: String? = null) {
        if (!lspLogEnabled) return
        android.util.Log.i(LspOutcome.TAG, LspOutcome.line(op, result, line, col, uri, text?.let { LspOutcome.wordAt(it, line, col) }, detail))
    }

    private fun jumpTo(r: LspRange) {
        editor?.let {
            it.jumpToLine(r.start.line.coerceIn(0, it.text.lineCount - 1))
            it.setSelection(r.start.line.coerceIn(0, it.text.lineCount - 1), r.start.character)
        }
    }

    private fun lspDefinition() = lspPython("def") { cl, f, uri, l, c, text, doc ->
        val reqV = lspSentVersion(uri)
        val locs = kotlinx.coroutines.runBlocking { f.definition(uri, l, c) }
        runOnUiThread {
            val here = locs.filter { it.uri == uri }
            when {
                here.isNotEmpty() -> { lspSay("def", "ok", l, c, uri, text, "at=" + (here[0].range.start.line + 1) + ":" + (here[0].range.start.character + 1)); jumpTo(here[0].range) }
                locs.isNotEmpty() && RemoteLangs.pathFromUri(locs[0].uri) != null && docs.getOrNull(active)?.remote != null -> {
                    lspSay("def", "ok", l, c, uri, text, "file=" + refLabel(locs[0].uri, locs.map { it.uri }))
                    openRemote(RemoteLangs.pathFromUri(locs[0].uri)!!, locs[0].range.start.line + 1)
                }
                locs.isNotEmpty() -> { val name = refLabel(locs[0].uri, locs.map { it.uri }); lspSay("def", "elsewhere", l, c, uri, text, "file=" + name + ":" + (locs[0].range.start.line + 1)); toast("Defined outside this file: " + name + ":" + (locs[0].range.start.line + 1)) }
                else -> { lspSay("def", "empty", l, c, uri, text); sayNoAnswer(cl, doc, uri, "lsp.nodef", "No definition found") }
            }
            sayIfMoved(uri, reqV)
        }
    }

    /**
     * Ctrl+Shift+Y: the type of the expression at the caret, as a jump. The three outcomes and their log vocabulary are
     * the definition command's, because a row has to be able to read WHICH one happened: at= for a jump inside this
     * file, file= for another file, empty for an answer with no location. What is new is that the question is asked at
     * all: the server has answered textDocument/typeDefinition since before this app could jump to a definition, and an
     * instance's class was reachable only by Find References and reading the file.
     */
    private fun lspTypeDefinition() = lspPython("typedef") { cl, f, uri, l, c, text, doc ->
        val reqV = lspSentVersion(uri)
        val locs = kotlinx.coroutines.runBlocking { f.typeDefinition(uri, l, c) }
        runOnUiThread {
            val here = locs.filter { it.uri == uri }
            when {
                here.isNotEmpty() -> { lspSay("typedef", "ok", l, c, uri, text, "at=" + (here[0].range.start.line + 1) + ":" + (here[0].range.start.character + 1)); jumpTo(here[0].range) }
                locs.isNotEmpty() && RemoteLangs.pathFromUri(locs[0].uri) != null && docs.getOrNull(active)?.remote != null -> {
                    lspSay("typedef", "ok", l, c, uri, text, "file=" + refLabel(locs[0].uri, locs.map { it.uri }))
                    openRemote(RemoteLangs.pathFromUri(locs[0].uri)!!, locs[0].range.start.line + 1)
                }
                // AN ANSWER THAT POINTS SOMEWHERE ELSE IS STILL AN ANSWER, AND IT IS SAID ON THE STATUS LINE. This branch
                // used to say it in a toast, which is a system window that lives about two seconds and is not in the
                // activity's view tree - so uiautomator could not read it and a person looking a moment later saw
                // nothing at all. On the device that read as the command doing nothing while the log said
                // result=elsewhere: builtins.pyi:328, a real answer nobody could see. Every other outcome here already
                // speaks on the status line; a toast is the one channel that leaves no artifact to read.
                locs.isNotEmpty() -> {
                    // NAMED SO THE SENTENCE IS NOT AMBIGUOUS: the shortest unique tail of the target's path, which is
                    // the bare file name for every ordinary project and two segments when two files share a name.
                    val name = refLabel(locs[0].uri, locs.map { it.uri })
                    val lineNo = locs[0].range.start.line + 1
                    lspSay("typedef", "elsewhere", l, c, uri, text, "file=" + name + ":" + lineNo)
                    say("lsp.typedef", "Type defined outside this file: " + name + ":" + lineNo)
                    // AND WHEN THE TARGET IS A FILE THIS APP CAN READ, IT OPENS - read-only, at the line, the way a
                    // stub is opened elsewhere. builtins.pyi lives inside the app's own python tree, so a tab the user
                    // can close beats a sentence naming a file they cannot reach; when the target is not readable the
                    // sentence is the whole answer and that is not a shortfall.
                    val target = RemoteLangs.pathFromUri(locs[0].uri)?.let { java.io.File(it) }
                    if (target != null && target.isFile && target.canRead() && target.length() <= 2_000_000) {
                        val at = locs[0].range.start.line.coerceAtLeast(0)
                        // ONE TAB PER FILE, and read-only. A stub opened twice used to appear twice, so every
                        // Ctrl+Shift+Y added a tab, and the tab it added was editable: a key typed into builtins.pyi
                        // changed the text under a name that says it is the stub. The tab is found by the file's own
                        // uri, and it refuses typing the way every other read-only tab does.
                        val open = docs.indexOfFirst { it.uri?.toString() == locs[0].uri }
                        if (open >= 0) {
                            active = open
                            docs[open].also { d -> d.caretLine = at; d.caretCol = locs[0].range.start.character; d.setCaret(true, at, locs[0].range.start.character, true) }
                            return@runOnUiThread
                        }
                        runCatching { target.readText() }.getOrNull()?.let { body ->
                            docs.add(Doc(android.net.Uri.fromFile(target), name, body).also { d ->
                                d.readOnly = true
                                d.statusNote = "read-only: outside this project"
                                d.caretLine = at; d.caretCol = 0; d.setCaret(true, at, 0, true)
                            })
                            active = docs.size - 1
                        }
                    }
                }
                else -> { lspSay("typedef", "empty", l, c, uri, text); sayNoAnswer(cl, doc, uri, "lsp.notypedef", "No type definition found") }
            }
            sayIfMoved(uri, reqV)
        }
    }

    private fun lspReferences() = lspPython("refs") { _, f, uri, l, c, text, _ ->
        val reqV = lspSentVersion(uri)
        val locs = kotlinx.coroutines.runBlocking { f.references(uri, l, c) }
        // THE DECLARATION IS ASKED FOR SEPARATELY. A references answer carries the declaration among its sites and does
        // not say which one it is, so "the definition comes first" cannot be read off the answer alone. This is the same
        // request F12 makes on the same position, so a server that answers one answers the other.
        // UNDER ITS OWN SHORT DEADLINE, AND ONLY WHEN THERE IS SOMETHING TO ORDER. It decides one row's position, so it is
        // not worth the command's five seconds: a stalled server costs a reorder and the title says the order is by file,
        // line and column. An empty references answer has no sites to order, so it does not ask at all.
        val declLocs = if (locs.isEmpty()) emptyList()
            else kotlinx.coroutines.runBlocking { f.definitionWithin(uri, l, c, RefOrder.DECL_TIMEOUT_MS) }
        val lines = text.split("\n")
        runOnUiThread {
            // A REFERENCE IN ANOTHER FILE IS STILL A REFERENCE. This list dropped every location whose uri was not the open
            // document, so "find references" answered for one file and said nothing about the rest - the half of the answer an
            // IDE is asked for most often. Other files are now listed with their own name and open at the line on Enter; the
            // same-file rows keep the line text they always had, because that is what a reader scans first. The count in the
            // app's own line names the files as well as the locations, so a row can read both without a screenshot.
            // A STABLE BASE ORDER. The server answers in its own order, which for jedi is not the order a reader scans, so the
            // list is first sorted by uri, line and column: the same references in a stable order, which is also what makes two
            // runs comparable line by line instead of by set. The declaration is moved to the front below.
            val sorted = locs.sortedWith(compareBy({ it.uri }, { it.range.start.line }, { it.range.start.character }))
            // WHERE EACH LOCATION ACTUALLY IS: a staged copy is resolved to the document that owns it before any row is
            // built, so the file count counts that document once instead of counting the copy beside it.
            // ONE SITE, ONE ROW. A staged document is also a real file the server can see through rootUri, so the
            // same call site comes back twice: once under the staged path and once under the real one. Both resolve
            // to the document that owns them, which leaves two identical locations, and counting them twice reported
            // a name used three times as seven locations in three files. The duplicate is not a second site; it is
            // the same site spelled two ways, so it is dropped after resolution, on the uri and the position.
            // THE SAME SITE UNDER TWO SPELLINGS IS ONE SITE. Resolving a staged copy to its owner is not enough on its
            // own: the owner carries a SAF uri and the server answers that same file as a file:// uri, so the duplicate
            // arrives as two different strings and a comparison on the string keeps both. fileKey() reduces both to one
            // name for the file, and the dedupe, the split and the file count all use it.
            val resolved = sorted.map { resolveRef(it) }
                .distinctBy { fileKey(it.uri) + "|" + it.range.start.line + "|" + it.range.start.character }
            // THE DECLARATION FIRST, THEN EVERY OTHER SITE BY FILE, LINE AND COLUMN. Sorting by uri alone put the import in
            // app.py above the definition in lib.py: a correct order for a file listing and the wrong one for a reader, who
            // scans the declaration first. Measured on the box on 3de8c648 - the list drew app.py:1:17 before lib.py:1:5.
            // A site is the declaration when it is where textDocument/definition answered for this same position; when the
            // server answers no definition the rule degrades to file, line and column rather than inventing one.
            val declKeys = declLocs.map {
                val r = resolveRef(it)
                fileKey(r.uri) + "|" + r.range.start.line + "|" + r.range.start.character
            }.toSet()
            val ordered = RefOrder.order(
                resolved.map { (fileKey(it.uri) + "|" + it.range.start.line + "|" + it.range.start.character) in declKeys },
                resolved.map { fileKey(it.uri) },
                resolved.map { it.range.start.line },
                resolved.map { it.range.start.character }
            ).map { resolved[it] }
            // THE OPEN DOCUMENT IS RESOLVED TOO. The uri this command asked with is the one the server was handed - for a
            // local document that is the staged path - while every resolved location now carries the document's own uri, so
            // comparing a location against the raw request uri would put the whole file in the "other files" list.
            val selfKey = fileKey(docOwningLocation(uri)?.uri?.toString() ?: uri)
            val there = ordered.filter { fileKey(it.uri) != selfKey }
            // THE COUNT IS THE FILES THE ANSWER NAMES, NOT "THE OPEN DOCUMENT PLUS THE OTHERS": a name used only in
            // another file answered one location in two files, because the open document was counted without having a
            // site. RefFiles holds the rule and a JVM test holds the rule.
            val files = RefFiles.count(ordered.map { fileKey(it.uri) })
            val copies = ordered.count { it.serverCopy }
            // EVERY ROW NAMES ITS FILE, THE OPEN DOCUMENT INCLUDED. This list used to print a bare "line:column" for a
            // location inside the document being searched and a file name only for the others, so four references in two
            // files read as four anonymous lines. RefRows.label is the rule, and a JVM test holds it.
            val selfName = docOwningLocation(uri)?.name ?: uri.substringAfterLast('/')
            // ONE SEQUENCE, NOT TWO CONCATENATED ONES. The rows used to be built as "the open document's rows, then the
            // others", which put every other file after the open one - so a definition in lib.py was always drawn below a
            // call in app.py, whatever the sort above said. The label and the Enter behaviour still differ by file; the
            // ORDER is now the ordered answer's own, and that is what makes the declaration reach the top of the list.
            val rows = ordered.map { loc ->
                if (fileKey(loc.uri) == selfKey) {
                    PRow(RefRows.label(selfName, loc.range.start.line + 1, loc.range.start.character + 1) +
                        "  " + (lines.getOrNull(loc.range.start.line)?.trim()?.take(70) ?: "")) { jumpTo(loc.range) }
                } else {
                    // openAt takes a ONE-BASED line and subtracts one itself (MainActivity.kt:6771), while an LSP range is
                    // zero-based, so the line is converted here: passing the raw range line would land every jump one line high.
                    PRow(RefRows.label(loc.uri.substringAfterLast('/'), loc.range.start.line + 1, loc.range.start.character + 1,
                        loc.serverCopy)) {
                        // A COPY NO TAB OWNS IS NOT OPENED: an edit there is discarded by the next sync, so the row says where
                        // the location is instead - the same rule as a location with no tab at all.
                        if (loc.serverCopy) say("lsp.refcopy", "That reference is in a language-server copy no open tab owns; it was not opened")
                        else openAt(Uri.parse(loc.uri), loc.range.start.line + 1)
                    }
                }
            }
            // EVERY RESOLVED SITE, SAID OUT LOUD. The answer line carries three numbers and no names, so a count that
            // looks wrong can only be guessed at from outside. This carries the uri and position behind each number,
            // under the same gate, on the same tag - so the next measurement can name the files instead of inferring them.
            // THE LINES ARE WRITTEN IN THE ORDER THE LIST DRAWS, so a row comparing the log to the screen compares the
            // same sequence and not one order against another.
            if (lspLogEnabled) ordered.forEachIndexed { i, loc ->
                android.util.Log.i(LspOutcome.TAG, "refs-site " + (i + 1) + "/" + ordered.size +
                    " uri=" + loc.uri + " line=" + (loc.range.start.line + 1) + " col=" + (loc.range.start.character + 1) +
                    (if (loc.serverCopy) " copy=1" else "") + (if (fileKey(loc.uri) == selfKey) " self=1" else ""))
            }
            lspSay("refs", if (rows.isEmpty()) "empty" else "ok", l, c, uri, text,
                "n=" + rows.size + " files=" + files + (if (copies > 0) " copies=" + copies else ""))
            if (rows.isEmpty()) say("lsp.norefs", "No references")
            else showList(rows, "${rows.size} references" + (if (there.isEmpty()) "" else " in $files files") +
                RefOrder.orderNote(declLocs.isNotEmpty()) + LspApply.note(lspSentVersion(uri) != reqV))
        }
    }

    /**
     * Ctrl+.: the fixes the server offers for the problem on this line, applied to the open buffer.
     *
     * THE PROBLEMS SENT ARE THE ONES ON SCREEN. The request carries the diagnostics this app is showing for the caret's
     * line, because a server asked with an empty context answers nothing even when it had a fix, and the list the user is
     * reading is the list the fix is about.
     */
    private fun lspQuickFix() = lspPython("fix") { _, f, uri, l, c, text, doc ->
        // THE VERSION THE SERVER WAS HANDED FOR THESE FIXES. A quick fix is applied after the user picks a row, so the gap
        // between the answer and the write is as long as the user takes to read the list.
        val reqV = lspSentVersion(uri)
        val spans = lspDiags[uri]?.map { it.range.start.line to it.range.end.line } ?: emptyList()
        val mine = QuickFix.atLine(spans, l)
        val diags = (lspDiags[uri] ?: emptyList()).filterIndexed { i, _ -> i in mine }
        val actions = kotlinx.coroutines.runBlocking {
            f.codeActions(uri, l, c, diags.map { f.diagnosticMap(it) })
        }
        runOnUiThread {
            if (actions.isEmpty()) {
                lspSay("fix", "empty", l, c, uri, text)
                say("lsp.nofix", "No quick fixes here")
                return@runOnUiThread
            }
            showList(actions.map { a -> PRow(a.title) { applyQuickFix(a, doc, uri, l, c, reqV) } },
                actions.size.toString() + " quick fix" + (if (actions.size == 1) "" else "es") +
                    LspApply.note(lspSentVersion(uri) != reqV))
        }
    }

    /** The chosen fix, applied the way the rename command applies an edit: to this buffer, under the unchanged guard. */
    private fun applyQuickFix(a: KpAction, doc: Doc, uri: String, l: Int, c: Int, requestedVersion: Int?) {
        val plan = LspFeatures.renamePlan(a.edit, uri)
        val why = QuickFix.refusal(plan.otherFiles)
        if (why != null) {
            lspSay("fix", "elsewhere", l, c, uri, doc.content.toString(),
                "title=" + a.title + " files=" + plan.otherFiles.size)
            say("lsp.fixother", why)
            return
        }
        val edits = plan.current
        if (edits.isNullOrEmpty()) {
            lspSay("fix", "noedit", l, c, uri, doc.content.toString(), "title=" + a.title)
            say("lsp.nofix", "That fix carries no edit for this file")
            return
        }
        val before = doc.content.toString()
        // THE FIX IS CHECKED BEFORE IT IS WRITTEN. A code action computed on text the server no longer holds would rewrite
        // the wrong lines, and the buffer being unchanged is exactly what makes that silent.
        val refuse = applyRefusal(uri, requestedVersion, before, doc.content.toString(), "applied")
        if (refuse != null) {
            lspSay("fix", refuse.token, l, c, uri, before, "title=" + a.title + " reqV=" + (requestedVersion ?: -1) + " nowV=" + (lspSentVersion(uri) ?: -1))
            say("lsp.fixstale", refuse.sentence)
            return
        }
        val after = LspFeatures.applyEdits(before, edits)
        val applied = Fresh.ifUnchanged(before, doc.content.toString()) {
            doc.content.replace(0, doc.content.length, after)
            true
        } ?: false
        if (!applied) {
            lspSay("fix", "stale", l, c, uri, before, "title=" + a.title)
            say("lsp.fixstale", "Not applied: the file changed meanwhile. Run it again")
            return
        }
        lspSay("fix", "ok", l, c, uri, after, "title=" + a.title + " edits=" + edits.size)
        say("lsp.fix", "Fixed: " + a.title)
    }

    private fun lspOutline() = lspPython("symbols") { _, f, uri, l, c, text, _ ->
        val reqV = lspSentVersion(uri)
        val syms = kotlinx.coroutines.runBlocking { f.documentSymbols(uri) }
        val rows = ArrayList<PRow>()
        fun walk(l: List<DocSymbol>, d: Int) { for (s in l) { rows.add(PRow("  ".repeat(d) + symbolKindName(s.kind) + " " + s.name + "  :" + (s.selection.start.line + 1)) { jumpTo(s.selection) }); walk(s.children, d + 1) } }
        walk(syms, 0)
        runOnUiThread {
            lspSay("symbols", if (rows.isEmpty()) "empty" else "ok", l, c, uri, text, "n=" + rows.size)
            if (rows.isEmpty()) say("lsp.nosyms", "No symbols")
            else showList(rows, "${rows.size} symbols" + LspApply.note(lspSentVersion(uri) != reqV))
        }
    }

    /**
     * ORGANIZE IMPORTS ON THE OPEN BUFFER, AS ONE UNDO STEP.
     *
     * It edits the document and nothing else: no save, no upload, no formatting of anything but the block. Ctrl+Z puts
     * the file back exactly as it was, because the whole replacement goes through the content once - the same call the
     * case commands and the line-ending switch make.
     *
     * IT SAYS WHY WHEN IT DECLINES. "Imports: no import statement at the top of the file" and "Imports: already
     * organized" are different answers to a press that changed nothing, and a reader who cannot tell them apart cannot
     * tell a broken command from a tidy file. The log line carries the same two facts for a row.
     */
    /**
     * RUN THE TEST THE CARET IS IN, BY ITS PYTEST NODE ID, IN THE TERMINAL F5 ALREADY USES.
     *
     * Which test and which id are [PyTestTarget]'s business and are asserted there: `path::test` at module level,
     * `path::TestClass::test` inside a class pytest collects, no `[param]` suffix so a parametrised test expands to all
     * of its cases, and a refusal with the reason for a nested class or a class named outside pytest's Test* default.
     *
     * THE BUFFER IS WHAT RUNS, AS IT IS WITH F5. A remote tab has to be saved first - the same refusal, in the same
     * words - because the terminal runs on the server and the server has the old copy. A local tab is written into the
     * shell's own run folder exactly as F5 writes it, so the test that runs is the text on screen.
     *
     * `python3 -m pytest` AND NOT `pytest`: the module form is found when the console script is not on PATH, which is the
     * usual state of a phone's shell and of a server reached over SSH with a bare environment.
     */
    private fun runNearestTest() {
        val doc = docs.getOrNull(active) ?: run { say("test.nodoc", "Run test: no document open"); return }
        if (doc.scope != "source.python") { say("test.notpython", "Run test works on .py files"); return }
        val caret = editor?.cursor?.leftLine ?: doc.caretLine
        val found = PyTestTarget.find(doc.content.toString(), caret)
        val target = found.target ?: run { say("test.notest", "Run test: " + found.reason); return }
        runPythonTestTarget(doc, target, "test.run")
    }

    /** Python: Run Test Class at Caret - pytest on the Test* class around the caret via PyTestTarget.findClass. */
    private fun runTestClassAtCaret() {
        val doc = docs.getOrNull(active) ?: run { say("test.nodoc", "Run test class: no document open"); return }
        if (doc.scope != "source.python") { say("test.notpython", "Run test class works on .py files"); return }
        val caret = editor?.cursor?.leftLine ?: doc.caretLine
        val found = PyTestTarget.findClass(doc.content.toString(), caret)
        val target = found.target ?: run { say("test.noclass", "Run test class: " + found.reason); return }
        runPythonTestTarget(doc, target, "test.runClass")
    }

    /**
     * Run one pytest node id for [target] in the current [doc] - the shared body of Run Nearest Test and Run Test
     * Class at Caret. A remote tab must be saved and the node is `serverPath::id`; a local tab is written into the
     * per-tab folder under filesDir/run with its sanitized own name and run with local = true. [tag] names the action
     * on the said channel so the two commands remain distinguishable; the log line keeps "test.run".
     */
    private fun runPythonTestTarget(doc: Doc, target: PyTestTarget.Target, tag: String) {
        val rp = doc.remote
        if (rp != null) {
            if (doc.dirty) { toast("Save first (Ctrl+S), the server copy is older"); return }
            val node = rp + "::" + target.nodeId
            say(tag, "pytest " + target.nodeId)
            android.util.Log.i("KeyPort", "test.run node='" + node + "' doc='" + doc.name + "' remote=true")
            runInTerminal("python3 -m pytest -q " + shq(node), rp.substringBeforeLast('/', "/").ifEmpty { "/" })
            return
        }
        val dir = java.io.File(filesDir, "run/" + doc.hotId.take(8)).apply { mkdirs() }
        val fileName = doc.name.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val dest = java.io.File(dir, fileName)
        try { dest.writeText(doc.content.toString()) }
        catch (e: Throwable) { say("run.writefail", "Could not write ${dest.name}: ${e.message}"); return }
        val node = dest.absolutePath + "::" + target.nodeId
        say(tag, "pytest " + target.nodeId)
        android.util.Log.i("KeyPort", "test.run node='" + node + "' doc='" + doc.name + "' remote=false")
        runInTerminal("python3 -m pytest -q " + shq(node), dir.absolutePath, local = true)
    }

    /**
     * Python: Insert Main Guard - append PyMainGuard.BLOCK to the open Python document through PyMainGuard.insert
     * (refuses a file that already has a guard; spacing keeps one blank line above the block). Replaces the whole
     * content in one content edit, the same door Organize Imports and Insert TOC use; a non-Python or read-only tab
     * is refused with a message.
     */
    private fun insertMainGuard() {
        val doc = docs.getOrNull(active) ?: run { say("python.mainGuard", "No document open"); return }
        if (doc.scope != "source.python") { say("python.mainGuard", "Insert Main Guard works on .py files"); return }
        if (doc.readOnly) { say("python.mainGuard", "Read-only: " + (doc.note ?: "large file")); return }
        val out = PyMainGuard.insert(doc.content.toString()) ?: run { say("python.mainGuard", "A main guard is already present"); return }
        doc.content.replace(0, doc.content.length, out)
        say("python.mainGuard", "Main guard added")
    }

    /**
     * Python: Insert Shebang - prefix the open Python file with PyShebang.LINE unless it already starts with `#!`;
     * non-Python and read-only tabs are refused, the existing bytes are kept, one content replace, reported out loud.
     */
    private fun insertShebang() {
        val doc = docs.getOrNull(active) ?: run { say("python.shebang", "No document open"); return }
        if (doc.scope != "source.python") { say("python.shebang", "Insert Shebang works on .py files"); return }
        if (doc.readOnly) { say("python.shebang", "Read-only: " + (doc.note ?: "large file")); return }
        val out = PyShebang.insert(doc.content.toString()) ?: run { say("python.shebang", "A shebang is already present"); return }
        doc.content.replace(0, doc.content.length, out)
        say("python.shebang", "Shebang added")
    }

    /**
     * Python: Run Tests in Current File - pytest on the whole file the reader is in, rather than only the one test the
     * caret is inside. The remote case refuses a dirty server copy (same rule as Run Nearest Test), then runs
     * `python3 -m pytest -q` on the server path in its folder; the local case writes the buffer into a per-tab folder
     * under filesDir/run with the file's own sanitized name (pytest collects a test file by its name) and runs the
     * local shell there. Every exit names itself on the said channel / log; the local and remote commands use the same
     * runInTerminal door as Run Current File and Run Nearest Test.
     */
    private fun runTestsInFile() {
        val doc = docs.getOrNull(active) ?: run { say("test.nodoc", "Run tests: no document open"); return }
        if (doc.scope != "source.python") { say("test.notpython", "Run tests works on .py files"); return }
        val rp = doc.remote
        if (rp != null) {
            if (doc.dirty) { toast("Save first (Ctrl+S), the server copy is older"); return }
            say("test.runFile", "pytest " + doc.name)
            android.util.Log.i("KeyPort", "test.runFile path='" + rp + "' remote=true")
            runInTerminal("python3 -m pytest -q " + shq(rp), rp.substringBeforeLast('/', "/").ifEmpty { "/" })
            return
        }
        val dir = java.io.File(filesDir, "run/" + doc.hotId.take(8)).apply { mkdirs() }
        val fileName = doc.name.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val dest = java.io.File(dir, fileName)
        try { dest.writeText(doc.content.toString()) }
        catch (e: Throwable) { say("run.writefail", "Could not write ${dest.name}: ${e.message}"); return }
        say("test.runFile", "pytest " + dest.name)
        android.util.Log.i("KeyPort", "test.runFile path='" + dest.absolutePath + "' remote=false doc='" + doc.name + "'")
        runInTerminal("python3 -m pytest -q " + shq(dest.absolutePath), dir.absolutePath, local = true)
    }

    private fun toggleFormatOnSave() {
        formatOnSave = !formatOnSave
        prefs.edit().putBoolean("formatOnSave", formatOnSave).apply()
        toast(if (formatOnSave) "Format Python on save ON" else "Format Python on save off")
        android.util.Log.i("KeyPort", "format.onSave enabled=" + formatOnSave)
    }

    /**
     * FORMAT THEN WRITE: the save the user asked for, with the formatter's answer folded into it.
     *
     * WHY THIS IS NOT `lspFormat()` FOLLOWED BY `write()`. `lspPython` returns before it ever calls its lambda when there
     * is no document, no editor, no server for the file or no client to start - so a save that waited for that lambda
     * would, in exactly the states where formatting cannot work, save NOTHING. A save must not be able to disappear
     * because a formatter did not run, so the write is unconditional here and the format is the optional part.
     *
     * AND IT IS NOT SILENT WHEN THE FORMAT DID NOT HAPPEN. `format.unformatted` on the said channel says the file was
     * saved without formatting and why, which is the channel this app already speaks on; a reader who turned the flag on
     * must not be left believing black ran when it did not. A successful format says `format.saved`.
     *
     * THE BUFFER IS RE-READ WHEN THE ANSWER ARRIVES, not trusted from before the request: the user can type while the
     * formatter works, and `applyFormat` returns null when the edits no longer fit the text, in which case the save
     * writes what the user has rather than a stale reformat of what they had.
     */
    private fun formatThenWrite(doc: Doc) {
        if (!hasLspFor(doc)) { say("format.unformatted", "Saved without formatting: no language server for this file"); write(doc); return }
        val uri = lspUri(doc)
        val langId = lspLangId(doc)
        val snap = doc.content.toString()
        Thread {
            try {
                val c = clientFor(doc) ?: throw IllegalStateException("the language server did not start")
                lspSync(c, uri, snap, langId)
                // THE VERSION THE SERVER WAS HANDED, kept for the moment the answer is folded into the save: this path
                // writes to DISK, so an answer about text the server no longer holds is a stale reformat of the file.
                val reqV = lspSentVersion(uri)
                val res = kotlinx.coroutines.runBlocking {
                    LspFeatures(c.asRpc(), 15_000).formatChecked(uri, tabSize.coerceIn(Settings.TAB_MIN, Settings.TAB_MAX), IndentStyle.insertSpaces)
                }
                val err = res.exceptionOrNull()
                val edits = res.getOrNull()
                runOnUiThread {
                    if (err != null) {
                        say("format.unformatted", "Saved without formatting: " + (err.message ?: err.javaClass.simpleName))
                        write(doc)
                        return@runOnUiThread
                    }
                    val now = doc.content.toString()
                    // THE SAVE IS NEVER LOST, THE STALE REFORMAT IS. applyFormat already returns null when the edits no
                    // longer fit the text, which covers the buffer moving under the request; it cannot cover a server that
                    // fell behind, because edits computed on older text can still fit the current one. So the version is
                    // checked here too, and a refusal saves the file as the user has it and says why.
                    val refuse = applyRefusal(uri, reqV, snap, now, "saved with formatting")
                    if (refuse != null) {
                        lspSay("format", refuse.token, 0, 0, uri, now, "path=save reqV=" + (reqV ?: -1) + " nowV=" + (lspSentVersion(uri) ?: -1))
                        say("format.unformatted", "Saved without formatting: " + refuse.sentence)
                        write(doc)
                        return@runOnUiThread
                    }
                    val out = LspFeatures.applyFormat(now, edits ?: emptyList())
                    if (out == null || out == now) { write(doc); return@runOnUiThread }
                    doc.content.replace(0, doc.content.length, out)
                    say("format.saved", "Formatted and saved")
                    write(doc)
                }
            } catch (e: Throwable) {
                runOnUiThread {
                    say("format.unformatted", "Saved without formatting: " + (e.message ?: e.javaClass.simpleName))
                    write(doc)
                }
            }
        }.start()
    }

    /**
     * INSERT THE DOCSTRING STUB FOR THE FUNCTION THE CARET IS IN.
     *
     * The stub, its parameters and its three refusals are [PyDocstring]'s, asserted in a JVM test. What is here is the
     * buffer edit and the answer: a refusal goes on the said channel with the reason it refused - not inside a function,
     * already has a docstring, or a signature that cannot be read - because those three are different problems and a
     * reader who is told only "cannot insert" cannot tell a caret in the wrong place from a def this app cannot parse.
     *
     * The insert is one call on the content, so one Ctrl+Z takes the stub back out.
     */
    /**
     * THE MARKDOWN DOCUMENT AS HTML, ON THE CLIPBOARD.
     *
     * The preview renders to a canvas, so a document that reads correctly here had no way out of the app. This puts one
     * standalone HTML file on the clipboard - inline styles, no scripts, nothing fetched - which is what a reader wants
     * to paste into a blog, an email or a ticket.
     *
     * IT SAYS WHAT IT LEFT OUT. [MdHtml.Out.notes] names the two things an export cannot carry over: raw HTML in the
     * source is escaped rather than passed through, and a relative image or link still points at a relative path. Those
     * go on the said channel with the size, so a reader is never left with an export that silently dropped something.
     *
     * PDF IS NOT OFFERED HERE, deliberately: this app ships no PDF engine, and adding a dependency to a document export
     * is a device-side decision with a build cost, not something a command should smuggle in.
     */
    /**
     * THE EXPORT'S DESTINATION, AND THE ONE QUESTION IT ASKS.
     *
     * The HTML is written beside the markdown when the tab has a document behind it and the provider allows a new file
     * there, because that is the only location where the document's relative images and links still resolve. When the
     * document has relative targets, the reader is asked before that happens - and the question is answerable with no:
     * "Choose a folder..." sends the export to the picker, and the note the question promised is then said where the
     * file actually went ([MdExport.elsewhereNote]). A no that silently dropped the note would be the defect the question
     * exists to prevent, so the note and the question are one function's two ends and a JVM test asserts they cannot
     * drift apart.
     *
     * No question is asked when there is nothing relative: a document of absolute links renders the same wherever its
     * HTML lands, and a dialog there would train the reader to dismiss the one that matters.
     */
    private var pendingHtml: String? = null
    private var pendingHtmlName = "document.html"
    private var pendingHtmlRelative = 0

    private val htmlSaveLauncher =
        registerForActivityResult(ActivityResultContracts.CreateDocument("text/html")) { uri ->
            val html = pendingHtml
            pendingHtml = null
            if (uri == null) { say("mdhtml.cancel", "Export cancelled, nothing written"); return@registerForActivityResult }
            if (html == null) { say("mdhtml.failed", "Export: there was nothing to write"); return@registerForActivityResult }
            val ok = runCatching { contentResolver.openOutputStream(uri, "wt")?.use { it.write(html.toByteArray()) } }.isSuccess
            if (!ok) { say("mdhtml.failed", "Could not write " + pendingHtmlName); return@registerForActivityResult }
            // A NO IS NOT A SILENCE: the note the question promised is said here, where the file actually went.
            val note = MdExport.elsewhereNote(pendingHtmlRelative)
            say("mdhtml.saved", "HTML saved: " + pendingHtmlName + (if (note.isEmpty()) "" else " - " + note))
            android.util.Log.i("KeyPort", "mdhtml.saved to=picker name='" + pendingHtmlName + "' relative=" + pendingHtmlRelative)
        }

    /** The folder a document sits in, as a document uri the provider can create a sibling in. */
    private fun parentDocumentOf(doc: Doc): Uri? = runCatching {
        val u = doc.uri ?: return@runCatching null
        val id = android.provider.DocumentsContract.getDocumentId(u)
        val parentId = id.substringBeforeLast('/', "")
        if (parentId.isEmpty()) null else android.provider.DocumentsContract.buildDocumentUriUsingTree(u, parentId)
    }.getOrNull()

    private fun saveHtmlBeside(parent: Uri, name: String, html: String) {
        val created = runCatching {
            android.provider.DocumentsContract.createDocument(contentResolver, parent, "text/html", name)
        }.getOrNull()
        if (created == null) {
            // THE FOLDER MAY REFUSE A NEW FILE - a read-only tree, or a provider with no create support. The export does
            // not disappear with the refusal: the picker opens and the relative-target note travels to that path instead.
            say("mdhtml.nobeside", "Could not create $name beside the markdown, so choose where to save it")
            pendingHtml = html; pendingHtmlName = name
            runCatching { htmlSaveLauncher.launch(name) }
            return
        }
        val ok = runCatching { contentResolver.openOutputStream(created, "wt")?.use { it.write(html.toByteArray()) } }.isSuccess
        if (!ok) { say("mdhtml.failed", "Could not write $name"); return }
        say("mdhtml.saved", "HTML saved beside the markdown: $name")
        android.util.Log.i("KeyPort", "mdhtml.saved to=beside name='" + name + "' bytes=" + html.length)
    }

    private fun exportMarkdownHtml() {
        val doc = docs.getOrNull(active) ?: run { say("mdhtml.nodoc", "Export HTML: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("mdhtml.notmd", "Export HTML works on .md files"); return }
        val out = MdHtml.document(doc.content.toString(), title = doc.name.substringBeforeLast('.'))
        val name = MdExport.htmlName(doc.name)
        pendingHtml = out.html; pendingHtmlName = name; pendingHtmlRelative = out.relativeTargets
        val parent = parentDocumentOf(doc)
        val question = MdExport.besideQuestion(out.relativeTargets, doc.name)
        android.util.Log.i("KeyPort", "mdhtml.export doc='" + doc.name + "' name='" + name + "' relative=" + out.relativeTargets + " beside=" + (parent != null))
        when {
            parent == null -> {
                // No folder behind the tab (an untitled buffer, or a uri with no parent): the picker is the only place
                // the file can go, and the note travels with it.
                say("mdhtml.picker", "Choose where to save " + name)
                runCatching { htmlSaveLauncher.launch(name) }
            }
            question == null -> saveHtmlBeside(parent, name, out.html)
            else -> showTrackedDialog("mdexport", android.app.AlertDialog.Builder(this)
                .setTitle("Export HTML")
                .setMessage(question)
                .setPositiveButton("Save beside it") { _, _ -> saveHtmlBeside(parent, name, out.html) }
                .setNegativeButton("Choose a folder...") { _, _ -> runCatching { htmlSaveLauncher.launch(name) } }
                .setNeutralButton("Cancel") { _, _ -> say("mdhtml.cancel", "Export cancelled, nothing written") }
                .create())
        }
    }

    /**
     * INSERT OR UPDATE THE CONTENTS LIST.
     *
     * The list, its anchors and its markers are [MdToc]'s and are asserted in a JVM test, including a repeated heading
     * whose anchors have to be disambiguated the way the preview numbers them. What is here is the buffer edit and the
     * answer: a refusal says which refusal it was - fewer than two headings, or a document with one marker and not the
     * other, where replacing between them would eat the document - because "nothing happened" is not an answer a reader
     * can act on.
     *
     * One call on the content, so one Ctrl+Z puts the document back exactly as it was.
     */
    /**
     * RENAME THE HEADING THE CARET IS ON, AND REWRITE THE FRAGMENTS THAT NAMED IT.
     *
     * The rename, the anchor arithmetic and the refusal are [MdHeadingRename]'s, asserted in a JVM test. What is here is
     * the prompt, the buffer edit and the answer: a refusal says which one it was - not a heading, empty text, the same
     * text, or a rename that would renumber another heading and break links this edit never named - because a reader who
     * is told only "not renamed" cannot tell a caret in the wrong place from a rename the document cannot afford.
     *
     * The prompt is pre-filled with the heading's current text so a rename is an edit rather than a retype, and the whole
     * change is one call on the content: one Ctrl+Z puts the heading and every fragment back.
     */
    private fun renameHeading() {
        val doc = docs.getOrNull(active) ?: run { say("mdrename.nodoc", "Rename heading: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("mdrename.notmd", "Rename heading works on .md files"); return }
        if (doc.readOnly) { toast("Read-only: " + (doc.note ?: "large file")); return }
        val line = editor?.cursor?.leftLine ?: doc.caretLine
        val current = runCatching { doc.content.getLineString(line) }.getOrNull().orEmpty()
        val preset = current.trimStart().removePrefix("#").removePrefix("#").removePrefix("#")
            .removePrefix("#").removePrefix("#").removePrefix("#").trim()
        promptInput("New heading text", preset) { t ->
            val r = MdHeadingRename.rename(doc.content.toString(), line, t)
            android.util.Log.i("KeyPort", "mdrename changed=" + r.changed + " links=" + r.linksRewritten + " reason='" + r.reason + "' doc='" + doc.name + "'")
            if (!r.changed) { say("mdrename.none", "Rename heading: " + r.reason); return@promptInput }
            doc.content.replace(0, doc.content.length, r.text)
            say("mdrename.done", "Heading " + r.reason)
        }
    }

    /**
     * WHICH LINKS IN THIS DOCUMENT GO NOWHERE.
     *
     * The contents writer and the heading renamer both write `](#anchor)` fragments and nothing checked that they resolve,
     * so a list could be built, a heading renamed, and the first sign of trouble was a tap that did not move the pane.
     * The decision - which targets to ask about, and what counts as broken - is [MdLinkCheck]'s and is asserted in a JVM
     * test; what is here is the device half: the file test the check is handed, and the answer.
     *
     * THE FILE TEST IS THE PART THAT MUST NOT BE GUESSED. A relative target was already resolved against the document's
     * own location by [MdLinks.resolve] - the same function a tap goes through - so what arrives here is an absolute path
     * or a content uri inside the document's tree, and this only answers whether it is there. Asking the filesystem about
     * the raw `pics/shot.png`, or resolving against the app's working directory, would call every image in every note
     * missing, which is the failure the check exists to prevent rather than to add.
     *
     * IT CHANGES NOTHING, so a read-only tab is not refused: a document that cannot be edited still has links, and the one
     * thing worse than a dead link is a check that will not look at it. A tab that holds only part of a file has no scope
     * at all, and that is a different answer from "not a markdown file" - it says which part is missing.
     */
    private fun checkMarkdownLinks() {
        val doc = docs.getOrNull(active) ?: run { say("mdlink.nodoc", "Check Links: no document open"); return }
        if (doc.scope != "text.html.markdown") {
            val markdownName = doc.name.lowercase().let { it.endsWith(".md") || it.endsWith(".markdown") }
            if (markdownName) say("mdlink.partial", "Check Links: this tab holds only part of the file (" + (doc.note ?: "read-only") + "), so the links in the rest are not in it")
            else say("mdlink.notmd", "Check Links works on .md files")
            return
        }
        val docPath = MdImages.documentPath(doc.uri?.toString())
        val exists: (String) -> Boolean = { target ->
            if (target.startsWith("content://")) {
                runCatching { contentResolver.openInputStream(android.net.Uri.parse(target))?.use { true } ?: false }.getOrDefault(false)
            } else {
                java.io.File(target).exists()
            }
        }
        val r = MdLinkCheck.check(doc.content.toString(), docPath, exists)
        say("mdlink.check", "Check Links: " + MdLinkCheck.summary(r))
        android.util.Log.i("KeyPort", "mdlink.check checked=" + r.checked + " broken=" + r.broken.size + " skipped=" + r.skipped + " doc='" + doc.name + "' path='" + (docPath ?: "-") + "' at=" + r.broken.joinToString("|") { it.line.toString() + ":" + it.target })
    }

    private fun insertToc() {
        val doc = docs.getOrNull(active) ?: run { say("mdtoc.nodoc", "Table of contents: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("mdtoc.notmd", "Table of contents works on .md files"); return }
        if (doc.readOnly) { toast("Read-only: " + (doc.note ?: "large file")); return }
        val r = MdToc.build(doc.content.toString())
        android.util.Log.i("KeyPort", "mdtoc.build changed=" + r.changed + " entries=" + r.entries + " reason='" + r.reason + "' doc='" + doc.name + "'")
        if (!r.changed) { say("mdtoc.none", "Table of contents: " + r.reason); return }
        doc.content.replace(0, doc.content.length, r.text)
        say("mdtoc.done", "Table of contents " + r.reason + " (" + r.entries + " headings)")
    }

    /**
     * Markdown: Copy Plain Text - the note without its markers, on the clipboard, for a chat message, an email or a
     * form that renders nothing. The selection when there is one, the whole document otherwise; the stripping is
     * [MdPlainText]'s (headings, quotes, list markers, fences, emphasis, links), so what is copied is the words and the
     * line structure, not a rendered document. A non-Markdown tab is refused, and the size is reported.
     */
    /**
     * Edit: Split Selection into Lines... - ask for the delimiter and turn the selected text into one item per line
     * through [SplitText.split] (literal delimiter, items trimmed, empty items dropped). The inverse of Join Lines: a
     * comma-separated list that arrived as one long line becomes a list without placing the caret at every comma. No
     * selection, an empty delimiter or a block that does not contain it is refused with a message, and the result is
     * one edit and one undo.
     */
    private fun splitSelectionIntoLines() {
        val ed = editor ?: run { say("edit.splitLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.splitLines", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.splitLines", "Select the text to split first"); return }
        promptInput("split at (one or more characters)") { delim ->
            if (delim.isEmpty()) { say("edit.splitLines", "Nothing to split at"); return@promptInput }
            val out = SplitText.split(ed.text.substring(c.left, c.right), delim)
            if (out == null) { say("edit.splitLines", "No \"" + delim + "\" in the selection"); return@promptInput }
            val t = ed.text
            t.beginBatchEdit()
            try {
                t.replace(c.left, c.right, out)
            } finally {
                t.endBatchEdit()
            }
            val p = t.indexer.getCharPosition(c.left)
            val q = t.indexer.getCharPosition(c.left + out.length)
            ed.setSelectionRegion(p.line, p.column, q.line, q.column)
            doc.dirty = true
            say("edit.splitLines", "Split into " + (out.count { it == '\n' } + 1) + " line(s)")
        }
    }

    /**
     * Edit: Number the Selected Lines - `1. `, `2. ` ... in front of every non-blank line the selection spans, keeping
     * each line's indentation and replacing a number the line already carries, through [LineNumbers.plan]. Blank lines
     * and fenced code are skipped and do not consume a number; the edits go in reverse in one batch (one undo), the doc
     * is marked dirty and the count is reported. Nothing to number is refused.
     */
    /**
     * Problems: Copy as Text - the open document's problem list on the clipboard, one problem per line in the shape
     * `path:line:col: severity: message (source/code)`, sorted by position. The formatting is [ProblemText]'s; this
     * only refuses an empty list and reports the count, so a reader can paste the list into a message instead of
     * retyping line numbers by hand.
     */
    /**
     * Edit: Collapse Blank Lines - a run of two or more blank lines becomes one, in the selection or the whole
     * document, through [BlankLines.collapse]. Remove Blank Lines is the other command and does the other thing: it
     * deletes every blank line, which is right for compacting a list and wrong for prose, where the blank line is the
     * paragraph break. One edit, one undo, and the count is reported; nothing to collapse is refused.
     */
    /**
     * Edit: Wrap the Selected Lines as a JSON Array - the selected lines become one JSON array of strings through
     * [JsonLines.array], with [JsonText]'s escaping so a line carrying a quote, a backslash or a tab stays valid JSON.
     * A fixture, a test table or a config value is what this is for, and on a phone it is a quote, a comma and a newline
     * per line by hand. Blank lines are dropped; no selection or nothing but blanks is refused.
     */
    private fun linesAsJsonArray() {
        val ed = editor ?: run { say("edit.linesToJsonArray", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.linesToJsonArray", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.linesToJsonArray", "Select the lines to wrap first"); return }
        val out = JsonLines.array(ed.text.substring(c.left, c.right))
        if (out == null) { say("edit.linesToJsonArray", "The selection has no lines to wrap"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(c.left, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(c.left)
        val q = t.indexer.getCharPosition(c.left + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.linesToJsonArray", "Wrapped " + (out.count { it == ',' } + 1) + " item(s) as a JSON array")
    }

    /**
     * Edit: Unwrap a JSON Array into Lines - the other direction of Wrap the Selected Lines: an array of strings copied
     * out of an API response or a config becomes one item per line through [JsonLines.unwrap], so it can be read and
     * edited as a list. Strict on purpose (an array of strings, parsed by [MiniJson]); no selection, a non-array or an
     * array of anything but strings is refused rather than half-converted.
     */
    private fun jsonArrayToLines() {
        val ed = editor ?: run { say("edit.jsonArrayToLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.jsonArrayToLines", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.jsonArrayToLines", "Select the JSON array first"); return }
        val lines = ed.text.substring(c.left, c.right).count { it == '\n' } + 1
        val reason = EditOps.unwrapJsonArray(ed)
        if (reason != null) { say("edit.jsonArrayToLines", "Cannot unwrap: " + reason); return }
        doc.dirty = true
        say("edit.jsonArrayToLines", "Unwrapped into " + lines + " line(s)")
    }

    /**
     * Edit: Select Whole Lines - grows the selection to column 0 of its first line and the last character of its last
     * line through [WholeLines.range], because a selection dragged on a phone almost never lands on the boundaries and
     * every line command (sort, filter, number, indent, comment) reads whole lines. A bare caret grows to its own line.
     */
    private fun selectWholeLines() {
        val ed = editor ?: run { say("edit.selectWholeLines", "No editor to select in"); return }
        val c = ed.cursor
        val r = WholeLines.range(ed.text.toString(), c.left, c.right)
        val p = ed.text.indexer.getCharPosition(r.first)
        val q = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.selectWholeLines", "Selected " + (q.line - p.line + 1) + " whole line(s)")
    }

    /**
     * Edit: Extend the Selection by a Line - grows the selection one line downward per press through
     * [ExtendLine.grow], the gesture a desktop does with Shift+Down and a phone does by dragging a handle and hoping.
     * The start never moves, a bare caret grows to its own whole line first, and a selection already reaching the last
     * line says so instead of doing nothing.
     */
    private fun extendSelectionLine() {
        val ed = editor ?: run { say("edit.extendLine", "No editor to select in"); return }
        val c = ed.cursor
        val r = ExtendLine.grow(ed.text.toString(), c.left, c.right)
        if (r == null) { say("edit.extendLine", "The selection already reaches the last line"); return }
        val p = ed.text.indexer.getCharPosition(r.first)
        val q = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.extendLine", "Selected " + (q.line - p.line + 1) + " line(s)")
    }

    /**
     * Edit: Shrink the Selection by a Line - drops the selection's last line through [ExtendLine.shrink], for a drag
     * that went one line too far; a one-line selection collapses to the caret at its start, and an empty selection says
     * there is nothing to shrink.
     */
    private fun shrinkSelectionLine() {
        val ed = editor ?: run { say("edit.shrinkLine", "No editor to select in"); return }
        val c = ed.cursor
        val r = ExtendLine.shrink(ed.text.toString(), c.left, c.right)
        if (r == null) { say("edit.shrinkLine", "Nothing is selected to shrink"); return }
        val p = ed.text.indexer.getCharPosition(r.first)
        val q = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.shrinkLine", if (r.first == r.second) "Selection collapsed" else "Selected " + (q.line - p.line + 1) + " line(s)")
    }

    /**
     * Edit: Select Lines... - ask for a range (`40-52`, `40`, `40:52`) and select those whole lines, through
     * [LineRange.parse]. Selecting an exact block on a phone means dragging two handles to the right rows, and a review
     * comment or a copy that says "lines 40 to 52" is a range the reader already has in their head. The range is
     * ordered and clamped by the parser, the selection is scrolled into view and the count is reported; a spec it cannot
     * read or one past the end is refused with the accepted shape.
     */
    private fun selectLinesPrompt() {
        val ed = editor ?: run { say("edit.selectLines", "No editor to select in"); return }
        promptInput("lines to select, e.g. 40-52") { spec ->
            val r = LineRange.parse(spec, ed.text.lineCount)
            if (r == null) {
                say("edit.selectLines", "Use first-last, e.g. 40-52 (1-" + ed.text.lineCount + ")")
                return@promptInput
            }
            val end = ed.text.getColumnCount(r.last)
            ed.setSelectionRegion(r.first, 0, r.last, end)
            ed.ensureSelectionVisible()
            say("edit.selectLines", "Selected " + r.count + " line(s)")
        }
    }

    /**
     * Edit: Collapse the Selection to Its Start / End - keep the block selected but put the caret at one end of it, which
     * on a phone is otherwise a re-tap on exactly the right character. The selection is dropped and the caret lands at the
     * start (or the end) of what was selected; a bare caret is already collapsed and says so instead of pretending.
     */
    private fun collapseSelection(toStart: Boolean) {
        val id = if (toStart) "edit.collapseToStart" else "edit.collapseToEnd"
        val ed = editor ?: run { say(id, "No editor to change"); return }
        val c = ed.cursor
        if (!c.isSelected) { say(id, "Nothing is selected"); return }
        val at = if (toStart) c.left else c.right
        val p = ed.text.indexer.getCharPosition(at)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        ed.ensureSelectionVisible()
        say(id, if (toStart) "Caret at the start of the selection" else "Caret at the end of the selection")
    }

    /**
     * Edit: Insert the File Name as a Comment - a header line carrying the open file's name in the language's own comment
     * syntax, through [NameComment.line], inserted at the caret (or over the selection) by [EditOps.insertAtCaret] so it is
     * one undo. The marker comes from [CommentSyntax], the table the comment commands use, so a language that gains a
     * prefix gains it here too; a language with neither a line prefix nor block delimiters is refused.
     */
    private fun insertNameComment() {
        val doc = docs.getOrNull(active) ?: run { say("edit.insertNameComment", "No file is open"); return }
        val ed = editor ?: run { say("edit.insertNameComment", "No editor to insert into"); return }
        val name = DocPath.fileName(doc.name)
        val text = NameComment.line(doc.scope, name)
        if (text == null) { say("edit.insertNameComment", "This language has no comment syntax to put the name in"); return }
        // A COMMENT LINE NEEDS ITS OWN LINE. Inserted at the start of a line that already has text, `# notes.py` ran into
        // it and produced `# notes.pyx` - the comment swallowed the code it was meant to sit above. The newline is added
        // only when there IS text after the caret on that line, so an empty line does not gain a blank one.
        val line = ed.text.getLineString(ed.cursor.leftLine)
        val tail = ed.cursor.leftColumn < line.length
        if (!EditOps.insertAtCaret(ed, if (tail) text + "\n" else text)) { say("edit.insertNameComment", "This tab has no name"); return }
        doc.dirty = true
        say("edit.insertNameComment", "Inserted " + text)
    }

    /**
     * Edit: Insert a Rule Under This Line - a run of `=` as wide as the caret line's visible text, inserted as the next
     * line, through [Underline.rule]. `Title` over `=====` is a setext heading in Markdown and a separator in a note, and
     * the width has to match or it looks like a mistake; counting characters by eye on a phone is not a thing anyone can
     * do. One edit, one undo, the caret left at the end of the rule; a blank line is refused because there is nothing to
     * underline.
     */
    private fun insertRuleUnder() {
        val ed = editor ?: run { say("edit.ruleUnder", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.ruleUnder", "No file is open"); return }
        val line = ed.cursor.leftLine
        val rule = Underline.rule(ed.text.getLineString(line)) ?: run { say("edit.ruleUnder", "This line has nothing to underline"); return }
        val t = ed.text
        val col = t.getColumnCount(line)
        t.beginBatchEdit()
        try {
            t.insert(line, col, "\n" + rule)
        } finally {
            t.endBatchEdit()
        }
        ed.setSelectionRegion(line + 1, rule.length, line + 1, rule.length)
        doc.dirty = true
        say("edit.ruleUnder", "Inserted a rule " + rule.length + " wide")
    }

    /**
     * Edit: Select Whole Words - grows the selection outward to word boundaries through [WholeWords.range], so a drag that
     * started or ended in the middle of a word becomes a clean word range for the commands that act on "the word". A
     * selection already on word boundaries comes back unchanged, and a bare caret is left where it is (there is nothing to
     * grow).
     */
    private fun selectWholeWords() {
        val ed = editor ?: run { say("edit.selectWords", "No editor to select in"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.selectWords", "Select part of a word first"); return }
        val r = WholeWords.range(ed.text.toString(), c.left, c.right)
        if (r.first == c.left && r.second == c.right) { say("edit.selectWords", "Already whole words"); return }
        val p = ed.text.indexer.getCharPosition(r.first)
        val q = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.selectWords", "Selected whole words")
    }

    /**
     * Edit: Select the Paragraph at the Caret - the run of non-blank lines the caret sits in, through
     * [Paragraph.range], selected so it can be copied, quoted or emboldened without dragging two selection handles.
     * The range stops at the paragraph's own text (no trailing newline); a caret on a blank line is refused, because
     * there is no paragraph there and selecting a neighbour would be a guess.
     */
    private fun selectParagraph() {
        val ed = editor ?: run { say("edit.selectParagraph", "No editor to select in"); return }
        val text = ed.text.toString()
        val r = Paragraph.range(text, ed.cursor.left)
        if (r == null) { say("edit.selectParagraph", "The caret is not in a paragraph"); return }
        val p = ed.text.indexer.getCharPosition(r.first)
        val q = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.selectParagraph", "Selected " + (q.line - p.line + 1) + " line(s)")
    }

    /**
     * Edit: Count Words and Characters - the words, characters and lines of the selection, or of the whole document
     * when nothing is selected, reported on the status line through [TextStats]. A note, a post or a commit message is
     * judged by its word count and a phone has no status bar for it; nothing is edited, so the document is not marked
     * dirty and there is nothing to undo.
     */
    private fun countTextStats() {
        val ed = editor ?: run { say("edit.countStats", "No editor to count"); return }
        val c = ed.cursor
        val text = if (c.isSelected) ed.text.substring(c.left, c.right) else ed.text.toString()
        val s = TextStats.of(text)
        if (s.chars == 0) { say("edit.countStats", "Nothing to count"); return }
        say("edit.countStats", TextStats.sentence(s) + (if (c.isSelected) " in the selection" else ""))
    }

    /**
     * Edit: Duplicate the Selection N Times... - ask for a count and replace the selection with the original plus that
     * many copies, through [RepeatText.plan], in one edit and one undo with the whole run selected. Duplicate Selection
     * makes one copy; twelve rows of the same template is the case this serves. No selection is refused, and a count it
     * cannot read or one out of range is refused with the accepted range.
     */
    private fun duplicateSelectionNTimes() {
        val ed = editor ?: run { say("edit.duplicateNTimes", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.duplicateNTimes", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.duplicateNTimes", "Select the text to duplicate first"); return }
        promptInput("how many copies? (1-" + RepeatText.MAX + ")") { spec ->
            val n = spec.trim().toIntOrNull()
            if (n == null || n < 1 || n > RepeatText.MAX) {
                say("edit.duplicateNTimes", "Use a number from 1 to " + RepeatText.MAX)
                return@promptInput
            }
            val plan = RepeatText.plan(ed.text.toString(), c.left, c.right, n)
            if (plan == null) { say("edit.duplicateNTimes", "Select the text to duplicate first"); return@promptInput }
            val t = ed.text
            t.beginBatchEdit()
            try {
                t.replace(plan.start, plan.end, plan.text)
            } finally {
                t.endBatchEdit()
            }
            val p = t.indexer.getCharPosition(plan.selStart)
            val q = t.indexer.getCharPosition(plan.selEnd)
            ed.setSelectionRegion(p.line, p.column, q.line, q.column)
            doc.dirty = true
            say("edit.duplicateNTimes", "Duplicated " + n + " time(s)")
        }
    }

    /**
     * Edit: Duplicate the Paragraph - [ParagraphOps.duplicate] copies the paragraph at the caret after itself with one
     * blank line between, and the copy is left selected so the reader can edit it straight away. One edit, one undo.
     * A caret on a blank line is refused.
     */
    private fun duplicateParagraph() {
        val ed = editor ?: run { say("edit.duplicateParagraph", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.duplicateParagraph", "No file is open"); return }
        val e = ParagraphOps.duplicate(ed.text.toString(), ed.cursor.left)
        if (e == null) { say("edit.duplicateParagraph", "The caret is not in a paragraph"); return }
        applyParagraphEdit(ed, e)
        doc.dirty = true
        say("edit.duplicateParagraph", "Paragraph duplicated")
    }

    /**
     * Edit: Delete the Paragraph - [ParagraphOps.delete] removes the paragraph at the caret AND the blank line that
     * separated it, so the paragraphs around it close up instead of leaving a hole. One edit, one undo; a caret on a
     * blank line is refused.
     */
    private fun deleteParagraph() {
        val ed = editor ?: run { say("edit.deleteParagraph", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.deleteParagraph", "No file is open"); return }
        val e = ParagraphOps.delete(ed.text.toString(), ed.cursor.left)
        if (e == null) { say("edit.deleteParagraph", "The caret is not in a paragraph"); return }
        applyParagraphEdit(ed, e)
        doc.dirty = true
        say("edit.deleteParagraph", "Paragraph deleted")
    }

    /**
     * Edit: Move the Paragraph Up / Down - [ParagraphOps.moveUp]/[moveDown] swap the paragraph at the caret with the one
     * next to it in one edit (one undo) and leave the moved paragraph selected where it landed, so a second run moves it
     * again. The first and last paragraph have no neighbour to swap with and are refused.
     */
    private fun moveParagraph(up: Boolean) {
        val id = if (up) "edit.moveParagraphUp" else "edit.moveParagraphDown"
        val ed = editor ?: run { say(id, "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val e = if (up) ParagraphOps.moveUp(ed.text.toString(), ed.cursor.left)
        else ParagraphOps.moveDown(ed.text.toString(), ed.cursor.left)
        if (e == null) {
            say(id, if (up) "No paragraph above to swap with" else "No paragraph below to swap with")
            return
        }
        applyParagraphEdit(ed, e)
        doc.dirty = true
        say(id, "Paragraph moved " + (if (up) "up" else "down"))
    }

    /**
     * Go: Next / Previous Paragraph - move the caret to the first line of the next or previous paragraph, through
     * [ParagraphNav.step]. Ctrl+Down and Ctrl+Up do this in a desktop editor and a phone has no such key. The caret goes
     * to column 0 of the paragraph's first line, the line is scrolled into view and its text is reported; the step does
     * not wrap, so the last paragraph has no next one and the first no previous one.
     */
    private fun stepParagraph(forward: Boolean) {
        val id = if (forward) "go.nextParagraph" else "go.prevParagraph"
        val ed = editor ?: run { say(id, "No editor to move in"); return }
        val target = ParagraphNav.step(ed.text.toString(), ed.cursor.leftLine, forward)
        if (target == null) { say(id, if (forward) "No paragraph below this one" else "No paragraph above this one"); return }
        ed.setSelectionRegion(target, 0, target, 0)
        ed.ensureSelectionVisible()
        say(id, ed.text.getLineString(target).trim().take(40).ifEmpty { "Line " + (target + 1) })
    }

    /** One batch edit for a [ParagraphOps.Edit], with its selection applied afterwards. */
    private fun applyParagraphEdit(ed: CodeEditor, e: ParagraphOps.Edit) {
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(e.start, e.end, e.text)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(e.selStart)
        val q = t.indexer.getCharPosition(e.selEnd)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
    }

    /**
     * Edit: Keep Only Lines Containing the Selection - the selected word becomes the filter: every line that does not
     * contain it is removed, in one edit and one undo, through [LineFilter.keep] (a literal case-sensitive substring,
     * not a second regex grammar beside the find bar's). Reading a build log or an export down to the part that matters
     * is the case this serves. No selection is refused, and so is a document where every line already matches or where
     * nothing does - the last would empty the file.
     */
    private fun keepLinesContainingSelection() {
        val ed = editor ?: run { say("edit.filterLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.filterLines", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.filterLines", "Select the text the lines must contain first"); return }
        val needle = ed.text.substring(c.left, c.right).trim()
        if (needle.isEmpty() || needle.contains('\n')) { say("edit.filterLines", "Select one word or phrase to filter by"); return }
        val r = LineFilter.keep(ed.text.toString(), needle)
        if (r == null) { say("edit.filterLines", "No line would be removed (or none contains it)"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(r.start, r.end, r.text)
        } finally {
            t.endBatchEdit()
        }
        ed.setSelectionRegion(0, 0, 0, 0)
        doc.dirty = true
        say("edit.filterLines", "Kept " + r.kept + " line(s), removed " + r.removed)
    }

    /**
     * Edit: Remove Lines Containing the Selection - the other half of Keep Only Lines: the selected word is the filter
     * and every line that contains it goes, through [LineFilter.drop] (the same literal case-sensitive rule and the same
     * refusals, so the two commands cannot drift apart). Dropping the noise from a log - the 200 "INFO" lines around the
     * one stack trace - is the case this serves. One edit, one undo, and the counts are reported.
     */
    private fun dropLinesContainingSelection() {
        val ed = editor ?: run { say("edit.dropLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.dropLines", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.dropLines", "Select the text the lines must contain first"); return }
        val needle = ed.text.substring(c.left, c.right).trim()
        if (needle.isEmpty() || needle.contains('\n')) { say("edit.dropLines", "Select one word or phrase to filter by"); return }
        val r = LineFilter.drop(ed.text.toString(), needle)
        if (r == null) { say("edit.dropLines", "No line would be removed (or none contains it)"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(r.start, r.end, r.text)
        } finally {
            t.endBatchEdit()
        }
        ed.setSelectionRegion(0, 0, 0, 0)
        doc.dirty = true
        say("edit.dropLines", "Removed " + r.removed + " line(s), kept " + r.kept)
    }

    /**
     * Edit: Collapse Runs of Spaces - text pasted out of a PDF, an email or a web page comes double-spaced, and fixing
     * that on a phone is a caret and a delete per run. [SpaceCollapse.collapse] turns every run of two or more spaces
     * inside a line into one, keeps LEADING whitespace exactly (indentation is meaning) and leaves tabs alone (a tab is
     * one character doing the job of several spaces on purpose). The selection when there is one, the whole document
     * otherwise, one edit and one undo; nothing to collapse is refused.
     */
    private fun collapseSpaces() {
        val ed = editor ?: run { say("edit.collapseSpaces", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.collapseSpaces", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val before = ed.text.substring(start, end)
        val after = SpaceCollapse.collapse(before)
        if (after == null) { say("edit.collapseSpaces", "No run of spaces to collapse"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, after)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + after.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.collapseSpaces", "Collapsed " + (before.length - after.length) + " space(s)")
    }

    /**
     * Edit: Trim Blank Lines at the Edges - text pasted out of a terminal, a log or a web page arrives with a blank line
     * above and two below, and on a phone the fix is a caret at each end and a delete per line. [EdgeTrim.trim] drops
     * only the blank EDGES and keeps the interior byte for byte (a blank line between paragraphs is the paragraph
     * break); the selection when there is one, the whole document otherwise, one edit and one undo; nothing to trim is
     * refused.
     */
    private fun trimEdgeBlankLines() {
        val ed = editor ?: run { say("edit.trimEdges", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.trimEdges", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val before = ed.text.substring(start, end)
        val after = EdgeTrim.trim(before)
        if (after == null) { say("edit.trimEdges", "No blank lines at the edges"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, after)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + after.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.trimEdges", "Trimmed " + (before.length - after.length) + " char(s) of blank edges")
    }

    private fun collapseBlankLines() {
        val ed = editor ?: run { say("edit.collapseBlankLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.collapseBlankLines", "No file is open"); return }
        val c = ed.cursor
        val first = if (c.isSelected) minOf(c.leftLine, c.rightLine) else 0
        val last = if (c.isSelected) maxOf(c.leftLine, c.rightLine) else ed.text.lineCount - 1
        val r = BlankLines.collapse(ed.text.toString(), first, last)
        if (r == null) { say("edit.collapseBlankLines", "No run of blank lines to collapse"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(r.start, r.end, r.text)
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        say("edit.collapseBlankLines", "Collapsed " + r.removed + " blank line(s)")
    }

    private fun copyProblemsAsText() {
        val doc = docs.getOrNull(active) ?: run { say("problems.copy", "No file is open"); return }
        val text = ProblemText.format(doc.name, problems)
        if (text == null) { say("problems.copy", "No problems to copy"); return }
        setClipboard(text)
        say("problems.copy", "Copied " + problems.size + " problem(s)")
    }

    private fun numberSelectedLines() {
        val ed = editor ?: run { say("edit.numberLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.numberLines", "No file is open"); return }
        val c = ed.cursor
        val plan = LineNumbers.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))
        if (plan.edits.isEmpty()) { say("edit.numberLines", "No line here to number"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            for (e in plan.edits.asReversed()) t.replace(e.start, e.end, e.text)
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        say("edit.numberLines", "Numbered " + plan.count + " line(s)")
    }

    /**
     * Edit: Number the Selected Lines From... - the same numbering as `Number the Selected Lines`, with the number the
     * FIRST item gets asked for instead of always being 1. That is what continuing a list after a break needs, and what
     * numbering from 0 needs; the two commands share [LineNumbers.plan], so a marker that is already there is replaced
     * rather than doubled and blank lines still consume no number. A non-number is refused before anything is edited,
     * the edits are applied in reverse in one batch edit and one undo, and the count reported is the number of ITEMS.
     */
    private fun numberSelectedLinesFrom() {
        val ed = editor ?: run { say("edit.numberLinesFrom", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.numberLinesFrom", "No file is open"); return }
        val c = ed.cursor
        val first = minOf(c.leftLine, c.rightLine)
        val last = maxOf(c.leftLine, c.rightLine)
        promptInput("start at (a whole number)") { answer ->
            val start = answer.trim().toIntOrNull()
            if (start == null) { say("edit.numberLinesFrom", "Not a number: " + answer.trim()); return@promptInput }
            val plan = LineNumbers.plan(ed.text.toString(), first, last, start)
            if (plan.edits.isEmpty()) { say("edit.numberLinesFrom", "No line here to number"); return@promptInput }
            val t = ed.text
            t.beginBatchEdit()
            try {
                for (e in plan.edits.asReversed()) t.replace(e.start, e.end, e.text)
            } finally {
                t.endBatchEdit()
            }
            doc.dirty = true
            say("edit.numberLinesFrom", "Numbered " + plan.count + " line(s) from " + start)
        }
    }

    /**
     * Markdown: Convert Selection to a List - a column copied out of a spreadsheet, a `SELECT` result or a log is one
     * item per line, and a row of tags is one line with commas in it; both are the same list to a reader and both need
     * `- ` in front of every item. [MdListFromText.of] decides the separator ONCE: more than one line means the lines
     * are the items and a comma inside one is part of that item; a single line is split on commas (or semicolons when
     * there is no comma), which is the tag-row shape. Every item is trimmed, the blank ones are dropped, and a marker
     * the item already carries is replaced rather than doubled, so a second run is the same as the first. The selection
     * is required and is replaced in one batch edit and one undo; nothing to list is refused out loud.
     */
    /**
     * Markdown: Convert Selection to a Table Row - the inverse of `Copy the Table as CSV` and the half a hand-built table
     * needs: a row of values copied out of a spreadsheet arrives as `a,b,c` or tab-separated, and a Markdown table wants
     * `| a | b | c |` with the pipes typed at both ends and between every pair. [MdTableRowFrom.of] decides the delimiter
     * once - a tab when the line has one, a comma otherwise, the same rule the table builder uses - trims the cells,
     * escapes a pipe inside a cell because an unescaped one would split it in two, and refuses a line with fewer than two
     * cells because one cell is a value rather than a row. The selection is required and replaced in one batch edit and
     * one undo.
     */
    private fun markdownTableRowFromSelection() {
        val ed = editor ?: run { say("edit.tableRowFromSelection", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableRowFromSelection", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.tableRowFromSelection", "Select the CSV or TSV line first"); return }
        val start = c.left
        val row = MdTableRowFrom.of(ed.text.subSequence(start, c.right).toString())
        if (row == null) { say("edit.tableRowFromSelection", "Need at least two cells: select a comma- or tab-separated line"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, c.right, row)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + row.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.tableRowFromSelection", "Built a row with " + MdTableRow.cells(row).size + " cell(s)")
    }

    private fun markdownListFromSelection() {
        val ed = editor ?: run { say("markdown.listFromSelection", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.listFromSelection", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("markdown.listFromSelection", "Select the lines or the row to turn into a list"); return }
        val start = c.left
        val out = MdListFromText.of(ed.text.subSequence(start, c.right).toString())
        if (out == null) { say("markdown.listFromSelection", "No items there: the selection has nothing to list"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("markdown.listFromSelection", "Listed " + out.count { it == '\n' }.plus(1) + " item(s)")
    }

    /**
     * Edit: Curly the Selection's Quotes - the other direction from Straighten the Selection's Quotes: code needs `"`,
     * and a note, a README or a commit message that is prose wants `“ ”` and `‘ ’`, which on a phone means holding a key
     * and picking from a popup for every one. [CurlyQuotes.of] alternates per LINE (the first `"` opens, the next closes,
     * the state resets at every newline so an unbalanced quote cannot flip everything after it) and treats a `'` with a
     * letter or digit on both sides as the APOSTROPHE it is, without touching the open/close state - otherwise
     * `don't "quote" me` would come out with its quote marks inverted. Selection or whole document, one batch edit and
     * one undo; nothing to change is refused out loud.
     */
    private fun curlyQuotes() {
        val ed = editor ?: run { say("edit.curlyQuotes", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.curlyQuotes", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = CurlyQuotes.of(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.curlyQuotes", "No straight quotes in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.curlyQuotes", "Curled the quotes")
    }

    /**
     * Edit: Trim the Trailing Punctuation - a column copied out of a spreadsheet, a `SELECT` result or a CSV arrives with
     * a comma or a semicolon at the end of every line, because that is what a delimited file is; pasted into prose, a list
     * of names or a Markdown paragraph every one of those marks is wrong. [TrailingPunct.trim] removes the run of `,`,
     * `;`, `:` and `.` at the end of each line and KEEPS the line's trailing whitespace, which is the line's shape - a
     * command that also ate the spaces would be `Trim Trailing Whitespace`, which already exists and says what it does.
     * A mark between two items is not a trailing mark, so `a, b` is untouched. Selection or whole document, one batch
     * edit and one undo; nothing removed is refused out loud.
     */
    private fun trimTrailingPunctuation() {
        val ed = editor ?: run { say("edit.trimTrailingPunct", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.trimTrailingPunct", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = TrailingPunct.trim(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.trimTrailingPunct", "No trailing punctuation in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.trimTrailingPunct", "Trimmed the trailing punctuation")
    }

    /**
     * Edit: Join Lines with a Separator... - the inverse of Split Selection into Lines, with the separator asked for:
     * turning a column into a CSV row or a list into a `WHERE x IN (...)` list is what this is for, and `Join Lines`
     * (which joins with one space) is the prose case. [JoinText.join] trims the items, drops the blank lines and refuses
     * fewer than two of them; the selection is replaced in one batch edit and one undo, the result stays selected and the
     * count is reported.
     */
    private fun joinLinesWithSeparator() {
        val ed = editor ?: run { say("edit.joinWith", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.joinWith", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.joinWith", "Select the lines to join first"); return }
        promptInput("join with (empty joins with nothing)") { sep ->
            val out = JoinText.join(ed.text.substring(c.left, c.right), sep)
            if (out == null) { say("edit.joinWith", "Select at least two lines to join"); return@promptInput }
            val t = ed.text
            t.beginBatchEdit()
            try {
                t.replace(c.left, c.right, out)
            } finally {
                t.endBatchEdit()
            }
            val p = t.indexer.getCharPosition(c.left)
            val q = t.indexer.getCharPosition(c.left + out.length)
            ed.setSelectionRegion(p.line, p.column, q.line, q.column)
            doc.dirty = true
            say("edit.joinWith", "Joined into one line")
        }
    }

    /**
     * Edit: Join the Selected Lines as a Quoted List... - the column that becomes a `WHERE x IN (...)` or a JavaScript
     * array. `Join Lines with a Separator` puts the commas in and leaves the quotes off, so every value still needs its
     * pair typed by hand. [QuotedList.join] trims one item per non-blank line, drops the blank ones (a trailing newline
     * is how a selection ends, not a value), wraps each in the chosen style's mark and escapes an inner mark the way
     * that style's language does it, so `it's` becomes `'it''s'`. The selection is required, the style is a list with
     * the three marks, the result replaces the selection in one batch edit and one undo, and nothing to quote is
     * refused out loud.
     */
    private fun joinLinesAsQuotedList() {
        val ed = editor ?: run { say("edit.joinQuoted", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.joinQuoted", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.joinQuoted", "Select the lines to quote first"); return }
        val body = ed.text.subSequence(c.left, c.right).toString()
        if (QuotedList.join(body, QuotedList.Style.SINGLE) == null) { say("edit.joinQuoted", "Nothing to quote: the selection has no non-blank line"); return }
        showList(QuotedList.Style.values().map { st -> PRow(st.label) { applyQuotedList(st) } }, "quotes")
    }

    /** Replace the selection with [QuotedList.join]'s answer in [style], in one edit and one undo. */
    private fun applyQuotedList(style: QuotedList.Style) {
        val ed = editor ?: run { say("edit.joinQuoted", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.joinQuoted", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.joinQuoted", "Select the lines to quote first"); return }
        val out = QuotedList.join(ed.text.subSequence(c.left, c.right).toString(), style)
            ?: run { say("edit.joinQuoted", "Nothing to quote: the selection has no non-blank line"); return }
        val start = c.left
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.joinQuoted", "Joined " + out.count { it == ',' }.plus(1) + " item(s) in " + style.label)
    }

    /**
     * Edit: Strip HTML Tags from the Selection - a paragraph copied out of a browser arrives as `<p>Some
     * <b>words</b></p>` and a note wants `Some words`. `Copy Plain Text` strips MARKDOWN; this strips HTML, which is the
     * other half of the same paste problem. [HtmlText.strip] removes a tag whose `>` sits inside a quoted attribute as
     * one tag, takes `<script>`/`<style>` away with their content, turns a block boundary into a newline and decodes the
     * named and numeric entities a page uses. Selection when there is one, the whole document otherwise, one batch edit
     * and one undo; text with no tag and no entity is refused rather than rewritten.
     */
    private fun stripHtmlFromSelection() {
        val ed = editor ?: run { say("edit.stripHtml", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.stripHtml", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = HtmlText.strip(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.stripHtml", "No HTML tags or entities in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.stripHtml", "Stripped the HTML")
    }

    /**
     * Edit: Toggle Trailing Commas on the Selected Lines - a JSON array, a JS object literal or a SQL column list is
     * written one item per line, and the comma is the same keystroke repeated at the end of every line. [TrailingComma]
     * decides per line from the line's own last character: a `,` comes off, anything else gains one inserted BEFORE the
     * trailing whitespace, and a line ending in `{`, `[`, `(` or `:` is left alone in the adding direction because it
     * opens something rather than carrying an item. Blank lines are untouched, the selection is the scope when there is
     * one and the whole document otherwise, one batch edit and one undo; nothing to change is refused out loud.
     */
    private fun toggleTrailingCommas() {
        val ed = editor ?: run { say("edit.toggleTrailingComma", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.toggleTrailingComma", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = TrailingComma.toggle(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.toggleTrailingComma", "Nothing to change: every line already carries what it should"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.toggleTrailingComma", "Toggled the trailing commas")
    }

    /**
     * Edit: Wrap the Selection in Brackets... - the missing half of Unwrap Surrounding Brackets or Quotes. Typing an
     * opener around a selection does wrap it, but on a phone the opener is on the symbol layer, the selection has to
     * survive the tap, and the closer still has to be typed. The four pairs are a list, each row says `(remove)` when
     * the selection already carries THAT pair, and a different pair nests instead of removing - `(a)` with `[]` chosen
     * becomes `[(a)]`, which is what naming a pair means. The selection is checked before the list is shown, and the
     * apply is one batch edit and one undo with the result left selected.
     */
    private fun wrapSelectionInBrackets() {
        val ed = editor ?: run { say("edit.wrapBrackets", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.wrapBrackets", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.wrapBrackets", "Select the text to wrap first"); return }
        val body = ed.text.subSequence(c.left, c.right).toString()
        if (body.isBlank()) { say("edit.wrapBrackets", "Select the text to wrap first"); return }
        showList(BracketWrap.Pair.values().map { p ->
            PRow(if (BracketWrap.isWrapped(body, p)) p.label + "  (remove)" else p.label) { applyBracketWrap(p) }
        }, "brackets")
    }

    /** Put [pair] around the selection, or take that same pair off when it is already there. */
    private fun applyBracketWrap(pair: BracketWrap.Pair) {
        val ed = editor ?: run { say("edit.wrapBrackets", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.wrapBrackets", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.wrapBrackets", "Select the text to wrap first"); return }
        val start = c.left
        val body = ed.text.subSequence(start, c.right).toString()
        val out = BracketWrap.toggle(body, pair) ?: run { say("edit.wrapBrackets", "Select the text to wrap first"); return }
        val removing = BracketWrap.isWrapped(body, pair)
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.wrapBrackets", if (removing) "Removed the " + pair.label else "Wrapped in " + pair.label)
    }

    /**
     * Edit: Insert a Table Row Below - adding a row to a Markdown table by hand means counting the pipes, typing the
     * same number of them and padding each cell so the columns still line up; one pipe short silently joins two cells,
     * and the wrong widths make the source ragged even though it renders. [MdTableRow.blankRow] answers the caret's line
     * with its text taken out: the same number of cells, the outer pipes only if they were there, and each cell as wide
     * as the cell above it. The row is inserted after the caret's line in one batch edit and one undo, with the caret
     * put in the first cell so the reader can type the value; a line with no pipe is refused out loud.
     */
    /**
     * Edit: Insert a Table Row Above - the same empty row `Insert a Table Row Below` builds, put BEFORE the caret's line.
     * A header row is the case: a table pasted without one gains it at the top, and "below" cannot reach the top row
     * without the reader moving the caret past it first. [MdTableRow.blankRow] is the row in both commands, so the two
     * can never disagree about the shape a table gains; a line with no pipe is refused out loud.
     */
    private fun insertTableRowAbove() {
        val ed = editor ?: run { say("edit.tableRowAbove", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableRowAbove", "No file is open"); return }
        val c = ed.cursor
        val line = c.leftLine
        val t = ed.text
        val text = t.getLineString(line)
        val row = MdTableRow.blankRow(text)
        if (row == null) { say("edit.tableRowAbove", "This line is not a table row: it has no pipe"); return }
        t.beginBatchEdit()
        try {
            t.insert(line, 0, row + "\n")
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(t.getCharIndex(line, 0))
        val q = t.indexer.getCharPosition(t.getCharIndex(line, row.length))
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.tableRowAbove", "Inserted a row with " + MdTableRow.cells(row).size + " cell(s) above")
    }

    private fun insertTableRowBelow() {
        val ed = editor ?: run { say("edit.tableRowBelow", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableRowBelow", "No file is open"); return }
        val c = ed.cursor
        val line = c.leftLine
        val t = ed.text
        val text = t.getLineString(line)
        val row = MdTableRow.blankRow(text)
        if (row == null) { say("edit.tableRowBelow", "This line is not a table row: it has no pipe"); return }
        val at = t.getCharIndex(line, text.length)
        t.beginBatchEdit()
        try {
            t.insert(line, text.length, "\n" + row)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(at + 1)
        val q = t.indexer.getCharPosition(at + 1 + row.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.tableRowBelow", "Inserted a row with " + MdTableRow.cells(row).size + " cell(s)")
    }

    /**
     * Edit: Insert a Table Column to the Right - the column sibling of Insert a Table Row Below, and the harder one: a
     * row copies its own shape, a column has to reach every row of the block, give the separator row DASHES rather than
     * spaces (a space there stops being a separator and the table stops rendering) and keep each new cell as wide as the
     * column it joins. The block is the run of pipe-carrying lines around the caret, the index is the caret's own cell
     * counted from the unescaped pipes before it, and the whole block is replaced in one batch edit and one undo with
     * the caret left in the new cell of the caret's row. A line that is not a table row is refused out loud.
     */
    /**
     * Edit: Insert a Table Column to the Left - the mirror of the "to the Right" command, and the one a reader wants when
     * the new column is a leading index or a checkbox: the new cell goes BEFORE the cell the caret is in, which is what
     * [MdTableColumn.insert] does with the caret's own index. Both commands share that function and the block walk, so the
     * only difference between them is the index - and the test asserts the two indices are one apart, because two handlers
     * that passed the same index would mean one of the names is lying.
     */
    private fun insertTableColumnLeft() {
        val ed = editor ?: run { say("edit.tableColumnLeft", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableColumnLeft", "No file is open"); return }
        val c = ed.cursor
        val t = ed.text
        val caretLine = c.leftLine
        if (!t.getLineString(caretLine).contains('|')) { say("edit.tableColumnLeft", "This line is not a table row: it has no pipe"); return }
        var first = caretLine
        while (first > 0 && t.getLineString(first - 1).contains('|')) first--
        var last = caretLine
        while (last + 1 < t.lineCount && t.getLineString(last + 1).contains('|')) last++
        val tableBlock = (first..last).map { t.getLineString(it) }
        val caretText = t.getLineString(caretLine)
        val caretCol = c.leftColumn.coerceIn(0, caretText.length)
        var index = 0
        var escaped = false
        for (k in 0 until caretCol) {
            val ch = caretText[k]
            if (escaped) { escaped = false; continue }
            if (ch == '\\') { escaped = true; continue }
            if (ch == '|') index++
        }
        if (caretText.trimStart().startsWith("|")) index--
        val out = MdTableColumn.insert(tableBlock, index.coerceAtLeast(0))
        if (out == null) { say("edit.tableColumnLeft", "This line is not a table row: it has no pipe"); return }
        val start = t.getCharIndex(first, 0)
        val end = t.getCharIndex(last, t.getLineString(last).length)
        t.beginBatchEdit()
        try {
            t.replace(start, end, out.joinToString("\n"))
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out[caretLine - first].length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.tableColumnLeft", "Inserted a column in " + out.size + " row(s)")
    }

    private fun insertTableColumnRight() {
        val ed = editor ?: run { say("edit.tableColumnRight", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableColumnRight", "No file is open"); return }
        val c = ed.cursor
        val t = ed.text
        val caretLine = c.leftLine
        if (!t.getLineString(caretLine).contains('|')) { say("edit.tableColumnRight", "This line is not a table row: it has no pipe"); return }
        var first = caretLine
        while (first > 0 && t.getLineString(first - 1).contains('|')) first--
        var last = caretLine
        while (last + 1 < t.lineCount && t.getLineString(last + 1).contains('|')) last++
        val tableBlock = (first..last).map { t.getLineString(it) }
        val caretText = t.getLineString(caretLine)
        val caretCol = c.leftColumn.coerceIn(0, caretText.length)
        var index = 0
        var escaped = false
        for (k in 0 until caretCol) {
            val ch = caretText[k]
            if (escaped) { escaped = false; continue }
            if (ch == '\\') { escaped = true; continue }
            if (ch == '|') index++
        }
        // The caret past the last pipe is past the last cell: the new column goes at the end.
        if (caretText.trimStart().startsWith("|")) index--
        // TO THE RIGHT OF THE CARET'S CELL, WHICH IS ONE PAST IT. `insert` puts the new cell AT the index it is given and
        // pushes what was there to the right, so passing the caret's own index would put the column to the LEFT of the
        // cell the reader is standing in - the opposite of what the command's name says. Found while adding the "above"
        // row command and reading the two column commands side by side.
        val out = MdTableColumn.insert(tableBlock, (index + 1).coerceAtLeast(0))
        if (out == null) { say("edit.tableColumnRight", "This line is not a table row: it has no pipe"); return }
        val start = t.getCharIndex(first, 0)
        val end = t.getCharIndex(last, t.getLineString(last).length)
        val joined = out.joinToString("\n")
        t.beginBatchEdit()
        try {
            t.replace(start, end, joined)
        } finally {
            t.endBatchEdit()
        }
        val rowOffset = out.take(caretLine - first).sumOf { it.length + 1 }
        val p = t.indexer.getCharPosition(start + rowOffset)
        val q = t.indexer.getCharPosition(start + rowOffset + out[caretLine - first].length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.tableColumnRight", "Inserted a column in " + out.size + " row(s)")
    }

    /**
     * Edit: Transform to Sentence Case - the case the palette was missing: `Capitalize Each Word` gives `The Quick
     * Brown Fox`, and a title, a commit subject or a paragraph pasted in caps wants `The quick brown fox`.
     * [SentenceCase.of] lower-cases everything and capitalises the first letter of each sentence, where a sentence
     * starts at the text, after `.`/`!`/`?` and after a newline; the whitespace and punctuation are untouched. It does
     * not guess at abbreviations (`e.g. this` becomes `E.g. This`) and says so in its own documentation, because a
     * dictionary would be wrong in every language but the one it was written for. Selection or whole document, one
     * batch edit and one undo; text already in sentence case is refused out loud.
     */
    private fun transformSentenceCase() {
        val ed = editor ?: run { say("edit.toSentence", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.toSentence", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = SentenceCase.of(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.toSentence", "Nothing to change: the text is already in sentence case"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.toSentence", "Transformed to sentence case")
    }

    /**
     * Edit: Remove the Duplicate Words - a row of flags, a list of tags, an `import` line or a `WHERE x IN (...)` list
     * grows a duplicate sooner or later, and in a long line on a phone it is invisible. `Remove Duplicate Lines` handles
     * whole lines; this handles the words inside one. [DuplicateWords.remove] keeps the first occurrence with its
     * separator, drops a repeated word TOGETHER with the separator that follows it so no comma dangles, keeps the
     * suffix, and compares case-insensitively with the first spelling winning - the same rule `Remove Duplicate Lines`
     * uses. Selection when there is one, the whole document otherwise, one batch edit and one undo; nothing dropped is
     * refused out loud.
     */
    private fun removeDuplicateWords() {
        val ed = editor ?: run { say("edit.dedupeWords", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.dedupeWords", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = DuplicateWords.remove(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.dedupeWords", "No duplicate words in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.dedupeWords", "Removed the duplicate words")
    }

    /**
     * Edit: Delete the Table Row at the Caret - deleting a row by hand means selecting the whole line INCLUDING its
     * newline; miss the newline and a blank line is left, take one character too many and the row above loses its last
     * cell. [MdTableRowDelete.reason] refuses a line with no pipe (that is `Delete Line`'s job, and doing it from a
     * table command would be a surprise) and refuses the separator row, because that row is what makes the block a
     * table. [MdTableRowDelete.range] takes the row and ONE newline, the following one in the middle of the block and
     * the preceding one for the last row. One batch edit and one undo.
     */
    private fun deleteTableRowAtCaret() {
        val ed = editor ?: run { say("edit.tableRowDelete", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableRowDelete", "No file is open"); return }
        val t = ed.text
        val line = ed.cursor.leftLine
        val text = t.getLineString(line)
        val why = MdTableRowDelete.reason(text)
        if (why != null) { say("edit.tableRowDelete", "Cannot delete: " + why); return }
        val range = MdTableRowDelete.range(t.toString(), line)
        if (range == null) { say("edit.tableRowDelete", "Cannot delete: this line is not there"); return }
        t.beginBatchEdit()
        try {
            t.replace(range.first, range.second, "")
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(range.first.coerceIn(0, t.length))
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        doc.dirty = true
        say("edit.tableRowDelete", "Deleted the table row")
    }

    /**
     * Edit: Delete the Table Column at the Caret - the column sibling of Delete the Table Row, and the edit that cannot
     * be done one line at a time: a column is a cell in every row, and removing it by hand means finding the same cell
     * in each row without disturbing the pipes around it. The block is the run of pipe-carrying lines around the caret,
     * the index is the caret's own cell, and [MdTableColumnDelete.reason] refuses the LAST column with its reason (a
     * table with no columns is not a table) and a block with no pipe. A short row is left alone rather than padded, and
     * the whole block is replaced in one batch edit and one undo.
     */
    /**
     * Edit: Align the Table's Columns - Markdown does not care whether the pipes line up, so the source drifts the moment
     * a row is added by hand, and the drift is invisible in the preview and obvious the moment a reader opens the file.
     * [MdTableAlign.align] pads every cell to the widest cell in its column (floor of three, so a separator can exist),
     * keeps the separator row's alignment colons, and pads a short row out to the column count because rows that disagree
     * about how many cells they have are the one thing that does break the render. The block around the caret is the
     * scope, replaced in one batch edit and one undo; a table that is already aligned is refused out loud.
     */
    private fun alignTable() {
        val ed = editor ?: run { say("edit.alignTable", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.alignTable", "No file is open"); return }
        val t = ed.text
        val caretLine = ed.cursor.leftLine
        if (!t.getLineString(caretLine).contains('|')) { say("edit.alignTable", "This line is not a table row: it has no pipe"); return }
        var first = caretLine
        while (first > 0 && t.getLineString(first - 1).contains('|')) first--
        var last = caretLine
        while (last + 1 < t.lineCount && t.getLineString(last + 1).contains('|')) last++
        val tableBlock = (first..last).map { t.getLineString(it) }
        val out = MdTableAlign.align(tableBlock)
        if (out == null) { say("edit.alignTable", "Nothing to align: the table is already aligned"); return }
        val start = t.getCharIndex(first, 0)
        val end = t.getCharIndex(last, t.getLineString(last).length)
        t.beginBatchEdit()
        try {
            t.replace(start, end, out.joinToString("\n"))
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        doc.dirty = true
        say("edit.alignTable", "Aligned " + out.size + " row(s)")
    }

    private fun deleteTableColumnAtCaret() {
        val ed = editor ?: run { say("edit.tableColumnDelete", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.tableColumnDelete", "No file is open"); return }
        val c = ed.cursor
        val t = ed.text
        val caretLine = c.leftLine
        if (!t.getLineString(caretLine).contains('|')) { say("edit.tableColumnDelete", "Cannot delete: this line is not a table row"); return }
        var first = caretLine
        while (first > 0 && t.getLineString(first - 1).contains('|')) first--
        var last = caretLine
        while (last + 1 < t.lineCount && t.getLineString(last + 1).contains('|')) last++
        val tableBlock = (first..last).map { t.getLineString(it) }
        val why = MdTableColumnDelete.reason(tableBlock)
        if (why != null) { say("edit.tableColumnDelete", "Cannot delete: " + why); return }
        val caretText = t.getLineString(caretLine)
        val caretCol = c.leftColumn.coerceIn(0, caretText.length)
        var index = 0
        var escaped = false
        for (k in 0 until caretCol) {
            val ch = caretText[k]
            if (escaped) { escaped = false; continue }
            if (ch == '\\') { escaped = true; continue }
            if (ch == '|') index++
        }
        if (caretText.trimStart().startsWith("|")) index--
        val out = MdTableColumnDelete.remove(tableBlock, index.coerceAtLeast(0))
        if (out == null) { say("edit.tableColumnDelete", "Cannot delete: no row here has a cell at this column"); return }
        val start = t.getCharIndex(first, 0)
        val end = t.getCharIndex(last, t.getLineString(last).length)
        t.beginBatchEdit()
        try {
            t.replace(start, end, out.joinToString("\n"))
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        doc.dirty = true
        say("edit.tableColumnDelete", "Deleted the column in " + out.size + " row(s)")
    }

    /**
     * Edit: Straighten the Selection's Quotes - a paragraph copied out of a word processor, a PDF or a chat client
     * arrives with `“smart”` and `‘single’` quotes. They render like `"` and `'` and they are not those characters: a
     * JSON string closed with `”` is invalid, a shell command quoted with `“` passes the marks as text, and a Python
     * literal with `’` is a syntax error. [SmartQuotes.straighten] maps the four double forms and the four single forms
     * - including the apostrophe a word processor writes for a typed `'` - and leaves guillemets, primes and dashes
     * alone, because those are not the same marks and turning them over would be doing something the command did not
     * say. Selection or whole document, one batch edit and one undo; nothing to straighten is refused out loud.
     */
    private fun straightenQuotes() {
        val ed = editor ?: run { say("edit.straightQuotes", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.straightQuotes", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = SmartQuotes.straighten(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.straightQuotes", "No typographic quotes in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.straightQuotes", "Straightened the quotes")
    }

    /**
     * Edit: Remove Invisible Characters - text pasted out of a web page, a chat client, a PDF or a spreadsheet can carry
     * characters that render as nothing and are not nothing: a zero-width space inside an identifier stops it being that
     * identifier, a word joiner stops a line breaking where the reader expects, a soft hyphen appears only when the line
     * wraps, and a byte-order mark turns `"id"` into a different key. [InvisibleChars.strip] removes the six that do
     * this (ZWSP, ZWNJ, ZWJ, word joiner, BOM, soft hyphen) and leaves ordinary spaces alone, because a space is visible
     * and often meaningful. The count is reported, since the reader cannot see what changed. Selection or whole
     * document, one batch edit and one undo; nothing removed is refused out loud.
     */
    private fun stripInvisibleChars() {
        val ed = editor ?: run { say("edit.stripInvisible", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.stripInvisible", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val body = ed.text.subSequence(start, end).toString()
        val out = InvisibleChars.strip(body)
        if (out == null) { say("edit.stripInvisible", "No invisible characters in the selection"); return }
        val removed = InvisibleChars.count(body)
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.stripInvisible", "Removed " + removed + " invisible character(s)")
    }

    /**
     * Edit: Straighten the Selection's Dashes - the same problem as the quotes, one character class over: a dash pasted
     * out of a word processor, a PDF or a web page is an en dash, an em dash, a minus sign or a non-breaking hyphen, and
     * every one of them renders as a line the reader reads as a hyphen. `--flag` typed with an en dash is not a flag,
     * `2020–2024` pasted into a CSV is not a range a script can split, and `x − 1` is not an expression a compiler
     * accepts. [DashText.toHyphens] maps the ten forms to `-`, leaves the ASCII hyphen alone because it is already the
     * answer, and does not touch the ellipsis because that is not a dash. Selection or whole document, one batch edit
     * and one undo; nothing to straighten is refused out loud.
     */
    /**
     * Edit: Fold Fullwidth Characters - a reader typing on a CJK keyboard with the input method in fullwidth mode
     * produces `，`, `：`, `（`, `）` and fullwidth letters that render almost like the ASCII they stand for and are not
     * those characters: a compiler rejects them, a shell passes them as text, and a search for `foo,` does not find
     * `foo，`. The same paste can carry the IDEOGRAPHIC SPACE, which looks like a space and is not one. [Fullwidth.fold]
     * applies the Unicode rule - U+FF01..U+FF5E are the fullwidth forms of U+0021..U+007E, so each folds by subtracting
     * 0xFEE0, and U+3000 folds to a space - and touches nothing else, because a CJK ideograph is not a fullwidth Latin
     * character. Selection or whole document, one batch edit and one undo; nothing to fold is refused out loud.
     */
    /**
     * Edit: Remove the List Markers - the inverse of `Convert Selection to a List`, and the paste that needs it: a list
     * copied out of a note arrives as `- one` or `1. one`, and pasted into prose, a table cell or a commit message the
     * markers are noise, which on a phone is a caret at the start of each line and two deletes. [ListStrip.strip] takes
     * the bullet or number off and KEEPS the indentation, so a nested list loses its bullets and keeps its structure; a
     * line with no marker is left exactly as it is, because a paragraph inside a list is common and stripping it would be
     * inventing an edit. Selection or whole document, one batch edit and one undo; nothing stripped is refused out loud.
     */
    /**
     * Edit: Sort the Selected Lines by Their Last Word - `Sort Lines Ascending` orders by the whole line, which for a list
     * of names gives the order of the FIRST names; the last word is what identifies an entry in the two shapes that
     * matter, a person's surname and the value of a `key=value` line. [LastWordSort.sort] compares that word
     * case-insensitively with the whole line as the tiebreak - the same two-level rule the other sorts use - and keeps
     * BLANK LINES at the end of the block, because they are the separators between items rather than items. The block is
     * replaced in one batch edit and one undo; fewer than two non-blank lines, or a block already in order, is refused.
     */
    /**
     * Edit: Sort the Selected Lines by a Column... - a pasted TSV or CSV block is a table, and `Sort Lines Ascending` sorts
     * the raw text: for `2, b` / `10, a` that is the wrong order twice over, the number as text and the whole line rather
     * than a field. [ColumnSort.sort] takes a ONE-BASED column (how a reader counts, and how a spreadsheet labels), gives a
     * short row an EMPTY key rather than dropping it, keeps blank lines at the end, and splits with [CsvRow] so a quoted
     * cell keeps its delimiter. The column is asked for and a value that is not a whole number is refused before anything
     * is edited; the block is replaced in one batch edit and one undo.
     */
    /**
     * Edit: Copy the Column... - a pasted TSV or CSV block is a table, and taking its second column out (a list of ids, of
     * names, of values to paste into a query) means opening a spreadsheet and deleting the other columns. [ColumnPick.of]
     * takes a ONE-BASED column, the same rule the column sort uses; a line with fewer cells contributes an EMPTY line
     * rather than being skipped, because skipping would silently change the number of values and break the correspondence
     * with the rows the reader is looking at; the delimiter is the block's own and the fields are split by [CsvRow], so a
     * quoted cell keeps its delimiter. The selection is the block, the column is asked for, and a value that is not a
     * whole number is refused before anything is copied.
     */
    /**
     * Edit: Filter the Selected Lines by a Column... - `Keep Only Lines Containing the Selection` matches the whole LINE, so
     * filtering a pasted table by its second column also keeps every row whose other columns happen to contain the text.
     * This is the same filter with the column named: [ColumnFilter.keep] takes a ONE-BASED column, matches case-insensitively
     * as a CONTAINS (a column of `Apple`, `apple pie` and `pineapple` is one the reader filtering for `apple` wants all
     * three of), drops blank lines because they are spacing rather than rows, and uses the block's own delimiter through
     * [CsvRow] so a quoted cell keeps its delimiter. Nothing kept, or everything kept, is refused rather than replacing
     * the block with itself or with nothing; the block is replaced in one batch edit and one undo.
     */
    /**
     * Edit: Remove Duplicate Rows by a Column... - `Remove Duplicate Lines` compares whole lines, so two rows that share an
     * id but differ in any other column both survive, which is exactly the duplicate a reader of an export is looking for.
     * [ColumnDedupe.keep] takes a ONE-BASED column, keeps the FIRST row for each key, compares the key case-insensitively
     * (the same rule the line dedupe uses), gives a row with no cell at that column an EMPTY key so the second such row is
     * a duplicate of the first, keeps blank lines at the end, and uses the block's own delimiter through [CsvRow]. Nothing
     * dropped is refused; the block is replaced in one batch edit and one undo.
     */
    /**
     * Edit: Add a Row Number Column - a pasted export has no row numbers and a reader comparing two of them ("row 12 is the
     * one that broke") has to count. `Number the Selected Lines` writes `1. ` as a LIST MARKER, which is not the same thing:
     * a table's index is a CELL separated by the block's own delimiter, so the row keeps its own fields and gains one.
     * [RowNumbers.prefix] numbers the ROWS, so a blank line does not consume a number (spacing, not a row), and starts at
     * the value asked for so a block that continues a longer one keeps counting. The block is replaced in one batch edit
     * and one undo; no rows is refused.
     */
    /**
     * Edit: Renumber the Rows... - `Add a Row Number Column` adds, so running it twice gives two index columns; a reader who
     * wants the index to be RIGHT - after deleting rows, or after pasting a block that came with stale numbers - wants the
     * column REPLACED. [RowNumbers.renumber] replaces a leading number cell and gives one to a row that has none, so a block
     * where only some rows were numbered comes out uniformly numbered. The start value is asked for; one batch edit and one
     * undo; an empty block is refused.
     */
    private fun renumberRows() {
        val ed = editor ?: run { say("edit.renumberRows", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.renumberRows", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        promptInput("renumber from (a whole number)") { answer ->
            val start = answer.trim().toIntOrNull()
            if (start == null) { say("edit.renumberRows", "Use a whole number"); return@promptInput }
            val out = RowNumbers.renumber(lines, start, ColumnSort.delimiterOf(lines))
            if (out == null) { say("edit.renumberRows", "Nothing to number: the block has no rows"); return@promptInput }
            val startAt = t.getCharIndex(first, 0)
            val end = t.getCharIndex(last, t.getLineString(last).length)
            t.beginBatchEdit()
            try {
                t.replace(startAt, end, out.joinToString("\n"))
            } finally {
                t.endBatchEdit()
            }
            doc.dirty = true
            say("edit.renumberRows", "Renumbered " + out.count { it.isNotBlank() } + " row(s)")
        }
    }

    private fun addRowNumberColumn() {
        val ed = editor ?: run { say("edit.rowNumberColumn", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.rowNumberColumn", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        promptInput("start numbering at (a whole number)") { answer ->
            val start = answer.trim().toIntOrNull()
            if (start == null) { say("edit.rowNumberColumn", "Use a whole number"); return@promptInput }
            val out = RowNumbers.prefix(lines, start, ColumnSort.delimiterOf(lines))
            if (out == null) { say("edit.rowNumberColumn", "Nothing to number: the block has no rows"); return@promptInput }
            val startAt = t.getCharIndex(first, 0)
            val end = t.getCharIndex(last, t.getLineString(last).length)
            t.beginBatchEdit()
            try {
                t.replace(startAt, end, out.joinToString("\n"))
            } finally {
                t.endBatchEdit()
            }
            doc.dirty = true
            say("edit.rowNumberColumn", "Numbered " + out.count { it.isNotBlank() } + " row(s)")
        }
    }

    private fun dedupeRowsByColumn() {
        val ed = editor ?: run { say("edit.dedupeByColumn", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.dedupeByColumn", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        promptInput("dedupe by column (1 is the first)") { answer ->
            val column = answer.trim().toIntOrNull()
            if (column == null || column < 1) { say("edit.dedupeByColumn", "Use a whole number, 1 or more"); return@promptInput }
            val kept = ColumnDedupe.keep(lines, column, ColumnSort.delimiterOf(lines))
            if (kept == null) { say("edit.dedupeByColumn", "Nothing to remove: no duplicate in that column, or the block is too short"); return@promptInput }
            val start = t.getCharIndex(first, 0)
            val end = t.getCharIndex(last, t.getLineString(last).length)
            t.beginBatchEdit()
            try {
                t.replace(start, end, kept.joinToString("\n"))
            } finally {
                t.endBatchEdit()
            }
            doc.dirty = true
            say("edit.dedupeByColumn", "Kept " + kept.count { it.isNotBlank() } + " of " + lines.count { it.isNotBlank() } + " row(s)")
        }
    }

    private fun filterLinesByColumn() {
        val ed = editor ?: run { say("edit.filterByColumn", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.filterByColumn", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        promptInput("filter by column (1 is the first)") { colAnswer ->
            val column = colAnswer.trim().toIntOrNull()
            if (column == null || column < 1) { say("edit.filterByColumn", "Use a whole number, 1 or more"); return@promptInput }
            promptInput("keep lines whose column " + column + " contains") { needle ->
                val kept = ColumnFilter.keep(lines, column, needle, ColumnSort.delimiterOf(lines))
                if (kept == null) { say("edit.filterByColumn", "Nothing to filter: no match, every line matched, or the block is too short"); return@promptInput }
                val start = t.getCharIndex(first, 0)
                val end = t.getCharIndex(last, t.getLineString(last).length)
                t.beginBatchEdit()
                try {
                    t.replace(start, end, kept.joinToString("\n"))
                } finally {
                    t.endBatchEdit()
                }
                doc.dirty = true
                say("edit.filterByColumn", "Kept " + kept.size + " of " + lines.count { it.isNotBlank() } + " line(s)")
            }
        }
    }

    private fun copyColumn() {
        val ed = editor ?: run { say("edit.copyColumn", "No editor to read"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.copyColumn", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val text = if (selected) ed.text.subSequence(c.left, c.right).toString() else doc.content.toString()
        val lines = text.split("\n")
        promptInput("copy column (1 is the first)") { answer ->
            val column = answer.trim().toIntOrNull()
            if (column == null || column < 1) { say("edit.copyColumn", "Use a whole number, 1 or more"); return@promptInput }
            val out = ColumnPick.of(text, column, ColumnSort.delimiterOf(lines))
            if (out == null) { say("edit.copyColumn", "Nothing to copy: the block has no rows"); return@promptInput }
            setClipboard(out)
            say("edit.copyColumn", "Copied column " + column + ": " + out.count { it == '\n' }.plus(1) + " value(s)")
        }
    }

    private fun sortLinesByColumn() {
        val ed = editor ?: run { say("edit.sortByColumn", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.sortByColumn", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        promptInput("sort by column (1 is the first)") { answer ->
            val column = answer.trim().toIntOrNull()
            if (column == null || column < 1) { say("edit.sortByColumn", "Use a whole number, 1 or more"); return@promptInput }
            val sorted = ColumnSort.sort(lines, column, ColumnSort.delimiterOf(lines))
            if (sorted == null) { say("edit.sortByColumn", "Nothing to sort: fewer than two lines, or already in order"); return@promptInput }
            val start = t.getCharIndex(first, 0)
            val end = t.getCharIndex(last, t.getLineString(last).length)
            t.beginBatchEdit()
            try {
                t.replace(start, end, sorted.joinToString("\n"))
            } finally {
                t.endBatchEdit()
            }
            doc.dirty = true
            say("edit.sortByColumn", "Sorted " + sorted.count { it.isNotBlank() } + " line(s) by column " + column)
        }
    }

    /**
     * Edit: Shuffle the Selected Lines - the one order the sorts cannot give: a reader building a quiz, picking a sample or
     * breaking up an alphabetical list that is too obviously alphabetical wants the order the list does NOT have.
     * [ShuffleLines.shuffle] is Fisher-Yates with a SEED, which is what makes it testable (the multiset is preserved, the
     * same seed gives the same order, different seeds usually differ) and blank lines stay at the end because they separate
     * items rather than being items. The block is replaced in one batch edit and one undo; fewer than two lines, or a
     * shuffle that reproduces the input, is refused.
     */
    private fun shuffleSelectedLines() {
        val ed = editor ?: run { say("edit.shuffleLines", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.shuffleLines", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        val shuffled = ShuffleLines.shuffle(lines, System.nanoTime().toInt())
        if (shuffled == null) { say("edit.shuffleLines", "Nothing to shuffle: fewer than two lines"); return }
        val start = t.getCharIndex(first, 0)
        val end = t.getCharIndex(last, t.getLineString(last).length)
        t.beginBatchEdit()
        try {
            t.replace(start, end, shuffled.joinToString("\n"))
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        say("edit.shuffleLines", "Shuffled " + shuffled.count { it.isNotBlank() } + " line(s)")
    }

    private fun sortLinesByLastWord() {
        val ed = editor ?: run { say("edit.sortByLastWord", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.sortByLastWord", "No file is open"); return }
        val t = ed.text
        val c = ed.cursor
        var first = minOf(c.leftLine, c.rightLine)
        var last = maxOf(c.leftLine, c.rightLine)
        if (!c.isSelected) { first = 0; last = t.lineCount - 1 }
        if (last > first && t.getLineString(last).isEmpty()) last--
        val lines = (first..last).map { t.getLineString(it) }
        val sorted = LastWordSort.sort(lines)
        if (sorted == null) { say("edit.sortByLastWord", "Nothing to sort: fewer than two lines, or already in order"); return }
        val start = t.getCharIndex(first, 0)
        val end = t.getCharIndex(last, t.getLineString(last).length)
        t.beginBatchEdit()
        try {
            t.replace(start, end, sorted.joinToString("\n"))
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        say("edit.sortByLastWord", "Sorted " + sorted.count { it.isNotBlank() } + " line(s) by their last word")
    }

    /**
     * Edit: Strip the Selection's Emphasis - the inverse of the emphasis toggles and the paste that needs it: text copied
     * out of a note arrives as `**bold**`, `_italic_`, `~~struck~~` and a backticked `code`, and pasted into a chat
     * message, a commit subject or a plain-text field the markers are noise. [EmphasisStrip.of] removes PAIRS only - a
     * lone `*`, an unclosed `**` and a backtick with no partner are left exactly as they are, because guessing at half a
     * pair is how a stripper deletes text the reader wanted - and treats `*` and `_` as delimiters only by their
     * neighbours, so `snake_case_name` and `2*3*4` survive. Selection or whole document, one batch edit and one undo;
     * nothing removed is refused out loud.
     */
    private fun stripEmphasis() {
        val ed = editor ?: run { say("edit.stripEmphasis", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.stripEmphasis", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = EmphasisStrip.of(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.stripEmphasis", "No emphasis markers in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.stripEmphasis", "Stripped the emphasis")
    }

    private fun stripListMarkers() {
        val ed = editor ?: run { say("edit.stripListMarkers", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.stripListMarkers", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = ListStrip.strip(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.stripListMarkers", "No list markers in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.stripListMarkers", "Removed the list markers")
    }

    private fun foldFullwidth() {
        val ed = editor ?: run { say("edit.foldFullwidth", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.foldFullwidth", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = Fullwidth.fold(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.foldFullwidth", "No fullwidth characters in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.foldFullwidth", "Folded the fullwidth characters")
    }

    private fun straightenDashes() {
        val ed = editor ?: run { say("edit.straightDashes", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.straightDashes", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = DashText.toHyphens(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.straightDashes", "No typographic dashes in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.straightDashes", "Straightened the dashes")
    }

    /**
     * Edit: Reverse the Order of the Selected Words - `a, b` from `b, a` looks like a one-character edit and is not: the
     * commas stay between the words, so the reader moves the words and leaves the punctuation, which on a phone is two
     * selections and two pastes per pair. [ReverseWords.reverse] reads the text as prefix · word · separator · … ·
     * suffix, reverses the WORDS and puts the separators back into the slots between them - the same positional rule
     * `Sort the Selected Words` and `Remove the Duplicate Words` use - so `a, b, c` becomes `c, b, a` and `a  b` keeps
     * its two spaces. Selection or whole document, one batch edit and one undo; fewer than two words, or a list that
     * reads the same backwards, is refused out loud.
     */
    private fun reverseSelectedWords() {
        val ed = editor ?: run { say("edit.reverseWords", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.reverseWords", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = ReverseWords.reverse(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.reverseWords", "Nothing to reverse: fewer than two words, or the same backwards"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.reverseWords", "Reversed the words")
    }

    /**
     * Edit: Trim the Selection's Edges - `Trim Trailing Whitespace` cleans the ends of LINES and `Trim Blank Lines at the
     * Edges` (`EdgeTrim`) drops whole blank lines from a block; neither takes the spaces off the two ends of a SELECTION,
     * which is the shape a reader is in constantly: a value selected with a sloppy drag on a phone arrives with a space in
     * front or a newline behind, and pasting it into a JSON string, a shell command or a search box carries the space
     * along. [SelectionTrim.trim] removes only the characters at the two ends - interior indentation, double spaces and
     * blank lines stay exactly as they are - and answers null for a selection that is all whitespace (nothing left to
     * keep) or already trimmed. It is deliberately NOT the same command as `EdgeTrim`: that one keeps the remaining
     * lines byte for byte, this one trims the ends, and a block whose first line is indented gets two different answers.
     * One batch edit and one undo.
     */
    private fun trimSelectionEdges() {
        val ed = editor ?: run { say("edit.trimSelectionEdges", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.trimSelectionEdges", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.trimSelectionEdges", "Select the text to trim first"); return }
        val start = c.left
        val out = SelectionTrim.trim(ed.text.subSequence(start, c.right).toString())
        if (out == null) { say("edit.trimSelectionEdges", "Nothing to trim: the selection is already trimmed or all whitespace"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.trimSelectionEdges", "Trimmed the selection's edges")
    }

    /**
     * Edit: Flatten the Selection to One Line - every run of whitespace becomes one space and the ends are trimmed, so a
     * paragraph copied out of a PDF or an email can go into a form field, a chat box or a commit subject. `Join Lines`
     * joins the lines and keeps the runs inside them; this is the other rule. [Flatten.oneLine] answers null for text
     * that is already one line with single spaces, and the command says so instead of rewriting the selection with
     * itself.
     */
    private fun flattenSelection() {
        val ed = editor ?: run { say("edit.flatten", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.flatten", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.flatten", "Select the text to flatten first"); return }
        val out = Flatten.oneLine(ed.text.substring(c.left, c.right))
        if (out == null) { say("edit.flatten", "Already one line"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(c.left, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(c.left)
        val q = t.indexer.getCharPosition(c.left + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.flatten", "Flattened to one line")
    }

    /**
     * The case conversions (`edit.toCamel`..`edit.toConstant`): the selection, or the word at the caret when nothing is
     * selected - the word under the caret is the identifier a reader means when they run this from inside it, and it is
     * the same widening Upper/Lower/Capitalize already do. One batch edit, one undo, the result left selected so a
     * second conversion applies to the same text. A conversion that would write the same bytes back says which style
     * the text is already in instead of doing nothing, and text with no letters or digits says there is nothing to
     * convert - the two refusals are different sentences because they are different situations.
     */
    private fun transformCase(id: String, style: CaseConvert.Style) {
        val ed = editor ?: run { say(id, "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val first = ed.cursor
        if (!first.isSelected) ed.selectWord(first.leftLine, first.leftColumn)
        val c = ed.cursor
        if (!c.isSelected) { say(id, "Select the identifier to convert first"); return }
        val sel = ed.text.substring(c.left, c.right)
        val out = CaseConvert.convert(sel, style)
        if (out == null) {
            say(id, if (CaseConvert.hasWords(sel)) "Already " + style.label else "Nothing to convert")
            return
        }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(c.left, c.right, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(c.left)
        val q = t.indexer.getCharPosition(c.left + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say(id, "Converted to " + style.label)
    }

    /**
     * Edit: Remove the Common Indentation - a block pasted out of a function body arrives with the same indent on every
     * line, and the reader wants the block at column 0. [CommonIndent.remove] drops the longest whitespace prefix every
     * non-blank line shares, leaves blank lines exactly as they are and answers null when there is nothing common to
     * remove (one line already at column 0 means there is no block indent). The selection when there is one, the whole
     * document otherwise, one batch edit and one undo.
     */
    private fun removeCommonIndent() {
        val ed = editor ?: run { say("edit.dedentCommon", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.dedentCommon", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else 0
        val end = if (selected) c.right else ed.text.length
        val out = CommonIndent.remove(ed.text.substring(start, end))
        if (out == null) { say("edit.dedentCommon", "No indentation is shared by every line"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.dedentCommon", "Removed the shared indentation")
    }

    /**
     * Edit: Wrap the Selection in Quotes... - the four quote styles as a list, applied to the selection through
     * [QuoteWrap.toggle]: a selection that already carries a style's marks loses them, which is what a reader wants
     * after copying a quoted string. The selection is checked BEFORE the list is shown (nothing to quote is refused
     * out loud, not answered with a list that would do nothing), each row says whether it adds or removes, and the
     * apply is one batch edit and one undo with the result left selected.
     */
    private fun wrapSelectionInQuotes() {
        val ed = editor ?: run { say("edit.wrapQuotes", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.wrapQuotes", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.wrapQuotes", "Select the text to quote first"); return }
        val body = ed.text.subSequence(c.left, c.right).toString()
        if (body.isBlank()) { say("edit.wrapQuotes", "Select the text to quote first"); return }
        showList(QuoteWrap.Style.values().map { s ->
            PRow(if (QuoteWrap.isWrapped(body, s)) s.label + "  (remove)" else s.label) { applyQuoteWrap(s) }
        }, "quotes")
    }

    /** Put [style]'s marks on the selection, or take them off when they are already there. */
    private fun applyQuoteWrap(style: QuoteWrap.Style) {
        val ed = editor ?: run { say("edit.wrapQuotes", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.wrapQuotes", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.wrapQuotes", "Select the text to quote first"); return }
        val start = c.left
        val end = c.right
        val body = ed.text.subSequence(start, end).toString()
        val out = QuoteWrap.toggle(body, style) ?: run { say("edit.wrapQuotes", "Select the text to quote first"); return }
        val removing = QuoteWrap.isWrapped(body, style)
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.wrapQuotes", if (removing) "Removed the " + style.label else "Wrapped in " + style.label)
    }

    /**
     * Edit: Sort the Selected Words - the list INSIDE a line (`import os, sys, json`, a `__all__`, a row of flags) is
     * the one that needs sorting and the one `Sort Lines` cannot touch. [WordSort.sort] moves the words between the
     * separators and leaves the separators where they were, so `os, sys, json` becomes `json, os, sys` and not
     * `json os, sys,`. The selection when there is one, the caret's line otherwise, one batch edit and one undo with
     * the sorted range left selected; a line with fewer than two words, or one already in order, is refused out loud
     * rather than rewritten.
     */
    private fun sortSelectedWords() {
        val ed = editor ?: run { say("edit.sortWords", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.sortWords", "No file is open"); return }
        val c = ed.cursor
        val selected = c.isSelected
        val start = if (selected) c.left else ed.text.indexer.getCharIndex(c.leftLine, 0)
        val end = if (selected) c.right else ed.text.indexer.getCharIndex(c.leftLine, ed.text.getLineString(c.leftLine).length)
        val out = WordSort.sort(ed.text.subSequence(start, end).toString())
        if (out == null) { say("edit.sortWords", "Nothing to sort: fewer than two words, or already in order"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, end, out)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + out.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("edit.sortWords", "Sorted the words")
    }

    private fun copyMarkdownPlain() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.copyPlain", "Copy Plain Text: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("markdown.copyPlain", "Copy Plain Text works on .md files"); return }
        val c = editor?.cursor
        val source = if (c != null && c.isSelected) doc.content.substring(c.left, c.right) else doc.content.toString()
        val plain = MdPlainText.strip(source)
        if (plain.isBlank()) { say("markdown.copyPlain", "Nothing but markers to copy"); return }
        setClipboard(plain)
        say("markdown.copyPlain", "Plain text copied: " + plain.length + " chars")
    }

    /**
     * Markdown: Copy Link Targets - every link target in the note, one per line in the order they appear, on the
     * clipboard: a note's references going into a link checker, a reading list or a message. The grammar is the one
     * Check Links uses ([MdLinkTargets], inline links and images plus reference definitions), fenced code is skipped and
     * duplicates are dropped. A note with no links is refused instead of putting an empty string on the clipboard.
     */
    private fun copyMarkdownLinkTargets() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.copyLinks", "No document open"); return }
        if (doc.scope != "text.html.markdown") { say("markdown.copyLinks", "Copy Link Targets works on .md files"); return }
        val targets = MdLinkTargets.targets(doc.content.toString())
        if (targets == null) { say("markdown.copyLinks", "No links in this note"); return }
        setClipboard(targets.joinToString("\n"))
        say("markdown.copyLinks", "Copied " + targets.size + " link target(s)")
    }

    /**
     * Markdown: Copy the Headings - the note's outline on the clipboard, one heading per line indented by level, for a
     * commit message, a summary or a message to a colleague. The headings are already in the file but getting them out on
     * a phone means scrolling and retyping each one. [MdOutline] decides the shape (ATX headings, fenced code skipped,
     * closing hashes dropped); a note with no headings is refused instead of copying an empty string.
     */
    private fun copyMarkdownHeadings() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.copyHeadings", "No document open"); return }
        if (doc.scope != "text.html.markdown") { say("markdown.copyHeadings", "Copy the Headings works on .md files"); return }
        val headings = MdOutline.headings(doc.content.toString())
        if (headings == null) { say("markdown.copyHeadings", "No headings in this note"); return }
        setClipboard(MdOutline.outline(headings))
        say("markdown.copyHeadings", "Copied " + headings.size + " heading(s)")
    }

    /**
     * Markdown: Copy as a Quote - the selection (or the whole note) with every line prefixed `> `, on the clipboard, for
     * pasting into a reply. Toggle Blockquote edits the BUFFER, which is right when the note is what is being written;
     * this is the other case, where the text stays as it is and the quote is what leaves the app. [QuoteText.format]
     * keeps blank lines blank (a `>` alone breaks the block) and refuses text with nothing in it.
     */
    private fun copyMarkdownQuote() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.copyQuote", "No document open"); return }
        val c = editor?.cursor
        val source = if (c != null && c.isSelected) doc.content.substring(c.left, c.right) else doc.content.toString()
        val out = QuoteText.format(source)
        if (out == null) { say("markdown.copyQuote", "Nothing to quote"); return }
        setClipboard(out)
        say("markdown.copyQuote", "Copied " + out.count { it == '\n' } + 1 + " quoted line(s)")
    }

    private fun copyMarkdownHtml() {
        val doc = docs.getOrNull(active) ?: run { say("mdhtml.nodoc", "Copy HTML: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("mdhtml.notmd", "Copy HTML works on .md files"); return }
        val out = MdHtml.document(doc.content.toString(), title = doc.name.substringBeforeLast('.'))
        setClipboard(out.html)
        val note = if (out.notes.isEmpty()) "" else " (" + out.notes.joinToString("; ") + ")"
        say("mdhtml.copy", "HTML copied: " + out.html.length + " chars" + note)
        android.util.Log.i("KeyPort", "mdhtml.copy chars=" + out.html.length + " notes=" + out.notes.size + " doc='" + doc.name + "'")
    }

    private fun insertDocstring() {
        val doc = docs.getOrNull(active) ?: run { say("docstring.nodoc", "Insert Docstring: no document open"); return }
        if (doc.scope != "source.python") { say("docstring.notpython", "Insert Docstring works on .py files"); return }
        if (doc.readOnly) { toast("Read-only: " + (doc.note ?: "large file")); return }
        val caret = editor?.cursor?.leftLine ?: doc.caretLine
        val found = PyDocstring.stub(doc.content.toString(), caret)
        val ins = found.insert ?: run { say("docstring.none", "Insert Docstring: " + found.reason); return }
        doc.content.insert(ins.line, ins.column, ins.text)
        say("docstring.insert", "Docstring stub inserted on line " + (ins.line + 1))
        android.util.Log.i("KeyPort", "docstring.insert line=" + (ins.line + 1) + " doc='" + doc.name + "'")
    }

    private fun organizeImports() {
        val doc = docs.getOrNull(active) ?: run { toast("Organize Imports: no document open"); return }
        if (doc.isSettings || doc.isKeys || doc.isTasks) { toast("Organize Imports works on Python files"); return }
        if (doc.scope != "source.python") { toast("Organize Imports works on .py files"); return }
        if (doc.readOnly) { toast("Read-only: " + (doc.note ?: "large file")); return }
        val r = PythonImports.organize(doc.content.toString())
        android.util.Log.i("KeyPort", "imports.organize changed=" + r.changed + " reason='" + r.reason + "' doc='" + doc.name + "'")
        if (!r.changed) { toast("Imports: " + r.reason); return }
        doc.content.replace(0, doc.content.length, r.text)
        toast("Imports organized: " + r.reason)
    }

    private fun lspFormat() = lspPython("format") { _, f, uri, l, c, text, doc ->
        // THE VERSION THE SERVER WAS HANDED, kept until the answer is applied: the apply is what has to be refused, and by
        // then a second sync may have moved the uri past the text this answer describes.
        val reqV = lspSentVersion(uri)
        val res = kotlinx.coroutines.runBlocking { f.formatChecked(uri, tabSize.coerceIn(Settings.TAB_MIN, Settings.TAB_MAX), IndentStyle.insertSpaces) }
        val edits = res.getOrNull() ?: emptyList()
        res.exceptionOrNull()?.let { android.util.Log.w("KeyPort", "format failed for $uri", it) }
        runOnUiThread {
            res.exceptionOrNull()?.let { lspSay("format", "error", l, c, uri, text, it.message ?: it.javaClass.simpleName); toast("Format failed: ${it.message ?: it.javaClass.simpleName}"); return@runOnUiThread }
            val out = LspFeatures.applyFormat(text, edits)
            if (out == null) { lspSay("format", "empty", l, c, uri, text); say("lsp.noformat", "Nothing to format (or no formatter)"); return@runOnUiThread }
            // THE ANSWER IS CHECKED BEFORE IT IS WRITTEN, not only the buffer. A format answer computed on text the server
            // no longer holds, applied to a buffer that never moved, is a silent edit to the wrong text - Fresh.ifUnchanged
            // compares the buffer with itself and cannot see it.
            val refuse = applyRefusal(uri, reqV, text, doc.content.toString(), "formatted")
            if (refuse != null) {
                lspSay("format", refuse.token, l, c, uri, text, "edits=" + edits.size + " reqV=" + (reqV ?: -1) + " nowV=" + (lspSentVersion(uri) ?: -1))
                toast(refuse.sentence)
                return@runOnUiThread
            }
            var changed = false
            val applied = Fresh.ifUnchanged(text, doc.content.toString()) {
                if (out != text) { doc.content.replace(0, doc.content.length, out); changed = true; toast("Formatted") }
            }
            // The edits arrived and were not applied for one of two reasons, and they are different defects: the
            // buffer moved under the request (stale), or the edits add up to the text already there (nochange).
            if (applied == null) { lspSay("format", "stale", l, c, uri, text, "edits=" + edits.size); toast("Not formatted: the file changed while formatting. Run it again") }
            else if (!changed) lspSay("format", "nochange", l, c, uri, text, "edits=" + edits.size)
            else lspSay("format", "ok", l, c, uri, text, "edits=" + edits.size)
        }
    }

    private fun lspRename() {
        promptInput("Rename to") { n ->
            lspPython("rename") { _, f, uri, l, c, snap, doc ->
                // THE VERSION THE SERVER WAS HANDED FOR THIS ANSWER. The apply can happen after a preview, so it is kept
                // here rather than read again where the write happens: by then a later sync may have moved the uri on.
                val reqV = lspSentVersion(uri)
                val we = kotlinx.coroutines.runBlocking { f.rename(uri, l, c, n) }
                val plan = LspFeatures.renamePlan(we, uri)
                val ed = plan.current
                val renamed = LspFeatures.applyRename(snap, we, uri)
                if (ed.isNullOrEmpty() || renamed == null) {
                    lspSay("rename", "empty", l, c, uri, snap)
                    runOnUiThread { toast("Rename not possible here") }
                    return@lspPython
                }
                // THE OPEN FILE FIRST, and only then the others: a stale buffer has to stop the whole rename, not
                // half of it. The server answers a cross-file rename with the open file's text among the changes, so
                // this is the same apply it always did, and the other files follow the same rules the folder replace
                // uses - an unsaved tab is left alone, and what could not be written is named.
                // THE BUFFER WRITE IS A FUNCTION, because the preview must not do it until the second Enter. It is the same
                // Fresh.ifUnchanged guard either way, and that is the point: a preview shown for a buffer that changed under
                // the request would be a promise the apply then breaks, so the guard runs where the write happens.
                // THE ANSWER IS CHECKED BEFORE THE BUFFER IS WRITTEN, and the reason is kept so the sentence names the right
                // one: a buffer that moved under the request and a server that fell behind it are different facts, and the
                // second is invisible to a text comparison because the buffer never moved.
                var refused: ApplyRefusal? = null
                fun applyBuffer(): Boolean = runOnUiThreadResult {
                    val r = applyRefusal(uri, reqV, snap, doc.content.toString(), "renamed")
                    if (r != null) { refused = r; return@runOnUiThreadResult false }
                    Fresh.ifUnchanged(snap, doc.content.toString()) {
                        doc.content.replace(0, doc.content.length, renamed)
                        true
                    } ?: false
                }
                fun bufferRefused() {
                    val r = refused
                    if (r != null) {
                        lspSay("rename", r.token, l, c, uri, snap, "edits=" + ed.size + " reqV=" + (reqV ?: -1) + " nowV=" + (lspSentVersion(uri) ?: -1))
                        runOnUiThread { toast(r.sentence) }
                    } else {
                        lspSay("rename", "stale", l, c, uri, snap, "edits=" + ed.size)
                        runOnUiThread { toast("Rename not applied: the file changed meanwhile. Run it again") }
                    }
                }
                // WITH THE PREVIEW OFF THIS RUNS HERE AND NOW, exactly where it always did.
                if (!renamePreviewOn && !applyBuffer()) { bufferRefused(); return@lspPython }
                // WITH THE PREVIEW ON A SINGLE-FILE RENAME IS PREVIEWED TOO: the buffer is the whole plan, and skipping the
                // preview for it would be the one case where F2 wrote before the second Enter.
                if (plan.otherFiles.isEmpty() && !renamePreviewOn) {
                    lspSay("rename", "ok", l, c, uri, snap, "edits=" + ed.size)
                    runOnUiThread { toast("Renamed (${ed.size} edits)") }
                    return@lspPython
                }
                // READ AND TRANSFORM EVERYTHING FIRST, WRITE AFTERWARDS. A file that cannot be read or whose text
                // the server's edit does not fit is found before anything is written, so the rename is not half on
                // disk while the rest is still being decided.
                class Pending(val uri: String, val label: String, val old: ByteArray, val new: ByteArray)
                val pending = ArrayList<Pending>()
                val skips = ArrayList<Pair<String, ProjectReplace.Skip>>()
                // THE OPEN DOCUMENT IS NOT WRITTEN BEHIND THE USER. With a workspace root the server names the REAL path of
                // the file on screen as well as the staged copy it was given, so its edits would land on disk while the tab
                // still says unsaved - "the file I am looking at changed without me saving" is the worst outcome a rename
                // can have, and it would happen on a buffer replace that had not yet marked the tab dirty.
                val openReal = doc.uri?.toString()
                for (u in plan.otherFiles) {
                    val label = u.substringAfterLast('/')
                    try {
                        val parsed = Uri.parse(u)
                        if (openReal != null && u == openReal) { logSaid("rename.skip", "file=$label reason=open-document path=$u"); continue }
                        val dirtyOpen = runOnUiThreadResult { docs.any { d -> d.dirty && d.uri?.toString() == u } }
                        if (dirtyOpen) { skips.add(label to ProjectReplace.Skip.UNSAVED); continue }
                        val raw = contentResolver.openInputStream(parsed)?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) }
                        if (raw == null) { skips.add(label to ProjectReplace.Skip.WRITE_FAILED); continue }
                        val dec = EncodingTools.decode(raw)
                        val out = LspFeatures.applyRename(dec.text, we, u)
                        if (out == null) { skips.add(label to ProjectReplace.Skip.CHANGED_SINCE_PLAN); continue }
                        pending.add(Pending(u, label, raw, EncodingTools.encode(out, dec.info)))
                    } catch (e: Throwable) { skips.add(label to ProjectReplace.Skip.WRITE_FAILED) }
                }
                // THE WRITE HALF IS A FUNCTION for the same reason: with the preview on it is entered from the list's
                // first row, and with it off it is called at the bottom of this block, so there is one write path.
                fun doApply() {
                // THE BUFFER ONLY, when the plan touches no other file: the same two lines the flag-off path speaks, so a
                // row reads one vocabulary whichever way the plan was entered.
                if (renamePreviewOn && pending.isEmpty()) {
                    if (!applyBuffer()) { bufferRefused(); return }
                    lspSay("rename", "ok", l, c, uri, snap, "edits=" + ed.size)
                    runOnUiThread { toast("Renamed (${ed.size} edits)") }
                    return
                }
                // ONE SNAPSHOT FOR THE WHOLE RENAME, and only the files that actually reached the disk: an undo that
                // put two of three files back would leave the project with two spellings of the same name, which is
                // worse than no undo at all. The snapshot is the unit; undoReplace verifies every file in it before
                // it writes any of them.
                val entries = ArrayList<ReplaceUndo.Entry>()
                val written = ArrayList<String>()
                // A TAB ALREADY SHOWING THE FILE HAS TO FOLLOW THE WRITE. Without this the disk said welcome and the
                // open tab still said greet, and the next Ctrl+S on that tab put the old name back - the rename
                // undone by a save the user thought was harmless. Only a clean tab is refreshed: a dirty one was
                // skipped above, so there is nothing here to overwrite.
                val refresh = ArrayList<Pair<String, String>>()
                for (p in pending) {
                    try {
                        val os = contentResolver.openOutputStream(Uri.parse(p.uri), "wt")
                        if (os == null) { skips.add(p.label to ProjectReplace.Skip.WRITE_FAILED); continue }
                        os.use { it.write(p.new) }
                        entries.add(ReplaceUndo.Entry(false, p.uri, p.label, p.old, p.new))
                        // WHICH PATH EACH EDIT LANDED ON, so a run can tell "wrote the real file" from "wrote the staged
                        // copy" without inferring it from bytes.
                        //
                        // TWO PATHS IN ONE OPERATION, BOTH CORRECT, AND NOTHING ELSE IN THE LINE SAYS WHICH IS WHICH. The
                        // request went out on the STAGING uri - that is `uri=` on the op=rename line,
                        // file:///data/user/0/<pkg>/files/lsp/<hotId>/app.py - because that is the document the server was
                        // handed. The edits come back on the REAL paths, which is what a workspace root buys (lspRootPath),
                        // and this loop writes those: `path=` here is file:///storage/emulated/0/.../lib.py. A reader who
                        // puts uri= and path= side by side and finds two different files is looking at the design and not at
                        // a bug - measured on 9e37471c, where both writes named the sdcard path while the request named the
                        // staging one.
                        logSaid("rename.write", "file=" + p.label + " path=" + p.uri + " bytes=" + p.new.size)
                        written.add(p.label)
                        refresh.add(p.uri to EncodingTools.decode(p.new).text)
                    } catch (e: Throwable) { skips.add(p.label to ProjectReplace.Skip.WRITE_FAILED) }
                }
                if (entries.isNotEmpty()) undoStore.save(entries)
                skips.forEach { (label, why) -> logSaid("replace.skip", ProjectReplace.skipLine(label, why)) }
                lspSay("rename", "crossfile", l, c, uri, snap, "files=" + written.size + " skipped=" + skips.size)
                runOnUiThread {
                    var followed = 0
                    for ((u, text) in refresh) {
                        docs.firstOrNull { d -> !d.dirty && d.uri?.toString() == u }?.let { d ->
                            d.content.replace(0, d.content.length, text)
                            d.dirty = false
                            d.uri?.let { x -> d.diskMtime = diskMtimeOf(x) }
                            followed++
                        }
                    }
                    if (followed > 0) logSaid("rename.tabs", "refreshed=$followed")
                    val names = written.take(3).joinToString(", ") + if (written.size > 3) " and ${written.size - 3} more" else ""
                    toast("Renamed here (unsaved) and in ${written.size} files: $names" + (if (followed > 0) " ($followed open tab(s) updated)" else "") + ProjectReplace.skipNote(skips.map { it.first }) + ". Undo: palette 'Undo Last Replace'")
                }
                }
                if (renamePreviewOn) {
                    // THE PREVIEW IS PHASE A AND NOTHING ELSE: every file has been read and transformed above, and not one
                    // byte has been written - not to the buffer and not to the disk. Its rows reuse the vocabulary the apply
                    // already speaks (ProjectReplace.Skip, skipLine, skipNote), so "this file was skipped and why" has one
                    // way of being said and not two.
                    val rows = ArrayList<PRow>()
                    ed.firstOrNull()?.let { e ->
                        rows.add(PRow(doc.name + ":" + (e.range.start.line + 1) + "  this buffer (unsaved)  ->  " + n) { jumpTo(e.range) })
                    }
                    for (q in pending) {
                        val before = EncodingTools.decode(q.old).text.split("\n")
                        val after = EncodingTools.decode(q.new).text.split("\n")
                        // The edit's own start line: pylsp sends one whole-document edit per file, so this is the line the
                        // rename begins on, and the before/after text is that line in the old bytes and in the new ones.
                        val line = we?.changes?.get(q.uri)?.firstOrNull()?.range?.start?.line ?: 0
                        logSaid("rename.previewfile", "file=" + q.label + " line=" + (line + 1) +
                            " before=\"" + (before.getOrNull(line) ?: "") + "\" after=\"" + (after.getOrNull(line) ?: "") + "\"")
                        rows.add(PRow(q.label + ":" + (line + 1) + "  " + (before.getOrNull(line) ?: "").trim() + "  ->  " + (after.getOrNull(line) ?: "").trim()) {
                            openAt(Uri.parse(q.uri), line + 1)
                        })
                    }
                    // ONE LINE FOR THE PREVIEW ITSELF, so a row can tell "the plan was shown" from "the plan was applied"
                    // without reading the list: nothing is written before this line, and rename.write only after it.
                    lspSay("rename", "preview", l, c, uri, snap, "files=" + pending.size + " skipped=" + skips.size)
                    skips.forEach { (label, why) -> logSaid("replace.skip", ProjectReplace.skipLine(label, why)) }
                    runOnUiThread {
                        val head = ArrayList<PRow>()
                        head.add(PRow((if (pending.isEmpty()) "Apply rename (this buffer only)" else
                            "Apply rename: " + pending.size + " file(s), " + skips.size + " skipped" +
                            ProjectReplace.skipNote(skips.map { it.first }))) { doApply() })
                        head.addAll(rows)
                        showList(head, "Rename plan: " + pending.size + " file(s)")
                    }
                    return@lspPython
                }
                doApply()
            }
        }
    }

    /**
     * A tap on a link in the markdown preview. The pane hands the url it drew; MdLinks decides what that means
     * against the document being previewed, so the rules are tested in JVM and not by reading this function.
     *
     * A link that cannot be opened says why rather than doing nothing: it is drawn live, so silence would read as
     * a broken app. An anchor needs no opening - the heading is already in the document on screen - and says so.
     */
    private fun openMarkdownLink(target: String) {
        val docPath = docs.getOrNull(active)?.let { MdImages.documentPath(it.uri?.toString()) ?: it.name }
        when (val r = MdLinks.resolve(docPath, target)) {
            is MdLinkTarget.Browser -> runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(r.url))) }
                .onFailure { toast("Nothing on this device opens ${r.url}") }
            is MdLinkTarget.Document -> openUri(Uri.parse(r.uri))
            is MdLinkTarget.File -> openUri(Uri.fromFile(java.io.File(r.path)))
            is MdLinkTarget.Anchor -> {
                // A TABLE OF CONTENTS IS A LIST OF THESE. Tapping one moves the pane to the heading it names; if nothing
                // in the document matches, the reader is told that instead of being left to hunt for it.
                val at = preview?.let { MdAnchors.find(it.items, r.fragment) } ?: -1
                if (at >= 0) previewCtl.jumpTo(at)
                else toast("No heading in this document matches #${r.fragment}")
            }
            is MdLinkTarget.Unsupported -> toast("Cannot open this link: ${r.why}")
        }
    }

    /**
     * Markdown: Toggle Bold / Italic - apply [MdEmphasis.toggle] around the selection (or insert the pair with the
     * caret between it) in one batch edit, select the inner content after the edit, mark the doc dirty, and report
     * which marker was toggled. No editor is refused with the command's own id.
     */
    private fun toggleMarkdownEmphasis(marker: String, id: String, label: String) {
        val ed = editor ?: run { say(id, "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say(id, "No file is open"); return }
        val c = ed.cursor
        val e = MdEmphasis.toggle(ed.text.toString(), c.left, c.right, marker) ?: return
        val t = ed.text
        t.beginBatchEdit()
        t.replace(e.replaceStart, e.replaceEnd, e.replacement)
        t.endBatchEdit()
        val p = t.indexer.getCharPosition(e.selStart)
        val q = t.indexer.getCharPosition(e.selEnd)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say(id, "Toggled $label")
    }

    /**
     * Markdown: Toggle Heading (H1/H2/H3) - the marker at column 0 is the expensive column on a phone, so the level is
     * cycled from the palette: `# ` -> `## ` -> `### ` -> plain -> `# `. Every line the selection spans is planned by
     * [MdHeading.plan] (fenced code, blank lines and setext headings are refused there), applied in reverse so the
     * offsets stay valid, in one batch and one undo; the doc is marked dirty and the result is reported.
     */
    private fun toggleMarkdownHeading() {
        val ed = editor ?: run { say("markdown.heading", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.heading", "No file is open"); return }
        val c = ed.cursor
        val edits = MdHeading.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))
        if (edits.isEmpty()) { say("markdown.heading", "No line here can take a heading"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        val level = edits.first().level
        if (edits.size > 1) say("markdown.heading", "Toggled ${edits.size} headings")
        else say("markdown.heading", if (level == 0) "Heading removed" else "Heading $level")
    }

    /**
     * Markdown: Toggle List Marker (bullet/number/task) - the markers all start at the shallowest column, which is the
     * expensive column on a phone, so the kind is cycled from the palette: plain -> `- ` -> `1. ` -> `- [ ] ` -> plain.
     * Every line the selection spans is planned by [MdList.plan] (fenced code, blank lines, ATX and setext headings are
     * refused there), applied in reverse in one batch and one undo; the doc is marked dirty and the result is reported.
     */
    private fun toggleMarkdownList() {
        val ed = editor ?: run { say("markdown.list", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.list", "No file is open"); return }
        val c = ed.cursor
        val edits = MdList.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))
        if (edits.isEmpty()) { say("markdown.list", "No line here can take a list marker"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        if (edits.size > 1) { say("markdown.list", "Toggled ${edits.size} list items"); return }
        say("markdown.list", when (edits.first().kind) {
            "bullet" -> "Bullet list item"
            "number" -> "Numbered list item"
            "task" -> "Task list item"
            else -> "List marker removed"
        })
    }

    /**
     * Markdown: Toggle Blockquote - the third column-0 marker: `> ` in front of every selected line, or off again when
     * the whole block already carries it. [MdQuote.plan] refuses fenced code and blank lines; the edits are applied in
     * reverse in one batch (one undo), the doc is marked dirty and the result is reported.
     */
    private fun toggleMarkdownQuote() {
        val ed = editor ?: run { say("markdown.quote", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.quote", "No file is open"); return }
        val c = ed.cursor
        val edits = MdQuote.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))
        if (edits.isEmpty()) { say("markdown.quote", "No line here can be quoted"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        if (edits.size > 1) say("markdown.quote", if (edits.first().quoted) "Quoted ${edits.size} lines" else "Unquoted ${edits.size} lines")
        else say("markdown.quote", if (edits.first().quoted) "Quoted" else "Unquoted")
    }

    /**
     * Markdown: Toggle Task Checkbox at Caret - the editor-side route to the same single-character edit the preview
     * tap makes, so a task list can be ticked without leaving the buffer. [MdTaskToggle.toggleAt] picks the current
     * state off the line and applies the same refusals (not a box, inside a fence, past the document); the refusal is
     * said on the status line, and a ticked box is a real buffer edit, marked dirty and undoable like typing.
     */
    private fun toggleTaskAtCaret() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.toggleTask", "No file is open"); return }
        val ed = editor ?: return
        val before = ed.text.toString()
        val after = MdTaskToggle.toggleAt(before, ed.cursor.leftLine)
        if (after == null) { say("markdown.toggleTask", "This line is not a Markdown task checkbox"); return }
        var k = 0
        while (k < before.length && k < after.length && before[k] == after[k]) k++
        if (k >= after.length) return
        val p = ed.text.indexer.getCharPosition(k)
        ed.text.replace(p.line, p.column, p.line, p.column + 1, after.substring(k, k + 1))
        doc.dirty = true
        toast(if (after[k] == 'x') "Task checked" else "Task unchecked")
    }

    /**
     * Markdown: Insert a Task List... - ask for how many items and insert that many empty `- [ ] ` lines through
     * [MdTasks.insert], with the caret after the first marker so the reader types the items in order. A checklist is
     * what a phone plans with, and typing the marker per line is the tedious part. A count it cannot read or one out of
     * range is refused with the accepted range.
     */
    private fun insertMarkdownTasks() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.insertTasks", "No file is open"); return }
        val ed = editor ?: run { say("markdown.insertTasks", "No editor to insert into"); return }
        promptInput("how many task items? (1-" + MdTasks.MAX_INSERT + ")") { spec ->
            val n = spec.trim().toIntOrNull()
            if (n == null || n < 1 || n > MdTasks.MAX_INSERT) {
                say("markdown.insertTasks", "Use a number from 1 to " + MdTasks.MAX_INSERT)
                return@promptInput
            }
            val block = MdTasks.insert(n)
            val c = ed.cursor
            val start = c.left
            val end = if (c.isSelected) c.right else c.left
            val t = ed.text
            t.beginBatchEdit()
            try {
                t.replace(start, end, block)
            } finally {
                t.endBatchEdit()
            }
            val p = t.indexer.getCharPosition(start + 6)
            ed.setSelectionRegion(p.line, p.column, p.line, p.column)
            doc.dirty = true
            say("markdown.insertTasks", "Inserted " + n + " task item(s)")
        }
    }

    /**
     * Markdown: Insert a Horizontal Rule - `---` on its own line with exactly one blank line on each side, through
     * [MdRule.insert]. The marker has to start at column 0 and needs the spacing to render, and both are the expensive
     * part on a phone; only the spacing it needs is added, so pressing it twice does not grow a gap in the note. One
     * batch edit, one undo, caret after the rule, doc dirty.
     */
    private fun insertMarkdownRule() {
        val ed = editor ?: run { say("markdown.rule", "No editor to insert into"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.rule", "No file is open"); return }
        val c = ed.cursor
        val start = c.left
        val end = if (c.isSelected) c.right else c.left
        val (text, caret) = MdRule.insert(ed.text.toString(), start)
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(0, t.length, text)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(caret.coerceIn(0, t.length))
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        doc.dirty = true
        say("markdown.rule", "Inserted a horizontal rule")
    }

    /**
     * Markdown: Toggle Every Task in the Selection - a checklist is a shopping list or a todo list on a phone, and
     * ticking it one box at a time is the gesture this replaces. [MdTasks.plan] decides the batch: when every task line
     * in the range is already ticked the batch is unticked, otherwise every box in it is ticked - the same one-way rule
     * the line-comment command uses, so a half-ticked list becomes fully ticked rather than flipping box by box. Only
     * task lines are touched (fenced code included in the refusals), the edits go in reverse in one batch and one undo,
     * the doc is marked dirty and the count is reported.
     */
    private fun toggleTasksInSelection() {
        val ed = editor ?: run { say("markdown.toggleTasks", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.toggleTasks", "No file is open"); return }
        val c = ed.cursor
        val edits = MdTasks.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))
        if (edits == null) { say("markdown.toggleTasks", "No task items in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)
        } finally {
            t.endBatchEdit()
        }
        doc.dirty = true
        val ticked = edits.first().ticked
        say("markdown.toggleTasks", (if (ticked) "Ticked " else "Unticked ") + edits.size + " task(s)")
    }

    /**
     * Markdown: Insert Link... - the selected text becomes the label (or "link text" with none) and the prompt asks
     * for the URL; [MdInline.link] shapes the answer. The selection is replaced by the link in one batch edit, the
     * caret goes just after it, the document is marked dirty, and the status line says what was inserted. A URL the
     * prompt left blank is refused rather than writing an empty destination.
     */
    /**
     * Markdown: Link Selection to Clipboard URL - the phone's route to a link: copy the URL in the browser, select the
     * words that should carry it, run this. The label is the selection (refused when there is none, since a link with no
     * text is a URL pasted twice), the URL is the clipboard folded to one line, and [MdInline.link] shapes the answer -
     * the same builder Insert Link uses, so escaping and the `<...>` form for a URL with spaces stay in one place. One
     * batch edit and one undo; the caret goes after the link and the doc is marked dirty.
     */
    private fun linkSelectionToClipboard() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.linkFromClipboard", "No file is open"); return }
        val ed = editor ?: run { say("markdown.linkFromClipboard", "No editor to insert into"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("markdown.linkFromClipboard", "Select the link text first"); return }
        val url = clipboardText().replace('\r', ' ').replace('\n', ' ').trim()
        if (url.isEmpty()) { say("markdown.linkFromClipboard", "The clipboard is empty"); return }
        val label = ed.text.subSequence(c.left, c.right).toString()
        val link = MdInline.link(label, url) ?: run { say("markdown.linkFromClipboard", "No URL on the clipboard"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(c.left, c.right, link)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(c.left + link.length)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        doc.dirty = true
        say("markdown.linkFromClipboard", "Linked to " + url.take(40))
    }

    private fun insertMarkdownLink() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.insertLink", "No file is open"); return }
        val ed = editor ?: run { say("markdown.insertLink", "No editor to insert into"); return }
        val c = ed.cursor
        val start = c.left
        val end = if (c.isSelected) c.right else c.left
        val label = if (c.isSelected) ed.text.subSequence(start, end).toString() else ""
        promptInput("link URL (selected text becomes the label)") { url ->
            val link = MdInline.link(label, url) ?: run { say("markdown.insertLink", "Enter a URL for the link"); return@promptInput }
            val t = ed.text
            t.beginBatchEdit()
            t.replace(start, end, link)
            t.endBatchEdit()
            val p = t.indexer.getCharPosition(start + link.length)
            ed.setSelectionRegion(p.line, p.column, p.line, p.column)
            doc.dirty = true
            say("markdown.insertLink", "Inserted link (${link.length} chars)")
        }
    }

    /**
     * Markdown: Continue Task List - the caret on a task item adds the next item below it (same indent/bullet, next
     * number for an ordered item, a fresh empty box), via [MdTaskNext.continuation] so a fenced or non-task line is
     * refused with a message rather than guessed at. One insert, caret at the end of the new marker, doc marked dirty.
     */
    private fun continueTaskList() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.nextTask", "No file is open"); return }
        val ed = editor ?: return
        val line = ed.cursor.leftLine
        val marker = MdTaskNext.continuation(ed.text.toString(), line)
        if (marker == null) { say("markdown.nextTask", "Put the caret on a Markdown task item first"); return }
        val t = ed.text
        val atCol = t.getColumnCount(line)
        t.beginBatchEdit()
        t.insert(line, atCol, "\n" + marker)
        t.endBatchEdit()
        ed.setSelection(line + 1, marker.length)
        doc.dirty = true
        say("markdown.nextTask", "New task item")
    }

    /**
     * Markdown: Make Task Item - turn the caret's line into an unchecked task via [MdTaskNext.newItem]: a bullet or
     * ordered list marker keeps its indent and gets `[ ] `, other text gets `- [ ] ` before it. Existing tasks and
     * lines inside a fence are refused with a message. One line replace, caret at the line's end, doc marked dirty.
     */
    private fun makeMarkdownTask() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.makeTask", "No file is open"); return }
        val ed = editor ?: return
        val line = ed.cursor.leftLine
        val before = ed.text.getLineString(line)
        val after = MdTaskNext.newItem(ed.text.toString(), line)
        if (after == null) { say("markdown.makeTask", "This line is already a task or inside a code fence"); return }
        val t = ed.text
        t.beginBatchEdit()
        t.replace(line, 0, line, before.length, after)
        t.endBatchEdit()
        ed.setSelection(line, after.length)
        doc.dirty = true
        say("markdown.makeTask", "Task item added")
    }

    /**
     * Markdown: Wrap in Code Block - wrap the selection in a fenced block via [MdCodeBlock.wrap], or insert an empty
     * fence with the caret on its middle line when there is no selection. One batch edit, doc marked dirty, and the
     * status line says which of the two happened; a missing file/editor is refused.
     */
    private fun wrapMarkdownCodeBlock() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.codeBlock", "No file is open"); return }
        val ed = editor ?: run { say("markdown.codeBlock", "No editor to insert into"); return }
        val t = ed.text
        val c = ed.cursor
        val had = c.isSelected
        val start = c.left
        val end = if (had) c.right else c.left
        val body = if (had) t.subSequence(start, end).toString() else ""
        val block = MdCodeBlock.wrap(body)
        t.beginBatchEdit()
        t.replace(start, end, block)
        t.endBatchEdit()
        val rel = if (had) block.length else 4 // after the block, or after "```\n" in the empty fence
        val p = t.indexer.getCharPosition(start + rel)
        ed.setSelectionRegion(p.line, p.column, p.line, p.column)
        doc.dirty = true
        say("markdown.codeBlock", if (had) "Wrapped selection in a code fence" else "Inserted a code fence")
    }

    /**
     * Markdown: Next / Previous Heading - jump the caret to the next or previous ATX heading line, through
     * [MdHeadingNav.step] (fenced code skipped, no wrapping). Scrolling a long note to find the next section on a phone
     * is a fling and a squint; the headings are already in the file. The caret goes to the heading's own line, the line
     * is scrolled into view and the heading's text is reported; the first/last heading has no neighbour and says so.
     */
    private fun stepMarkdownHeading(forward: Boolean) {
        val id = if (forward) "markdown.nextHeading" else "markdown.prevHeading"
        val ed = editor ?: run { say(id, "No editor to search"); return }
        val line = ed.cursor.leftLine
        val target = MdHeadingNav.step(ed.text.toString(), line, forward)
        if (target == null) { say(id, if (forward) "No heading below this one" else "No heading above this one"); return }
        ed.setSelectionRegion(target, 0, target, ed.text.getColumnCount(target))
        ed.ensureSelectionVisible()
        say(id, ed.text.getLineString(target).trim().removePrefix("#").trim().ifEmpty { "Heading " + (target + 1) })
    }

    /**
     * Markdown: Select the Current Section - from the nearest heading at or above the caret to the line before the next
     * heading, through [MdHeadingNav.section], so a whole section can be copied, moved or deleted without dragging a
     * selection handle from one heading to the next. The range stops at the section's last character (no trailing
     * newline), the selection is scrolled into view and the line count is reported.
     */
    private fun selectMarkdownSection() {
        val ed = editor ?: run { say("markdown.selectSection", "No editor to select in"); return }
        val r = MdHeadingNav.section(ed.text.toString(), ed.cursor.leftLine)
        if (r == null) { say("markdown.selectSection", "No section here"); return }
        val p = ed.text.indexer.getCharPosition(r.first)
        val q = ed.text.indexer.getCharPosition(r.second)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("markdown.selectSection", "Selected " + (q.line - p.line + 1) + " line(s) of the section")
    }

    /**
     * Markdown: Insert Footnote... - the one Markdown construct that cannot be typed in one place: the marker goes in
     * the sentence and the definition at the bottom of the note, so on a phone it means scrolling to the end and back
     * and getting the number right by hand. [MdFootnote.nextNumber] picks the next free number from the references and
     * definitions already in the document, the marker is inserted at the caret (over the selection when there is one)
     * and the definition is appended at the end with the blank line CommonMark needs - both in ONE batch edit and one
     * undo, with the caret left after the marker. An empty note text is refused.
     */
    private fun insertMarkdownFootnote() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.footnote", "No file is open"); return }
        val ed = editor ?: run { say("markdown.footnote", "No editor to insert into"); return }
        val content = ed.text.toString()
        val n = MdFootnote.nextNumber(content)
        promptInput("footnote text") { note ->
            if (note.isBlank()) { say("markdown.footnote", "A footnote needs some text"); return@promptInput }
            val c = ed.cursor
            val start = c.left
            val end = if (c.isSelected) c.right else c.left
            val ref = MdFootnote.reference(n)
            val def = MdFootnote.definition(content, n, note)
            val t = ed.text
            t.beginBatchEdit()
            try {
                t.replace(start, end, ref)
                t.insert(t.length, 0, def)
            } finally {
                t.endBatchEdit()
            }
            val p = t.indexer.getCharPosition(start + ref.length)
            ed.setSelectionRegion(p.line, p.column, p.line, p.column)
            doc.dirty = true
            say("markdown.footnote", "Footnote " + n + " added")
        }
    }

    /**
     * Markdown: Wrap in Code Block with Language... - the same fence as Wrap in Code Block, with the language tag a
     * reader wants on it (`python`, `bash`, `c++`), because a fence with a tag is the one the preview highlights. The
     * prompt's answer goes through [MdCodeBlock.infoString], which sanitises it to one word and drops a backtick that
     * would close the fence, so a stray answer gives a plain fence rather than a broken block. One batch edit, one
     * undo, doc dirty, and the caret lands after the block (or on the empty middle line of an empty fence).
     */
    private fun wrapMarkdownCodeBlockWithLanguage() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.codeBlockLang", "No file is open"); return }
        val ed = editor ?: run { say("markdown.codeBlockLang", "No editor to insert into"); return }
        val t = ed.text
        val c = ed.cursor
        val had = c.isSelected
        val start = c.left
        val end = if (had) c.right else c.left
        val body = if (had) t.subSequence(start, end).toString() else ""
        promptInput("code block language (empty for a plain fence)") { lang ->
            val tag = MdCodeBlock.infoString(lang)
            val block = MdCodeBlock.wrap(body, tag)
            t.beginBatchEdit()
            try {
                t.replace(start, end, block)
            } finally {
                t.endBatchEdit()
            }
            val rel = if (had) block.length else 4 + tag.length
            val p = t.indexer.getCharPosition(start + rel)
            ed.setSelectionRegion(p.line, p.column, p.line, p.column)
            doc.dirty = true
            say("markdown.codeBlockLang", if (tag.isEmpty()) "Wrapped in a plain code fence" else "Wrapped in a " + tag + " code fence")
        }
    }

    /**
     * Markdown: Insert Image... - the sibling of Insert Link: selected text is the alt text (or "image" when there
     * is none) and the prompt asks for the image path or URL; [MdInline.image] shapes it. The selection (or caret)
     * gets the image in one batch edit, the caret goes after it, the doc is marked dirty, and a blank path is refused.
     */
    private fun insertMarkdownImage() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.insertImage", "No file is open"); return }
        val ed = editor ?: run { say("markdown.insertImage", "No editor to insert into"); return }
        val c = ed.cursor
        val start = c.left
        val end = if (c.isSelected) c.right else c.left
        val alt = if (c.isSelected) ed.text.subSequence(start, end).toString() else ""
        promptInput("image path or URL (selected text becomes the alt text)") { url ->
            val image = MdInline.image(alt, url) ?: run { say("markdown.insertImage", "Enter a path or URL for the image"); return@promptInput }
            val t = ed.text
            t.beginBatchEdit()
            t.replace(start, end, image)
            t.endBatchEdit()
            val p = t.indexer.getCharPosition(start + image.length)
            ed.setSelectionRegion(p.line, p.column, p.line, p.column)
            doc.dirty = true
            say("markdown.insertImage", "Inserted image (${image.length} chars)")
        }
    }

    /**
     * Markdown: Insert Table... - ask for "rows x columns" (header included) and insert the skeleton at the caret.
     * The shapes are [MdTable]'s; this only captures the caret before the prompt (focus moves to the input bar while
     * it is open), edits the open buffer in one insert, puts the caret on the line after the table, and marks the
     * document dirty like typing. A size it cannot read or one over the limits is refused with the accepted shape.
     */
    private fun insertMarkdownTable() {
        val ed = editor ?: run { say("markdown.insertTable", "No editor to insert into"); return }
        promptInput("table size: rows x columns, e.g. 3x4 (header included)") { spec ->
            val size = MdTable.parse(spec)
            if (size == null) { say("markdown.insertTable", "Use rows x columns, e.g. 3x4 (1-${MdTable.MAX_ROWS} rows, 1-${MdTable.MAX_COLS} columns)"); return@promptInput }
            val table = MdTable.build(size.first, size.second)
            val atLine = ed.cursor.leftLine
            val atCol = ed.cursor.leftColumn
            ed.text.insert(atLine, atCol, table + "\n")
            ed.setSelection(atLine + table.count { it == '\n' } + 1, 0)
            docs.getOrNull(active)?.dirty = true
            say("markdown.insertTable", "Inserted a ${size.first}x${size.second} Markdown table")
        }
    }

    /**
     * Markdown: Convert Selection to Table - the CSV/TSV a reader pasted out of a spreadsheet becomes a Markdown table
     * in place: the selection is replaced by [MdTable.fromDelimited]'s answer in one edit (one undo), the result stays
     * selected so it can be inspected, the document is marked dirty and the size is reported. No selection, or a block
     * with no tab and no comma, is refused with a message rather than turned into a one-column table.
     */
    private fun markdownTableFromSelection() {
        val ed = editor ?: run { say("markdown.tableFromSelection", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("markdown.tableFromSelection", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("markdown.tableFromSelection", "Select the CSV or TSV lines first"); return }
        val table = MdTable.fromDelimited(ed.text.substring(c.left, c.right))
        if (table == null) { say("markdown.tableFromSelection", "No table there: select comma- or tab-separated lines"); return }
        val start = c.left
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(start, c.right, table)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(start)
        val q = t.indexer.getCharPosition(start + table.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        doc.dirty = true
        // The answer always carries a header, a separator and one line per data row, so the newline count is the data
        // rows and the header's pipe count minus one is the columns.
        val rows = table.count { it == '\n' }
        val cols = table.substringBefore('\n').count { it == '|' } - 1
        say("markdown.tableFromSelection", "Table: $rows row(s) x $cols column(s)")
    }

    /**
     * Markdown: Copy the Table as CSV - the inverse of Convert Selection to Table, for the reader whose table is the
     * source of truth and whose spreadsheet is where the numbers have to go. [MdTableCsv.of] drops the separator row
     * (Markdown's syntax, not data), trims the padding, turns `\|` back into a pipe and quotes a cell that carries a
     * comma or a quote the way RFC 4180 says, so the paste lands in cells rather than in one column. The selection is
     * the scope when there is one, the whole document otherwise; nothing to convert is refused rather than copied as
     * an empty clipboard, and the row count is reported.
     */
    /**
     * Markdown: Copy the Table as TSV - the same table as tabs, for a spreadsheet that wants them. TSV has NO QUOTING
     * STANDARD, so a cell cannot carry a tab or a line break and stay one cell: those two characters become a SPACE, which
     * is the least lossy thing that keeps the shape, where quoting would be a CSV convention a tab-separated reader does
     * not honour. A cell that carries a comma is left alone, because a tab-separated reader does not care about commas.
     * The selection is the scope when there is one, the whole document otherwise; no table is refused out loud.
     */
    private fun copyMarkdownTableAsTsv() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.tableToTsv", "No file is open"); return }
        val c = editor?.cursor
        val source = if (c != null && c.isSelected) doc.content.substring(c.left, c.right) else doc.content.toString()
        val tsv = MdTableCsv.tsv(source)
        if (tsv == null) { say("markdown.tableToTsv", "No table here: no line with a pipe in it"); return }
        setClipboard(tsv)
        // THE FOLD IS LOSSY, SO IT IS REPORTED: a cell that carried a tab or a line break now carries a space, and a reader
        // who is not told has no way to know the value changed.
        val folds = MdTableCsv.tsvFolds(source)
        val rows = tsv.count { it == '\n' }.plus(1)
        say("markdown.tableToTsv", "Copied " + rows + " row(s) as TSV" + (if (folds > 0) ", " + folds + " cell(s) folded" else ""))
    }

    private fun copyMarkdownTableAsCsv() {
        val doc = docs.getOrNull(active) ?: run { say("markdown.tableToCsv", "No file is open"); return }
        val c = editor?.cursor
        val source = if (c != null && c.isSelected) doc.content.substring(c.left, c.right) else doc.content.toString()
        val csv = MdTableCsv.of(source)
        if (csv == null) { say("markdown.tableToCsv", "No table here: no line with a pipe in it"); return }
        setClipboard(csv)
        say("markdown.tableToCsv", "Copied " + csv.count { it == '\n' }.plus(1) + " row(s) as CSV")
    }

    /**
     * Ticks a task item from the preview. It edits the open buffer, never the file: the change lands in undo
     * history like a keystroke and cannot race a save. It refuses in three cases, each for the same reason -
     * a tap must never change a document the reader is not looking at.
     */
    private fun togglePreviewTask(line: Int, checked: Boolean) {
        val target = previewDoc ?: return
        val openAt = docs.indexOfFirst { it === target }
        if (openAt < 0) { toast("${target.name} is closed; open it to tick a box"); return }
        if (openAt != active) { toast("${target.name} is open in another tab; switch to it to tick"); return }
        val ed = editor ?: return
        val d = docs[openAt]
        val before = ed.text.toString()
        val after = MdTaskToggle.toggle(before, line, checked) ?: return
        // toggle changes one character and nothing else, so the edit is that one character
        var k = 0
        while (k < before.length && k < after.length && before[k] == after[k]) k++
        if (k >= after.length) return
        val p = ed.text.indexer.getCharPosition(k)
        ed.text.replace(p.line, p.column, p.line, p.column + 1, after.substring(k, k + 1))
        d.dirty = true
        // the same path Ctrl+Shift+V uses: no second way to render a document
        previewLoader.docPath = MdImages.documentPath(d.uri?.toString()) ?: d.name
        preview = previewLoader.load(d.content.toString(), preview) { preview = it }
    }

    private fun showPreview() {
        val d = docs.getOrNull(active) ?: return
        if (d.scope != "text.html.markdown") { toast("Preview works for .md files"); return }
        // FROM HERE THE PANE COVERS THE EDITOR, so the editor leaves the accessibility tree until closePreview.
        setPaneCoversEditor(true)
        // Returns what to draw now (the old pane, or the top of the document on a first preview) and
        // calls back with the parsed model; a result superseded by a newer preview is dropped.
        // the document a relative image target resolves against; the loader keeps it for the worker thread
        // Uri.path drops the scheme and the authority, so a document opened through a tree arrived here as
        // "/tree/primary:..." and every relative image resolved to a path with the tree id inside it. The
        // resolver needs the uri itself, and it knows what to do with file:// and with a plain path.
        previewLoader.docPath = MdImages.documentPath(d.uri?.toString()) ?: d.name
        previewDoc = d
        previewCtl.startIndex = previewTop[previewKey(d)] ?: 0
        preview = previewLoader.load(d.content.toString(), preview) { preview = it }
    }

    private fun selectRange(a: Int, b: Int) {
        val ed = editor ?: return
        val t = ed.text
        val p = t.indexer.getCharPosition(a)
        val q = t.indexer.getCharPosition(b)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
    }

    /**
     * Edit: Insert Snippet... - the language's snippet pack as a list, chosen by a tap on a phone that has no Tab key
     * to trigger a prefix. Each row inserts the body through [insertSnippetAt] with a live [SnippetSession]; an empty
     * pack for the file type is said out loud rather than opening an empty list.
     */
    private fun insertSnippetPalette() {
        val ed = editor as? KpEditor ?: run { say("edit.insertSnippet", "No editor to insert into"); return }
        val doc = docs.getOrNull(active) ?: run { say("edit.insertSnippet", "No file is open"); return }
        val list = Snippets.forLanguage(Snippets.languageForFile(doc.name))
        if (list.isEmpty()) { say("edit.insertSnippet", "No snippets for this file type"); return }
        showList(list.map { s ->
            PRow(s.prefix + "  " + s.name) { insertSnippetAt(ed, doc, s.body) }
        }, "Snippets (${list.size}) - Enter inserts at the caret")
    }

    /**
     * Insert [body] at the caret (or replace the selection), expand its variables/defaults with
     * [SnippetEngine.insert], apply only the inserted body to the editor in one edit, then start a [SnippetSession]
     * on the first stop. [applyingSnippet] keeps the content listener from feeding this insertion into the session
     * while it is being placed; the next/previous palette commands move through the rest.
     */
    private fun insertSnippetAt(ed: KpEditor, doc: Doc, body: String) {
        val text = ed.text.toString()
        val c = ed.cursor
        val start = minOf(c.left, c.right)
        val end = maxOf(c.left, c.right)
        val ctx = SnippetEngine.contextFor(doc.uri?.path ?: doc.name, text, start,
            if (end > start) start..(end - 1) else null, indentUnit = IndentStyle.unit)
        val res = runCatching { SnippetEngine.insert(text, start, end, body, ctx) }.getOrNull() ?: return
        val inserted = res.text.substring(res.replacedStart, res.replacedEnd)
        applyingSnippet = true
        try {
            val t = ed.text
            val p = t.indexer.getCharPosition(res.replacedStart)
            val q = t.indexer.getCharPosition(end)
            t.replace(p.line, p.column, q.line, q.column, inserted)
        } finally { applyingSnippet = false }
        val ns = SnippetSession(res.stops)
        ns.next()
        snippetSession = ns
        selectRange(res.cursor, res.selectionEnd)
        if (res.stops.size <= 1 || ns.finished) snippetSession = null
    }

    /** Edit: Next/Previous Snippet Field - move through the active snippet's tab stops without a Tab key. */
    private fun snippetFieldStep(back: Boolean) {
        if (snippetSession == null) { say("edit.snippetField", "No snippet fields are active"); return }
        if (!snippetTab(back)) say("edit.snippetField", if (back) "No previous snippet field" else "No next snippet field")
    }

    /** Tab: expand a snippet prefix before the cursor, or jump to the next tab stop. Returns false to let Tab act normally. */
    private fun snippetTab(back: Boolean): Boolean {
        val ed = editor ?: return false
        val doc = docs.getOrNull(active) ?: return false
        val sess = snippetSession
        if (sess != null) {
            // A CHOICE PLACEHOLDER CYCLES BEFORE THE SESSION ADVANCES. `${1|a,b,c|}` inserts its first choice and stops
            // there, so until now the only way to reach `b` was to select the placeholder and retype it. Tab on a choice
            // shows the next one and Shift+Tab the previous; on any other placeholder Tab still advances, which is what
            // the rest of this function does below.
            val cur = sess.current()
            if (cur != null && cur.choices.isNotEmpty()) {
                val doc0 = doc.content
                if (cur.end <= doc0.length) {
                    val swap = sess.cycleChoice(doc0.subSequence(cur.start, cur.end).toString(), if (back) -1 else 1)
                    if (swap != null) {
                        val t0 = ed.text
                        val a0 = t0.indexer.getCharPosition(swap.start)
                        val b0 = t0.indexer.getCharPosition(swap.end)
                        applyingSnippet = true   // the session already moved its stops for this edit
                        try { t0.replace(a0.line, a0.column, b0.line, b0.column, swap.text) } finally { applyingSnippet = false }
                        selectRange(swap.start, swap.end)
                        return true
                    }
                }
            }
            // A REPEATED PLACEHOLDER FOLLOWS THE FIRST ONE. `${1:name} = ${1:name}` inserted both copies as the default
            // and the session's mirror ranges were read by nobody, so whatever was typed over the first copy left the
            // second stale. The mirrors are rewritten from the stop being left, highest offset first so the edits below
            // do not move each other.
            val mcur = sess.current()
            if (mcur != null && mcur.mirrors.isNotEmpty()) {
                val dc = doc.content
                if (mcur.end <= dc.length) {
                    val swaps = sess.mirrorSwaps(dc.subSequence(mcur.start, mcur.end).toString())
                    if (swaps.isNotEmpty()) {
                        val tm = ed.text
                        applyingSnippet = true
                        try {
                            for (sw in swaps) {
                                val am = tm.indexer.getCharPosition(sw.start)
                                val bm = tm.indexer.getCharPosition(sw.end)
                                tm.replace(am.line, am.column, bm.line, bm.column, sw.text)
                            }
                        } finally { applyingSnippet = false }
                    }
                }
            }
            val r = if (back) sess.prev() else sess.next()
            if (r == null) { snippetSession = null; return false }
            selectRange(r.start, r.end)
            if (r.index == 0) snippetSession = null
            return true
        }
        if (back || ed.cursor.isSelected) return false
        val text = doc.content.toString()
        val idx = ed.cursor.left
        val res = runCatching { SnippetEngine.expandAll(text, idx, Snippets.languageForFile(doc.name), SnippetEngine.contextFor(doc.uri?.path ?: doc.name, text, idx, if (ed.cursor.isSelected) ed.cursor.left..ed.cursor.right else null, indentUnit = IndentStyle.unit)) }.getOrNull() ?: return false
        val body = res.text.substring(res.replacedStart, res.replacedEnd)
        applyingSnippet = true
        try {
            val t = ed.text
            val a = t.indexer.getCharPosition(res.replacedStart)
            val b = t.indexer.getCharPosition(res.replacedEnd - body.length + (idx - res.replacedStart).coerceAtLeast(0))
            t.replace(a.line, a.column, b.line, b.column, body)
        } finally { applyingSnippet = false }
        val ns = SnippetSession(res.stops)
        ns.next() // the first stop is selected right now, so the next Tab must go to the second one
        snippetSession = ns
        selectRange(res.cursor, res.selectionEnd)
        if (res.stops.size <= 1 || ns.finished) snippetSession = null
        return true
    }

    /** Tab / Shift+Tab on a selection: every selected line moves one unit, and the selection follows them. */
    private fun indentSelection(ed: KpEditor, outdent: Boolean) {
        val t = ed.text
        val lo = minOf(ed.cursor.left, ed.cursor.right)
        val hi = maxOf(ed.cursor.left, ed.cursor.right)
        if (hi <= lo) return
        val src = t.toString()
        val e = if (outdent) IndentSelection.outdent(src, lo, hi, IndentStyle.unit)
                else IndentSelection.indent(src, lo, hi, IndentStyle.unit)
        val a = t.indexer.getCharPosition(e.replaceStart)
        val b = t.indexer.getCharPosition(e.replaceEnd)
        t.replace(a.line, a.column, b.line, b.column, e.replacement)
        selectRange(e.selStart, e.selEnd)
    }

    private fun scheduleLint() {
        handler.removeCallbacks(lintTask)
        handler.postDelayed(lintTask, 800)
    }

    private val lintExec = java.util.concurrent.Executors.newSingleThreadExecutor()
    @Volatile private var lintSeq = 0

    private val lintTask = Runnable {
        val ed = editor ?: return@Runnable
        val doc = docs.getOrNull(active) ?: return@Runnable
        if (doc.remote != null && RemoteLangs.forScope(doc.scope) != null) {   // the server's diagnostics are shown, see onServerDiagnostics
            val uri = lspUri(doc)
            val text = doc.content.toString()
            // Keep the server's copy in step with the typing: its next diagnostics arrive through onServerDiagnostics.
            Thread { try { clientFor(doc, false)?.let { lspSync(it, uri, text, lspLangId(doc)) } } catch (t: Throwable) { noteLspSyncFailure(uri, t) } }.start()
            val ds = lspDiags[uri]
            applyProblems(doc, ds?.map { Diag(it.range.start.line, it.range.start.character, if (it.severity == 1) 1 else 2, it.message, it.source, it.code, if (it.code == "E999") "parse" else null) } ?: emptyList())
            return@Runnable
        }
        val text = doc.content.toString()
        val scope = doc.scope
        // THE STAGED COPY FOLLOWS THE TYPING. Highlight reads the file, so a copy that matched the buffer only when the
        // tab opened would answer about text the user has since changed, and nothing on screen would say so. This is the
        // debounced path that already runs on every edit, so it costs one write per 800 ms of typing, not one per key.
        if (hasLspFor(doc)) Thread { try { clientFor(doc, false)?.let { lspSync(it, lspUri(doc), text, lspLangId(doc)) } } catch (t: Throwable) { noteLspSyncFailure(lspUri(doc), t) } }.start()
        val seq = ++lintSeq
        lintExec.execute {
            if (seq != lintSeq) return@execute
            val res = try { Diagnostics.check(text, scope) } catch (_: Throwable) { emptyList() }
            runOnUiThread {
                if (docs.getOrNull(active) !== doc || seq != lintSeq) return@runOnUiThread
                applyProblems(doc, res)
            }
        }
    }

    /** The project's definitions, read once from the files the folder scan already lists. */
    private var projectSymbols: List<ProjectSymbol> = emptyList()
    private var symbolsBuilt = false
    private var symbolsBuilding = false
    private var symbolsRetries = 0

    /**
     * Reads every file the workspace lists that the app has a grammar for, and keeps the definitions each one carries.
     *
     * WHY A SCAN AND NOT A REQUEST. workspace/symbol is Method Not Found on the server the app installs, and
     * documentSymbol answers one open file at a time, so a project-wide jump has to come from the files themselves.
     * The population is the tree's, not a list here: the files are what the folder scan found, the languages are the
     * ones [Syntax] already assigns to them, and a file whose language [SymbolIndex] has no patterns for is skipped
     * rather than guessed at.
     *
     * The folder scan fills the list in the background, so a first Ctrl+T right after opening a folder may find it
     * empty. That is a "not yet", not a "nothing": it says so and asks again rather than answering with zero symbols.
     */
    private fun ensureSymbolIndex() {
        if (symbolsBuilt || symbolsBuilding) return
        val ws = workspace ?: run { palInfo = "No folder open"; return }
        val files = ws.files
        if (files.isEmpty()) {
            if (ws.scanning && symbolsRetries < 30) {
                symbolsRetries++
                palInfo = "Listing files..."
                handler.postDelayed({ if (palMode == PalMode.SYMBOLS) ensureSymbolIndex() }, 1000)
            } else palInfo = "No files to read"
            return
        }
        symbolsBuilding = true
        palInfo = "Indexing symbols..."
        // A START LINE AS WELL AS A FINISH LINE. Reading a project is slow enough that "still building" and "never
        // started" look identical from a log, and one of those is a bug in the app while the other is a row that
        // waited too little. Both counts are derived: this one is how many files the folder scan offered, the one at
        // the end is how many of them were actually read.
        android.util.Log.i("KeyPort", "symbols index start files=" + files.size)
        Thread {
            val out = ArrayList<ProjectSymbol>()
            var scanned = 0
            for (e in files) {
                if (e.isDir) continue
                val scope = Syntax.scopeFor(e.name) ?: continue
                val lang = Syntax.languageName(scope, e.name)
                if (lang !in SymbolIndex.languages()) continue
                val bytes = try {
                    contentResolver.openInputStream(e.uri)?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) }
                } catch (_: Throwable) { null } ?: continue
                if (bytes.take(2000).any { it == 0.toByte() }) continue
                scanned++
                for (h in SymbolIndex.scan(lang, String(bytes))) out.add(ProjectSymbol(h.name, h.kind, e.path, e.uri, h.line))
            }
            val found = out.size
            val read = scanned
            runOnUiThread {
                projectSymbols = out
                symbolsBuilt = true
                symbolsBuilding = false
                // The app's own line, for the row that measures this: how many definitions in how many files, counted
                // from the scan rather than asserted anywhere.
                android.util.Log.i("KeyPort", "symbols index=$found files=$read")
                if (palMode == PalMode.SYMBOLS) {
                    palInfo = if (found == 0) "No symbols found" else "$found symbols in $read files"
                    updateMatches()
                }
            }
        }.start()
    }

    /**
     * The rows for a query, ranked by [FuzzySearch] over "name  path" so a name beats a path and a closer match beats a
     * shorter one. A blank query lists the index itself, which is why the cap below is the index's own size rather than
     * a number: what the user can pick is exactly what was found.
     */
    private fun symbolRows(q: String): List<PRow> {
        if (!symbolsBuilt) { if (!symbolsBuilding) ensureSymbolIndex(); return emptyList() }
        val labels = projectSymbols.map { it.name + "  " + it.path }
        val order = if (q.isBlank()) labels.indices.toList()
                    else FuzzySearch.filter(q, labels, labels.size).map { it.index }
        return order.map { i ->
            val s = projectSymbols[i]
            PRow(s.kind + " " + s.name + "  " + s.path + ":" + (s.line + 1)) {
                android.util.Log.i("KeyPort", "symbols open name=" + s.name + " path=" + s.path + " line=" + (s.line + 1))
                openAt(s.uri, s.line + 1)
            }
        }
    }

    /**
     * The sentence for an answer that carried no location, which is three different facts.
     *
     * The server answers [] when it has nowhere to send the caret, and the app used to say "No definition found" for
     * all of it. Three sentences is the honest shape, because a user acts differently on each: the symbol is not
     * defined, the file does not parse, or the document was never given to the server.
     *
     * WHAT THE PARSE SENTENCE CLAIMS AND WHAT IT DOES NOT. It reports a fact the app's own checker established - this
     * file does not parse, at this line - and it does not claim that the parse error is why the answer was empty. That
     * causal claim was made here once and is withdrawn: a probe that asked at a line the fixture did not have returned
     * empty, which looked like jedi giving up on the module, and asked at a line that exists the same files answer
     * normally. What is measured is only that an empty answer has more than one cause.
     *
     * The two facts needed are already in the app: the tab's own diagnostics say whether the file parses, and the
     * client knows whether it ever sent this document.
     */
    private fun sayNoAnswer(cl: LspClient, doc: Doc, uri: String, id: String, plain: String) {
        // THE SENTENCE HAS TO BE ABOUT THE BUFFER AS IT IS NOW, NOT AS THE LAST CHECKER RUN LEFT IT. The tab's list is
        // written by the debounced checker 800 ms after an edit, so a half-typed file asked about immediately still
        // carried the clean list from before the keystroke - and the user was told "No definition found" about a file
        // that does not parse, which is the wrong thing to say about their own code and reads as the tool not seeing it.
        // The cached list is used when it belongs to this document; when it carries no parse error, the current text is
        // checked once here. Every path that reaches this function is already off the UI thread, and the check only runs
        // for an answer that came back empty, which is the rare case.
        val cached = if (problemsDoc === doc) problems else emptyList()
        val d = NoAnswer.decide(cached, cl.isOpen(uri)) { Diagnostics.check(doc.content.toString(), doc.scope) }
        when (d.kind) {
            NoAnswer.Kind.PARSE -> say("lsp.parse", "This file does not parse: line " + ((d.parse?.line ?: 0) + 1) + ": " + (d.parse?.message ?: ""))
            NoAnswer.Kind.NOT_SENT -> say("lsp.notsent", "No answer: the language server was not given this document")
            NoAnswer.Kind.PLAIN -> say(id, plain)
        }
    }

    /**
     * Alt+F8 / Alt+Shift+F8: the next / previous problem in the open file, without opening the list.
     *
     * WHY A KEY AND NOT ONLY THE LIST. Ctrl+Shift+M lists the problems, and a list is the wrong shape for the loop
     * that fixing a file is: open it, read a row, jump, come back, open it again. The squiggles and the status-line
     * count already say there are problems; this is the step between them, and it is the one thing a keyboard user
     * does between two fixes.
     *
     * THE LIST IT WALKS IS THE TAB'S OWN, from both sources that already feed it: the app's checker (pyflakes, JSON,
     * brackets) for a local file, the language server's publishDiagnostics for a remote one. A tab whose list belongs
     * to another document is checked instead of stepped through, because jumping by another file's line numbers is
     * worse than not jumping.
     */
    private fun problemStep(forward: Boolean) {
        val ed = editor ?: return
        val doc = docs.getOrNull(active) ?: return
        val line = ed.cursor.leftLine
        val col = ed.cursor.leftColumn
        val dir = if (forward) "next" else "prev"
        if (problemsDoc !== doc) {
            scheduleLint()
            say("problems.pending", "Checking this file, press again")
            android.util.Log.i("KeyPort", "problems step=$dir result=pending caret=${line + 1}:${col + 1}")
            return
        }
        val st = Problems.next(problems, line, col, forward)
        if (st == null) {
            say("problems.none", "No problems in this file")
            android.util.Log.i("KeyPort", "problems step=$dir result=none caret=${line + 1}:${col + 1}")
            return
        }
        val d = st.diag
        val target = d.line.coerceIn(0, ed.text.lineCount - 1)
        val at = d.col.coerceIn(0, ed.text.getLineString(target).length)
        ed.setSelection(target, at)
        // The app's own line, for the row that measures this: which step, which problem of how many, where the caret
        // was sent and where it was. Severity is in it because "next" must not quietly skip a warning the list shows.
        android.util.Log.i("KeyPort", "problems step=$dir result=at at=${d.line + 1}:${d.col + 1} n=${st.ordinal}/${st.total} sev=${d.severity} caret=${line + 1}:${col + 1}")
        say("problems.step", "${st.ordinal} of ${st.total}: line ${d.line + 1}:${d.col + 1} ${d.message}")
    }

    /** Show [res] as squiggles in the editor and in the Problems list. UI thread. */
    private fun applyProblems(doc: Doc, res: List<Diag>) {
        // Squiggles go to every pane that shows this doc (same file in both split panes, or the other pane's doc).
        val targets = listOfNotNull(ed1, ed2).filter { it.tag === doc }.ifEmpty { listOfNotNull(editor).filter { docs.getOrNull(active) === doc } }
        if (targets.isEmpty()) return
        if (docs.getOrNull(active) === doc) { problems = res; problemsDoc = doc }
        for (ed in targets) {
        val c = io.github.rosemoe.sora.lang.diagnostic.DiagnosticsContainer()
        val t = ed.text
        for (d in res) {
            if (d.line >= t.lineCount) continue
            val line = t.getLineString(d.line)
            val col = d.col.coerceIn(0, line.length)
            var end = col
            while (end < line.length && (line[end].isLetterOrDigit() || line[end] == '_')) end++
            if (end == col) end = (col + 1).coerceAtMost(line.length)
            val a = t.getCharIndex(d.line, col)
            val b = t.getCharIndex(d.line, end)
            if (b > a) c.addDiagnostic(io.github.rosemoe.sora.lang.diagnostic.DiagnosticRegion(a, b,
                if (d.severity == 1) io.github.rosemoe.sora.lang.diagnostic.DiagnosticRegion.SEVERITY_ERROR else io.github.rosemoe.sora.lang.diagnostic.DiagnosticRegion.SEVERITY_WARNING))
        }
        ed.diagnostics = c
        }
    }

    private fun showText(title: String, text: String) {
        docs.add(Doc(null, title, text))
        active = docs.size - 1
    }

    /**
     * Git: Stage / Unstage Current File - the file in the active tab, not the whole tree, by the path relative to the
     * server folder git runs in ([repoRelativePath]). A local tab or a remote tab outside that folder is refused with a
     * message, never guessed at; the actual git command goes through [gitRun], the same door Stage All uses, so its
     * output (or failure words) opens as a document instead of a two-second toast.
     */
    private fun gitStageCurrent(unstage: Boolean) {
        val doc = docs.getOrNull(active) ?: run { say("git.stageCurrent", "No file is open"); return }
        val file = doc.remote ?: run { say("git.stageCurrent", "This tab is not a server file"); return }
        val root = remoteFs.cwd
        val rel = repoRelativePath(root, file) ?: run { say("git.stageCurrent", "This file is outside the server folder"); return }
        gitRun(if (unstage) "Unstage current file" else "Stage current file") {
            if (unstage) git.unstage(root, rel) else git.stage(root, rel)
        }
    }

    private fun gitRun(title: String, f: () -> String) {
        toast("$title...")
        Thread {
            try {
                // A LOCAL FOLDER NEEDS NO SERVER ROUND TRIP: gitDir() is already the folder, so the canon only runs
                // when there is no local folder and the server's cwd still has to be established.
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val out = f().ifBlank { "(no output)" }
                runOnUiThread { showText("git $title.txt", out) }
            } catch (e: Throwable) {
                // A failure opens the same kind of document a success does. A toast is two seconds long, cannot be
                // scrolled or copied, and in a keyboard flow it is gone before it is read - so the one thing the user
                // needs when a command fails (git's own sentence about why) was the one thing the screen never held.
                val git = e as? GitFailure
                val body = if (git != null) "git ${git.args} exited ${git.code}\n\n${git.words}" else (e.message ?: e.toString())
                // git's own first line goes into the log, because the document body is an editor buffer and nothing but a
                // human reads it: the row that covers this case has to be able to see that git spoke, not only that a tab
                // opened. One line, newlines folded, so a log reader can grep it.
                val said = git?.words?.lineSequence()?.firstOrNull { it.isNotBlank() }?.trim()?.replace('\n', ' ') ?: ""
                if (perfLog) android.util.Log.i("KeyPort", "git.failure title=$title kind=${if (git != null) "git" else "other"}" + (if (git != null) " args=${git.args} code=${git.code} words=$said" else ""))
                runOnUiThread { showText("git $title (failed).txt", body.ifBlank { "(no output)" }) }
            }
        }.start()
    }

    private fun shq(s: String) = "'" + s.replace("'", "'\\''") + "'"
    /**
     * Rewrite the last commit's message and say, in the document's own name, whether that rewrite is already published.
     *
     * The unpushed case is the ordinary one: the commit is local, the amend replaces it, nothing else changes. The
     * pushed case is the one that bites - the amend succeeds, the next push is refused as a non-fast-forward, and the
     * user has no way to connect the refusal to the amend they ran ten minutes earlier. So the title names the
     * consequence, and `--force-with-lease` rather than `--force` because a lease is what keeps a colleague's work from
     * being overwritten by this rewrite.
     */
    private fun amendLast(msg: String) {
        toast("Amend...")
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val ahead = gitNow().unpushedCount(gitDir())
                val out = gitNow().amend(gitDir(), msg)
                val pushed = ahead == 0
                // Debug builds only, same gate as the other diagnostics in this file. The row that covers the pushed
                // case reads this line rather than the document's title: a title is a tab label that a narrow screen
                // truncates, and a row that greps a truncated label would pass on a build that never said it.
                if (perfLog) android.util.Log.i("KeyPort", "git amend: already-pushed=$pushed ahead=${ahead ?: -1} needs=force-with-lease")
                val title = if (pushed) "git Amend (already pushed: pushing needs --force-with-lease).txt" else "git Amend.txt"
                runOnUiThread { showText(title, out.ifBlank { "(no output)" }) }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }


    /** The arm a branch delete carries: the branch warned about, and the commits the warning named (Arm). */
    private val branchArm = Arm()

    /**
     * Delete a local branch. The list is the local branches only: a remote branch is not this command's subject, and a
     * row that offered one would be offering a network write behind a word that says delete.
     */
    /**
     * Take the last commit back, keeping its content staged.
     *
     * Three outcomes, and the document names the one that happened rather than a success it cannot vouch for: `undone`
     * when HEAD moved, `root` when there is no commit before it (git refuses, and its own words are shown), `refused`
     * when HEAD did not move for any other reason. The published case carries the same warning amend does, because the
     * undo of a pushed commit leaves the branch behind its upstream and the next plain push is refused.
     */
    /** The arm a stash drop carries: the ref warned about, and the entry the warning showed (Arm). */
    private val stashArm = Arm()

    /**
     * Apply the newest stash and keep it.
     *
     * The document names which of the three happened - applied, conflict, refused - because a conflict leaves the tree
     * half-applied and "failed" would not say so. The log line carries the same three plus the stash count and whether
     * the tree changed, which is what the row reads: an apply that kept the stash and changed nothing is not an apply.
     */
    private fun stashApplyRun() {
        toast("Stash apply...")
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = gitDir()
                val (ok, out) = gitNow().stashApply(root)
                val count = gitNow().stashEntries(root).size
                val changed = gitNow().status(root).isNotEmpty()
                val result = when {
                    ok -> "applied"
                    out.contains("CONFLICT") -> "conflict"
                    else -> "refused"
                }
                if (perfLog) android.util.Log.i("KeyPort", "git.stash-apply result=$result count=$count tree=${if (changed) "changed" else "unchanged"}")
                runOnUiThread {
                    showText("git Stash apply ($result).txt",
                        out.ifBlank { "(no output)" } +
                            "\n\nThe stash is still in the list ($count entr${if (count == 1) "y" else "ies"}): apply keeps it, pop does not." +
                            (if (result == "conflict") "\nThe change did not apply cleanly: the tree is half-applied, and git's own message above names the file." else ""))
                }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    /** List the stashes and drop the one chosen, in two presses: a dropped stash is not in the list to try again. */
    private fun gitStashDrop() {
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val rows = gitNow().stashEntries(gitDir()).map { e -> PRow(e) { stashDropRun(e) } }
                runOnUiThread {
                    if (rows.isEmpty()) say("git.nostash", "No stashes")
                    else showList(rows, "Drop stash (Enter drops; a second press confirms)")
                }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun stashDropRun(entry: String) {
        toast("Drop stash...")
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = gitDir()
                val ref = gitNow().stashRef(entry)
                val before = gitNow().stashEntries(root).size
                if (!stashArm.holds(ref, listOf(entry))) {
                    stashArm.arm(ref, listOf(entry))
                    if (perfLog) android.util.Log.i("KeyPort", "git.stash-drop ref=$ref result=armed count=$before")
                    runOnUiThread {
                        showText("git Stash drop $ref (armed).txt",
                            "$entry\n\nNothing was dropped. Run Git: Stash Drop... and choose it again to drop it.\n" +
                                "A dropped stash is out of the list: it stays in the reflog for 90 days, and nothing in this app can put it back.")
                    }
                    return@Thread
                }
                stashArm.clear()
                val out = gitNow().stashDrop(root, ref)
                val after = gitNow().stashEntries(root).size
                val result = if (after < before) "dropped" else "refused"
                if (perfLog) android.util.Log.i("KeyPort", "git.stash-drop ref=$ref result=$result count=$after")
                runOnUiThread { showText("git Stash drop $ref ($result).txt", out.ifBlank { "(no output)" } + "\n\nStashes before: $before, after: $after.") }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun undoLastCommitRun() {
        toast("Undo last commit...")
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = gitDir()
                val ahead = gitNow().unpushedCount(root)
                val pushed = ahead == 0
                val hadParent = gitNow().hasParent(root)
                val before = gitNow().log(root, 1).firstOrNull()
                val (accepted, out) = gitNow().undoLastCommit(root)
                val after = gitNow().log(root, 1).firstOrNull()
                // refused covers both ways this can fail: git said no (a root commit, a lock, an index it will not touch),
                // or git said yes and HEAD did not move. The row reads this field in every case, so it is written in
                // every case - a field only filled on the happy path leaves the row blind exactly where it is needed.
                val result = when {
                    !accepted && !hadParent -> "root"
                    !accepted -> "refused"
                    before != null && after != null && before.hash == after.hash -> "refused"
                    else -> "undone"
                }
                if (perfLog) android.util.Log.i("KeyPort", "git.undo-commit result=$result pushed=$pushed ahead=${ahead ?: -1} now=${after?.hash?.take(8) ?: "none"}")
                val note = if (pushed) "\n\nThe commit this undid was already on the server. The branch is now one commit behind its upstream, and pushing it needs --force-with-lease." else ""
                val title = "git Undo last commit ($result${if (pushed) ": was pushed" else ""}).txt"
                runOnUiThread { showText(title, out.ifBlank { "(no output)" } + note) }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun gitDeleteBranch() {
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val rows = gitNow().branches(gitDir()).filter { !it.remote }.map { b -> PRow(b.name) { deleteBranchRun(b.name) } }
                runOnUiThread {
                    if (rows.isEmpty()) say("git.nobranches", "No local branches (not a git repo?)")
                    else showList(rows, "Delete branch (Enter deletes; git refuses the checked-out branch and an unmerged one)")
                }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    /**
     * One delete attempt. `-d` is the delete; when git refuses because the branch carries commits that are not merged
     * anywhere, the warning names them and the arm is taken, and the next attempt on the same branch with the same
     * commits uses `-D`. The document says what -D does and does not destroy: it removes the ref, and the commits stay
     * in the reflog, which is the difference between cleaning up a branch and losing work.
     */
    private fun deleteBranchRun(name: String) {
        toast("Delete branch $name...")
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = gitDir()
                val unmerged = gitNow().unmergedCommits(root, name).map { "${it.hash} ${it.subject}" }
                val upstream = gitNow().branchUpstream(root, name)
                val note = if (upstream != null) "\n\nThe branch tracked $upstream. Deleting it here removed the local ref only: the branch on the server is still there. Push the deletion (git push origin --delete $name) if that is what you meant." else ""
                if (unmerged.isNotEmpty() && !branchArm.holds(name, unmerged)) {
                    branchArm.arm(name, unmerged)
                    if (perfLog) android.util.Log.i("KeyPort", "git.branch-delete name=$name result=armed-unmerged unmerged=${unmerged.size} upstream=${upstream ?: "none"}")
                    runOnUiThread {
                        showText("git Delete branch $name (refused: not merged).txt",
                            "git branch -d refused $name: it carries ${unmerged.size} commit(s) that are not merged into HEAD.\n\n" +
                                unmerged.joinToString("\n") +
                                "\n\nNothing was deleted. Run Git: Delete Branch... and choose $name again to delete it with -D.\n" +
                                "The commits are not destroyed yet: the ref is gone and they are unreachable, and git keeps unreachable objects until it prunes them - 30 days by default, not 90, and an aggressive gc or a prune can take them sooner.\n\n" + "To put the branch back before that:\n" + unmerged.joinToString("\n") { "git branch " + name + " " + it.substringBefore(' ') } + "\n" + note)
                    }
                    return@Thread
                }
                val force = unmerged.isNotEmpty()
                branchArm.clear()
                val out = gitNow().deleteBranch(root, name, force)
                val still = gitNow().branchExists(root, name)
                val result = if (still) "refused" else if (force) "deleted-force" else "deleted"
                if (perfLog) android.util.Log.i("KeyPort", "git.branch-delete name=$name result=$result unmerged=${unmerged.size} upstream=${upstream ?: "none"}")
                runOnUiThread { showText("git Delete branch $name ($result).txt", out.ifBlank { "(no output)" } + note) }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun gitBranches() {
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val bs = gitNow().branches(gitDir())
                val localNames = bs.filter { !it.remote }.map { it.name }.toSet()
                val rows = bs.filter { !(it.remote && it.name.substringAfter('/') in localNames) }.map { b ->
                    PRow((if (b.current) "* " else "  ") + b.name) {
                        if (b.remote) gitRun("checkout ${b.name}") { gitNow().checkoutTrack(gitDir(), b.name) }
                        else gitRun("checkout ${b.name}") { gitNow().checkout(gitDir(), b.name) }
                    }
                }
                runOnUiThread { if (rows.isEmpty()) say("git.nobranches", "No branches (not a git repo?)") else showList(rows, "Switch branch (Enter checks out)") }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun gitDiscard() {
        val path = docs.getOrNull(active)?.remote ?: run { toast("Open a server file first"); return }
        promptInput("Type yes to discard ALL uncommitted changes in ${path.substringAfterLast('/')}") { ans ->
            if (!ans.trim().equals("yes", ignoreCase = true)) { toast("Cancelled"); return@promptInput }
            Thread {
                try {
                    val root = repoRootOf(gitExec(toplevelCommand(path.substringBeforeLast('/'))))
                    if (root == null) { runOnUiThread { toast("Not in a git repo") }; return@Thread }
                    val rel = path.removePrefix(root).trimStart('/')
                    val inHead = gitExec("git -C ${shq(root)} cat-file -e ${shq("HEAD:" + rel)} 2>/dev/null; echo $?").trim().endsWith("0")
                    val out = gitNow().discard(root, path, !inHead)
                    runOnUiThread { toast(if (out.isBlank()) (if (inHead) "Discarded. Close and reopen the tab to reload." else "New file removed (it was not in HEAD).") else out.take(120)) }
                } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
            }.start()
        }
    }

    private fun gitLogList() {
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val cs = gitNow().log(gitDir(), 60)
                val rows = cs.map { c -> PRow("${c.hash.take(8)} ${c.date} ${c.author}: ${c.subject}") { gitRun("show ${c.hash.take(8)}") { gitNow().show(gitDir(), c.hash) } } }
                runOnUiThread { if (rows.isEmpty()) say("git.nocommits", "No commits (not a git repo?)") else showList(rows, "${rows.size} commits (Enter shows the commit)") }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private var gitMarksOn = true
    /**
     * Debug builds only: the git-mark perf lines QA reads (GIT-WRAP-PERF-ABS); a release build never logs.
     *
     * `by lazy` is load-bearing, not style. A property initializer runs in the constructor, and an Activity is
     * constructed before attachBaseContext, so `applicationInfo` here has no base context: the eager version threw
     * "Cannot invoke Context.getApplicationInfo() because this.mBase is null" in MainActivity.<init> and took five
     * unit tests red with it (run 47712793650 on 955834a48), and the same ordering holds on device, where it would
     * have crashed every launch. It compiled, and the tests it touched passed; only a census that constructs the
     * real Activity saw it. Read after attach: both readers are inside scheduleGitMarks, which runs once the
     * activity is up.
     */
    private val perfLog by lazy { (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0 }

    /** Recompute the gutter marks of a remote file against its HEAD text, shortly after the last edit. */
    private fun scheduleGitMarks(ed: KpEditor) {
        val doc = ed.tag as? Doc ?: return
        val path = docGitPath(doc) ?: return
        if (!gitMarksOn) { if (ed.gitMarks.isNotEmpty()) ed.gitMarks = emptyList(); return }
        val seq = ed.gitSeq.incrementAndGet()
        ed.postDelayed({
            if (seq != ed.gitSeq.get() || ed.tag !== doc) return@postDelayed
            val snapshot = ed.text.toString()
            Thread {
                try {
                    synchronized(doc) {   // a second schedule waits for the load instead of seeing a null base
                        if (doc.gitBaseState == 0) {
                            doc.gitBaseState = 1
                            doc.gitBase = loadGitBase(path)
                            doc.gitBaseState = 2
                        }
                    }
                    val base = doc.gitBase ?: run { runOnUiThread { ed.gitMarks = emptyList(); ed.invalidate() }; return@Thread }
                    val newLines = GitBaseText.lines(snapshot)
                    // Debug builds only: GIT-WRAP-PERF-ABS reads the diff cost from this line instead of timing the screen.
                    val pt0 = if (perfLog) System.nanoTime() else 0L
                    val marks = LineDiff.hunks(base, newLines)
                    if (perfLog) android.util.Log.d("KpPerf", "perf: gitmarks lines=${newLines.size} diffMs=${(System.nanoTime() - pt0) / 1_000_000}")
                    runOnUiThread { if (seq == ed.gitSeq.get() && ed.tag === doc) { ed.gitMarks = marks; ed.invalidate() } }
                } catch (_: Throwable) { doc.gitBaseState = 0 }
            }.start()
        }, 350)
    }

    /** `git show HEAD:file` split in lines; empty for a file git does not know yet (every line shows as added); null outside a repo. */
    private fun loadGitBase(path: String): List<String>? {
        val dir = path.substringBeforeLast('/')
        val root = repoRootOf(gitExec(toplevelCommand(dir)))
        if (root == null) return null
        val rel = path.removePrefix(root.trimEnd('/') + "/")
        val inHead = gitExec("git -C ${shq(root)} cat-file -e ${shq("HEAD:$rel")} 2>/dev/null; echo KPRC=$?").contains("KPRC=0")
        if (!inHead) return emptyList()
        val out = gitExec("git -C ${shq(root)} show ${shq("HEAD:$rel")} 2>/dev/null")
        return GitBaseText.lines(out)
    }

    private fun toggleGitMarks() {
        gitMarksOn = !gitMarksOn
        toast(if (gitMarksOn) "Git gutter marks on" else "Git gutter marks off")
        listOfNotNull(ed1 as? KpEditor, ed2 as? KpEditor).forEach { if (!gitMarksOn) { it.gitMarks = emptyList(); it.invalidate() } else scheduleGitMarks(it) }
    }

    /** Git: Diff View. HEAD's side is the copy git has, from whichever side owns the open folder. */
    private fun openDiffView() {
        val doc = docs.getOrNull(active) ?: return
        val path = docGitPath(doc)
        if (path == null) {
            toast(if (isLocalFolder()) "Diff needs a file inside the folder on this device; this tab is not one"
                    else "Diff needs a file from the server folder")
            return
        }
        // Opening a diff while one is open replaces the state, and the state owns a worker: without this the previous
        // pane's worker keeps running until the process dies. Compare, go back, compare another file is the normal
        // workflow, so this is the site that leaks most often, not the close.
        diffView?.dispose()
        diffView = DiffViewState(doc.name, path, head = { remoteHead(path) }, buffer = { doc.content.toString() })
    }

    /**
     * R11a: the diff route with one file's hunks, opened from the git panel row or the git palette row with
     * Ctrl+Enter. Enter in the pane stages the change block under the view, and unstages it when the file's changes
     * are already staged.
     *
     * The pane diffs the side `git add` is about: the working tree against the index when staging (the diff
     * [GitRemote.unstagedHunks] numbers, and the one `git add -p` shows), the index against HEAD when unstaging.
     * Diffing HEAD instead would put blocks on screen that no hunk index matches as soon as a file is half staged,
     * and staging the wrong hunk is worse than staging none.
     */
    private fun openHunkDiff(path: String, staged: Boolean) {
        val full = if (path.startsWith("/")) path else gitDir().trimEnd('/') + "/" + path
        val dir = full.substringBeforeLast('/')
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = repoRootOf(gitExec(toplevelCommand(dir)))
                if (root == null) { runOnUiThread { toast("Not in a git repo") }; return@Thread }
                val rel = full.removePrefix(root.trimEnd('/') + "/")
                val name = full.substringAfterLast('/')
                // A FILE IN NEITHER THE INDEX NOR HEAD IS THE ONE CASE `git diff` ANSWERS WITH NOTHING. Its change
                // blocks could not be staged or discarded from this pane at all, and the only route left was Git: Stage
                // All, which stages everything. `git add -N` makes it a real one-hunk diff; it runs lazily, on the key
                // press rather than when the pane opens, so a reader who only looks at a new file's diff does not change
                // its git status - and it is undone if the action the user asked for then fails, because a failed press
                // must not leave the index changed behind it.
                val inIndex = gitNow().indexText(root, rel) != null
                val inHead = gitExec("git -C ${shq(root)} cat-file -e ${shq("HEAD:$rel")} 2>/dev/null; echo KPRC=$?").contains("KPRC=0")
                val isNew = GitPatch.needsIntentAdd(inIndex, inHead)
                fun withHunks(): Pair<List<GitHunk>, Boolean> {
                    val first = gitNow().unstagedHunks(root, rel)
                    if (first.isNotEmpty() || !isNew) return first to false
                    runCatching { gitNow().addIntent(root, rel) }
                    return gitNow().unstagedHunks(root, rel) to true
                }
                fun undoIntent(added: Boolean) { if (added) runCatching { gitNow().resetPath(root, rel) } }
                val state = if (!staged) DiffViewState(
                    "$name  stage a hunk", rel,
                    head = { gitNow().indexText(root, rel)?.let { DiffBase.Text(it) } ?: DiffBase.NotInHead },
                    buffer = { gitRead(full, uriFor(full)) },
                    applyBlock = { line ->
                        val (hs, added) = withHunks()
                        val i = GitPatch.hunkIndexForNewLine(hs, line)
                        if (i == null) { undoIntent(added); "no unstaged hunk at line $line" } else {
                            val r = try { gitNow().stageHunks(root, rel, setOf(i)) } catch (e: Throwable) { undoIntent(added); throw e }
                            // git refusing without throwing is still a failed press: the intent-to-add must not stay.
                            if (added && r.startsWith("no hunk")) undoIntent(added)
                            runOnUiThread { gitTick++ }
                            r
                        }
                    },
                    applyVerb = "stage",
                    discardBlock = { line ->
                        val (hs, added) = withHunks()
                        val i = GitPatch.hunkIndexForNewLine(hs, line)
                        if (i == null) { undoIntent(added); "no unstaged hunk at line $line" } else {
                            val r = try { gitNow().discardHunks(root, rel, setOf(i)) } catch (e: Throwable) { undoIntent(added); throw e }
                            if (added && r.startsWith("no hunk")) undoIntent(added)
                            runOnUiThread { gitTick++ }
                            r
                        }
                    },
                    discardLabel = if (isNew) name else null,
                    // Line-level staging: the index content is built from the pane's own two sides (the index text and the
                    // file on disk) with only the marked lines taken from the buffer, then written with hash-object and
                    // update-index. There is no patch to get wrong, so a press stages exactly the marked lines - and a
                    // press with nothing marked never reaches here, because the pane stages the block under the view.
                    // AN ANONYMOUS FUNCTION WITH AN EXPLICIT RETURN TYPE DOES NOT RETURN ITS LAST EXPRESSION, and this
                    // one did not: `r` on the last line returned nothing and the whole module failed to compile with
                    // "missing return statement". The two lambdas above are not this shape - a lambda's last
                    // expression is its value - which is exactly why the difference is invisible until the compiler
                    // says so. The type stays explicit so the early return below keeps working.
                    applyLines = fun(add: Set<Int>, del: Set<Int>): String {
                        val base = gitNow().indexText(root, rel) ?: ""
                        val work = gitRead(full, uriFor(full))   // throws on a failed read; the pane's thread turns that into the footer
                        val content = GitStage.stagedContent(base, work, add, del)
                        if (content == base) return "nothing marked to stage"
                        val r = gitNow().stageLines(root, rel, content)
                        runOnUiThread { gitTick++ }
                        return r   // an anonymous fun with an explicit return type returns nothing implicitly: `r` alone was the error
                    },
                ) else DiffViewState(
                    "$name  unstage a hunk", rel,
                    head = { remoteHead(full) },
                    buffer = { gitNow().indexText(root, rel) ?: "" },
                    applyBlock = { line ->
                        val hs = gitNow().stagedHunks(root, rel)
                        val i = GitPatch.hunkIndexForNewLine(hs, line)
                        val r = if (i == null) "no staged hunk at line $line" else gitNow().unstageHunks(root, rel, setOf(i))
                        runOnUiThread { gitTick++ }
                        r
                    },
                    applyVerb = "unstage",
                )
                runOnUiThread { diffView = state }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    /**
     * HEAD's text for [path], as [DiffBase] answers it, from whichever side owns the open folder.
     *
     * Runs off the UI thread, so it may block on the session - and on a device folder it reads the device's own git, so
     * the diff a local tab shows is the diff of the file it is editing.
     */
    private fun remoteHead(path: String): DiffBase {
        val dir = path.substringBeforeLast('/')
        val root = repoRootOf(gitExec(toplevelCommand(dir)))
        if (root == null) return DiffBase.Unavailable("Not a git repository: $dir")
        val rel = path.removePrefix(root.trimEnd('/') + "/")
        val inHead = gitExec("git -C ${shq(root)} cat-file -e ${shq("HEAD:$rel")} 2>/dev/null; echo KPRC=$?").contains("KPRC=0")
        if (!inHead) return DiffBase.NotInHead
        if (gitExec("git -C ${shq(root)} diff --numstat HEAD -- ${shq(rel)} 2>/dev/null").trim().startsWith("-\t")) return DiffBase.Binary
        return DiffBase.Text(gitExec("git -C ${shq(root)} show ${shq("HEAD:$rel")} 2>/dev/null"))
    }

    private fun gitHunks() {
        val doc = docs.getOrNull(active) ?: run { toast("Hunks: no file is open"); return }
        val path = docGitPath(doc) ?: run {
            toast(if (isLocalFolder()) "Hunks: this tab is not a file inside the folder on this device"
                  else "Open a server file first")
            return
        }
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root = repoRootOf(gitExec(toplevelCommand(path.substringBeforeLast('/'))))
                if (root == null) { runOnUiThread { toast("Not in a git repo") }; return@Thread }
                val hs = gitNow().hunks(root, path)
                val rows = hs.map { h ->
                    val tag = when (h.kind) { 'a' -> "added ${h.newCount}"; 'd' -> "deleted ${h.oldCount}"; else -> "changed ${h.newCount}" }
                    PRow("line ${h.newStart}: $tag") { openRemote(path, h.newStart) }
                }
                runOnUiThread { if (rows.isEmpty()) say("git.nochanges", "No changes vs HEAD") else showList(rows, "${rows.size} changed hunks (Enter jumps)") }
            } catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    /**
     * Blame for the caret's line, ON A SURFACE AND NOT IN A TOAST. A toast is not in the accessibility tree: no dump
     * carries it, so no row can assert it, and a reader who looks away for a second loses it. The hover panel is the
     * app's existing dismissible text surface - a Text node in the hierarchy, closed with Esc, multi-line when the text
     * wraps - so the hash, the author, the date and the summary stay on screen until they are dismissed or replaced.
     *
     * The refusals move here too, for the same reason: a row that asks for blame on a buffer that is not a server file
     * has to be able to read why it got nothing, and a toast cannot say it.
     */
    private fun gitBlame() {
        val path = docs.getOrNull(active)?.let { docGitPath(it) } ?: run {
            android.util.Log.i("KeyPort", "git.blame result=notremote")
            hoverText = if (isLocalFolder()) "Blame: this tab is not a file inside the folder on this device"
                        else "Blame: open a server file first"
            return
        }
        val line = (editor?.cursor?.leftLine ?: 0) + 1
        Thread {
            try {
                val root = repoRootOf(gitExec(toplevelCommand(path.substringBeforeLast('/'))))
                if (root == null) {
                    android.util.Log.i("KeyPort", "git.blame line=$line result=notrepo")
                    runOnUiThread { hoverText = "Blame: not in a git repository" }
                    return@Thread
                }
                val b = gitNow().blameLine(root, path, line)
                runOnUiThread {
                    if (b == null) {
                        android.util.Log.i("KeyPort", "git.blame line=$line result=none")
                        hoverText = "No blame for line $line"
                    } else {
                        // One line of machine-readable outcome beside the text, so a row can tell a fresh blame from a
                        // panel that simply still shows the last one.
                        android.util.Log.i("KeyPort", "git.blame line=$line result=ok hash=${b.hash} author=${b.author} date=${b.date}")
                        hoverText = buildString {
                            append("blame ${b.hash}  ${b.author}")
                            if (b.date.isNotEmpty()) append("  ").append(b.date)
                            if (b.summary.isNotEmpty()) append("\n").append(b.summary)
                        }
                    }
                }
            } catch (e: Throwable) {
                android.util.Log.i("KeyPort", "git.blame line=$line result=failed error=${e.message}")
                runOnUiThread { hoverText = "Blame failed: ${e.message}" }
            }
        }.start()
    }

    private fun loadGit(keepSel: Int = 0) {
        palInfo = "Reading git status..."
        Thread {
            try {
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val root0 = repoRootOf(gitExec(toplevelCommand(gitDir())))
                if (root0 == null) { runOnUiThread { palInfo = "Not a git repo: ${gitDir()} (browse to it with Ctrl+Shift+R)" }; return@Thread }
                gitRoot = root0
                val br = gitNow().branch(gitDir())
                // The divergence, from one command, beside the branch: "0 ahead / 2 behind" is the sentence that decides
                // between pull and push, and a branch with no upstream says so instead of claiming 0 and 0.
                val ab = gitNow().aheadBehind(gitDir())
                val abText = if (ab == null) ", no upstream" else ", ${ab.second} ahead / ${ab.first} behind"
                var skipped = emptyList<String>()
                val ch = gitNow().status(gitDir()) { skipped = it }
                val rows = ch.map { c ->
                    PRow("${c.code} ${c.path}", true,
                        run = {
                            Thread {
                                val said = try {
                                    if (c.isStaged && c.code[1] == ' ') gitNow().unstage(gitRoot, c.path) else gitNow().stage(gitRoot, c.path)
                                } catch (t: Throwable) { "Failed: ${t.message}" }
                                val sel = paletteSel
                                runOnUiThread { loadGit(sel); sayIfFailed(said) }
                            }.start()
                        },
                        alt = { openHunkDiff(c.path, c.isStaged) },
                    )
                }
                runOnUiThread { palRows = rows; paletteSel = keepSel.coerceIn(0, (rows.size - 1).coerceAtLeast(0)); palInfo = "branch $br, ${ch.size} changes" + abText + "  (Enter stages/unstages the file, Ctrl+Enter stages one hunk)" + (if (skipped.isEmpty()) "" else "  -  git printed ${skipped.size} line(s) that are not file entries: ${skipped.first()}") }            } catch (e: Throwable) { runOnUiThread { palInfo = "Failed: ${e.message}" } }
        }.start()
    }

    private fun runRemoteGrep() {
        val q = query
        if (q.isEmpty()) return
        try { ProjectReplace.compile(q, searchOpts()) } catch (e: ProjectReplace.BadPattern) { palInfo = "Bad pattern: ${e.message}"; return }
        searchedQuery = q
        palInfo = "Searching ${remoteFs.cwd} ..."
        palRows = emptyList()
        Thread {
            try {
                if (remoteFs.cwd.isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val esc = q.replace("'", "'\\''")
                // -P (PCRE) is missing from BusyBox and macOS grep: fall back to -E and say so, instead of showing "No results".
                val pcre = useRegex && remoteFs.exec("sh -c " + shq("echo x | grep -P x >/dev/null 2>&1; echo \$?")).trim().lineSequence().lastOrNull() == "0"
                val mode = if (!useRegex) "-F" else if (pcre) "-P" else "-E"
                val note = if (useRegex && !pcre) " (grep -P is not available on this server, using -E)" else ""
                val out = remoteFs.exec("grep -rIn $mode${if (wholeWord && !useRegex) " -w" else ""} ${if (caseSens) "" else "-i"} --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=__pycache__ -m 5 -- '$esc' ${shq(remoteFs.cwd)} 2>/dev/null | head -80")
                val rows = out.lines().mapNotNull { l ->
                    val m = Regex("^(.*?):(\\d+):(.*)$").find(l) ?: return@mapNotNull null
                    val f = m.groupValues[1]; val ln = m.groupValues[2].toIntOrNull() ?: return@mapNotNull null
                    PRow("${f.removePrefix(remoteFs.cwd).trimStart('/')}:$ln  ${m.groupValues[3].trim().take(70)}") { openRemote(f, ln) }
                }
                runOnUiThread { if (searchedQuery == q) { palRows = rows; paletteSel = 0; palInfo = (if (rows.isEmpty()) "No results" else "${rows.size} results") + note } }
            } catch (e: Throwable) { runOnUiThread { palInfo = "Failed: ${e.message}" } }
        }.start()
    }

    private var inputAllowEmpty = false
    private var inputFlags = false
    private var inputNoTrim = false
    /** Where focus goes when an input prompt is submitted or cancelled: the tree for tree prompts, so the user keeps navigating it. */
    private var inputReturn = Focus.EDITOR
    /** Pane a palette returns to on Esc (terminal when a terminal chord opened it, else the editor). */
    private var palReturn = Focus.EDITOR

    private fun promptInput(label: String, preset: String = "", allowEmpty: Boolean = false, noTrim: Boolean = false,
                            selectPreset: Boolean = false, action: (String) -> Unit) {
        inputAllowEmpty = allowEmpty
        inputNoTrim = noTrim
        inputReturn = Focus.EDITOR
        inputPrompt = label
        inputAction = action
        palMode = PalMode.INPUT
        query = preset
        // A PROMPT THAT APPENDS TO A VALUE THE USER DID NOT TYPE OPENS ITS PRESET SELECTED, AND THAT IS NOT THE DEFAULT.
        // The key handler below appends unless querySelected is set (paletteKey: `query = (if (querySelected) "" else
        // query) + t`), so a prompt whose preset is a starting point - a folder path the user means to replace - took
        // the typed path and concatenated it onto the open folder: /storage/emulated/0/Documents/localfix plus a typed
        // /sdcard/Documents/localfix. treeUriForPath accepts the result because it begins with an accepted prefix, the
        // document id does not exist, and documentsui opens the last-used folder instead - a wrong folder with no error,
        // which is why it went unnoticed. A rename prompt is the other case: there the preset is the name being edited,
        // so it stays unselected and typing appends to it. Both are right; the flag is how the caller says which it has.
        querySelected = selectPreset && preset.isNotEmpty()
        palRows = emptyList()
        palInfo = ""
        paletteSel = 0
        focus = Focus.PALETTE
    }

    private fun remoteSelected(): Pair<String, Boolean>? {
        val label = palRows.getOrNull(paletteSel)?.label ?: return null
        if (label == "../") return null
        val isDir = label.endsWith("/")
        val base = remoteFs.cwd
        return ((if (base.endsWith("/")) base else "$base/") + label.trimEnd('/')) to isDir
    }

    private fun remoteOp(done: String, f: () -> Unit) {
        Thread {
            try { f(); runOnUiThread { toast(done); openPalette(PalMode.REMOTE) } }
            catch (e: Throwable) { runOnUiThread { toast("Failed: ${e.message}") } }
        }.start()
    }

    private fun remoteKey(event: KeyEvent): Boolean {
        val base = remoteFs.cwd.let { if (it.endsWith("/")) it else "$it/" }
        when {
            event.isCtrlPressed && event.isShiftPressed && event.keyCode == KeyEvent.KEYCODE_N ->
                promptInput("New folder") { n -> remoteOp("Folder created") { remoteFs.mkdir(base + n) } }
            event.isCtrlPressed && event.keyCode == KeyEvent.KEYCODE_N ->
                promptInput("New file") { n -> remoteOp("File created") { remoteFs.create(base + n) } }
            event.keyCode == KeyEvent.KEYCODE_F2 -> remoteSelected()?.let { (p, _) ->
                promptInput("Rename to", p.substringAfterLast('/')) { n -> remoteOp("Renamed") { remoteFs.rename(p, base + n) } }
            }
            event.keyCode == KeyEvent.KEYCODE_FORWARD_DEL -> remoteSelected()?.let { (p, d) ->
                promptInput("Delete ${p.substringAfterLast('/')}? type y") { a -> if (a == "y") remoteOp("Deleted") { remoteFs.remove(p, d) } }
            }
            else -> return false
        }
        return true
    }

    private fun searchOpts() = SearchOpts(useRegex, caseSens, wholeWord)
    private fun flagsLabel() = (if (caseSens) " [Aa]" else " [aa]") + (if (useRegex) " [.*]" else "") +
        (if (wholeWord) " [ab]" else "") + "  Alt+C case, Alt+R regex, Alt+W word"

    /**
     * Search: Find in Files in This File's Folder - the same project search limited to the folder the open file lives
     * in, for the moment a reader knows where the token is but not which file. The folder comes from the open tab's own
     * path ([DocPath.full]), the query from the find bar (there is nothing to type a query into from the palette, and
     * the field is one Enter away), and the scope is held in [searchScope] until the plain Find in Files clears it. No
     * file, no path or an empty find bar is refused with a message.
     */
    private fun searchInThisFolder() {
        val doc = docs.getOrNull(active) ?: run { say("search.inFolder", "No file is open"); return }
        val path = DocPath.full(doc.uri?.toString(), doc.name)
        if (path.isEmpty() || !path.contains('/')) { say("search.inFolder", "This tab has no folder to search"); return }
        if (findText.isEmpty()) { say("search.inFolder", "Type the query in the find bar first (Ctrl+F)"); return }
        searchScope = path.substringBeforeLast('/')
        openPalette(PalMode.SEARCH)
        query = findText
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    /**
     * Search: Replace in Files in This File's Folder - the folder replace limited to the folder the open file lives in,
     * the replace-side twin of Find in Files in This File's Folder: the same [searchScope] the plan builder filters by,
     * set here from the open tab's path and cleared by every other replace entry point so a plain Replace in Files is
     * never silently narrowed. Local only - a remote replace runs grep in the server's working directory and has no
     * local folder to scope to. No file, no folder or an empty find bar is refused.
     */
    private fun replaceInThisFolder() {
        val doc = docs.getOrNull(active) ?: run { say("search.replaceInFolder", "No file is open"); return }
        val path = DocPath.full(doc.uri?.toString(), doc.name)
        if (path.isEmpty() || !path.contains('/')) { say("search.replaceInFolder", "This tab has no folder to replace in"); return }
        if (findText.isEmpty()) { say("search.replaceInFolder", "Type the query in the find bar first (Ctrl+F)"); return }
        searchScope = path.substringBeforeLast('/')
        startReplace(false)
    }

    /**
     * Search: Find in Files Matching a Pattern... - the project search narrowed to the files whose NAME matches a glob
     * (`*.py`, `test_?.sh`), for the moment a reader knows the token is in the Python and not in the lock file. The
     * pattern is asked for, the query comes from the find bar, and the filter is held in [searchNameFilter] until the
     * plain Find in Files clears it - so nothing is silently narrowed later. An empty pattern or an empty find bar is
     * refused.
     */
    private fun searchInFilesMatching() {
        if (findText.isEmpty()) { say("search.inPattern", "Type the query in the find bar first (Ctrl+F)"); return }
        promptInput("file name pattern, e.g. *.py") { glob ->
            val g = glob.trim()
            if (g.isEmpty()) { say("search.inPattern", "A pattern is needed, e.g. *.py"); return@promptInput }
            searchScope = null
            searchNameFilter = g
            openPalette(PalMode.SEARCH)
            query = findText
            paletteSel = 0
            searchedQuery = ""
            runSearch()
        }
    }

    /**
     * Search: Find in Files Again - re-run the last project search without retyping the query, for the moment a reader
     * has edited one of the hits and wants the list again. The query is [searchedQuery], the one the last run actually
     * used, and the scope and name filter are left as they are so the repeat is the same search; nothing has run yet is
     * refused with a message rather than opening an empty palette.
     */
    private fun searchAgain() {
        val q = searchedQuery
        if (q.isEmpty()) { say("search.again", "No search to repeat"); return }
        openPalette(PalMode.SEARCH)
        query = q
        paletteSel = 0
        searchedQuery = ""
        runSearch()
    }

    private fun runSearch() {
        val ws = workspace ?: run { palInfo = "No folder open"; return }
        val q = query
        if (q.isEmpty()) return
        val re = try { ProjectReplace.compile(q, searchOpts()) } catch (e: ProjectReplace.BadPattern) { palInfo = "Bad pattern: ${e.message}"; return }
        searchedQuery = q
        palInfo = "Searching..."
        palRows = emptyList()
        Thread {
            val hits = ArrayList<PRow>()
            val scope = searchScope
            val glob = searchNameFilter
            val files = ws.files
                .filter { scope == null || it.path.startsWith(scope) }
                .filter { glob == null || GlobMatch.matches(it.path.substringAfterLast('/'), glob) }
            for (e in files) {
                if (hits.size >= 60) break
                try {
                    val text = contentResolver.openInputStream(e.uri)?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) } ?: continue
                    if (text.take(2000).any { it == 0.toByte() }) continue
                    for ((ln, prev) in ProjectReplace.matchLines(String(text), re, 60 - hits.size)) {
                        hits.add(PRow("${e.path}:$ln  $prev") { openAt(e.uri, ln) })
                    }
                } catch (_: Exception) {
                }
            }
            runOnUiThread {
                if (searchedQuery == q) {
                    lastSearchLines = hits.map { it.label }
                    palRows = hits
                    paletteSel = 0
                    palInfo = (if (hits.isEmpty()) "No results in ${files.size} files" else "${hits.size} results") + flagsLabel()
                }
            }
        }.start()
    }

    // ---- Replace in files (R09) ----
    private val undoStore by lazy { ReplaceUndo(java.io.File(filesDir, "replace-undo")) }
    private var planFind = ""
    private var planRepl = ""
    private var planRemote = false

    private fun startReplace(remote: Boolean) {
        if (!remote && workspace == null) { toast("Open a folder first (Ctrl+Shift+O)"); return }
        planRemote = remote
        inputFlags = true
        // A selection is the search text, the same rule the in-file find follows (openFind), and it wins over any
        // remembered search text: what the user has hold of in the editor is what they meant to act on. The folder
        // prompt is one line, so a selection with a line break in it is not used rather than searched for as something
        // the user never saw (ProjectReplace.selectionForFind holds those rules). The text starts selected so the
        // first keystroke replaces it. The replace field that follows is opened empty on purpose, never pre-filled.
        val raw = editor?.cursor?.let { c -> if (c.isSelected) editor?.text?.substring(c.left, c.right) else null }
        logSaid("replace.sel", "chars=${raw?.length ?: 0}")
        val sel = ProjectReplace.selectionForFind(raw)
        logSaid("replace.fromsel", "chars=${sel.length} text=$sel")
        promptInput("Find in ${if (remote) "server folder" else "folder"}", sel, noTrim = true) { f ->
            planFind = f
            promptInput("Replace with (empty deletes, \\n newline, \\t tab, \$1 group in regex mode only)", allowEmpty = true) { r ->
                planRepl = r
                buildPlan()
            }
        }
        // Set after the prompt opens, not inside it: the prompt's own lambda runs on Enter, long after the first
        // keystroke. A selected preset is what makes typing replace the selection instead of appending to it.
        querySelected = sel.isNotEmpty()
    }

    /**
     * The same folder replace as last time, without asking for the two strings again.
     *
     * planFind and planRepl already hold the last pair; every entry point asked for them again, so a user who replaced,
     * went to look at a file (which closes the plan) and came back had to retype both. A command rather than a prefill
     * on Ctrl+Shift+H: that prompt's emptiness with nothing selected is what the find-from-selection control row
     * asserts, and filling it from the last search would make that row a lie.
     */
    private fun repeatReplace() {
        if (planFind.isEmpty()) { say("replace.none", "No replace to repeat"); return }
        logSaid("replace.again", "find=${planFind.length} repl=${planRepl.length} remote=$planRemote")
        buildPlan()
    }

    private fun buildPlan() {
        val o = searchOpts()
        val re = try { ProjectReplace.compile(planFind, o) } catch (e: ProjectReplace.BadPattern) { toast("Bad pattern: ${e.message}"); return }
        val remote = planRemote
        val find = planFind; val repl = planRepl
        toast("Searching files...")
        Thread {
            val changes = ArrayList<FileChange>()
            var skipped = 0
            try {
                if (!remote) {
                    val scope = searchScope
                    val planFiles = (workspace?.files ?: emptyList()).filter { scope == null || it.path.startsWith(scope) }
                    for (e in planFiles) {
                        if (changes.size >= 300) break
                        val raw = try { contentResolver.openInputStream(e.uri)?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) } } catch (_: Exception) { null }
                        if (raw == null) { skipped++; continue }
                        val dec = EncodingTools.decode(raw)
                        if (dec.info.binary || raw.take(2000).any { it == 0.toByte() } && dec.info.charset == "ISO-8859-1") { skipped++; continue }
                        val r = ProjectReplace.replaceAll(dec.text, re, repl, o) ?: continue
                        val (ln, smp) = ProjectReplace.sampleOf(dec.text, re, repl, o)
                        changes.add(FileChange(false, e.uri.toString(), e.path, dec.text, r.first, r.second, dec.info, 0L, ln, smp))
                    }
                } else {
                    if (remoteFs.cwd.isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                    val esc = find.replace("'", "'\\''")
                    val mode = if (o.regex) "-P" else "-F"
                    val ci = if (o.caseSensitive) "" else "-i"
                    val out = remoteFs.exec("grep -rIl $mode $ci --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=__pycache__ -- '$esc' ${shq(remoteFs.cwd)} 2>/dev/null | head -300")
                    for (path in out.lines().map { it.trim() }.filter { it.isNotEmpty() }) {
                        val (raw, size) = try { remoteFs.readBytes(path) } catch (_: Exception) { skipped++; continue }
                        if (size > ProjectReplace.MAX_FILE_BYTES) { skipped++; continue }
                        val dec = EncodingTools.decode(raw)
                        if (dec.info.binary) { skipped++; continue }
                        val r = ProjectReplace.replaceAll(dec.text, re, repl, o) ?: continue
                        val (ln, smp) = ProjectReplace.sampleOf(dec.text, re, repl, o)
                        val mt = runCatching { remoteFs.mtime(path) }.getOrDefault(0L)
                        changes.add(FileChange(true, path, path.removePrefix(remoteFs.cwd).trimStart('/'), dec.text, r.first, r.second, dec.info, mt, ln, smp))
                    }
                }
            } catch (e: ProjectReplace.BadPattern) {
                runOnUiThread { toast("Bad pattern: ${e.message}") }; return@Thread
            } catch (e: Throwable) {
                runOnUiThread { toast("Search failed: ${e.message}") }; return@Thread
            }
            runOnUiThread {
                if (changes.isEmpty()) { say("plan.nomatch", "No matches" + if (skipped > 0) " ($skipped files skipped: binary, huge or unreadable)" else ""); return@runOnUiThread }
                showPlan(changes, 0, skipped)
            }
        }.start()
    }

    private fun showPlan(changes: List<FileChange>, sel: Int, skipped: Int) {
        val inc = changes.filter { it.included }
        val rows = ArrayList<PRow>()
        rows.add(PRow("APPLY: ${inc.sumOf { it.count }} replacements in ${inc.size} files   (Enter)") { applyPlan(changes) })
        for (c in changes) {
            rows.add(PRow((if (c.included) "[x] " else "[ ] ") + "${c.label} (${c.count})  L${c.firstLine}: ${c.sample}", stay = true) {
                c.included = !c.included
                showPlan(changes, changes.indexOf(c) + 1, skipped)
            })
        }
        showList(rows, "Preview: Enter on a file toggles it, Enter on APPLY writes. Esc cancels." + if (skipped > 0) "  $skipped skipped" else "")
        paletteSel = sel.coerceIn(0, rows.size - 1)
        updateMatches()
        paletteSel = sel.coerceIn(0, rows.size - 1)
    }

    private fun applyPlan(changes: List<FileChange>) {
        val todo = changes.filter { it.included }
        if (todo.isEmpty()) { say("plan.nosel", "Nothing selected"); return }
        toast("Replacing in ${todo.size} files...")
        Thread {
            val done = ArrayList<ReplaceUndo.Entry>()
            undoStore.begin()
            // WHICH file and WHY, not just how many: the count alone left the user diffing the folder by hand.
            val skips = ArrayList<Pair<String, ProjectReplace.Skip>>()
            val refresh = ArrayList<Pair<FileChange, ByteArray>>()
            for (c in todo) {
                try {
                    val dirtyOpen = runOnUiThreadResult {
                        docs.any { d -> d.dirty && ((!c.remote && d.uri?.toString() == c.src) || (c.remote && d.remote == c.src)) }
                    }
                    if (dirtyOpen) { skips.add(c.label to ProjectReplace.Skip.UNSAVED); continue }
                    val oldBytes = EncodingTools.encode(c.old, c.info)
                    val newBytes = EncodingTools.encode(c.new, c.info)
                    if (c.remote) {
                        val cur = runCatching { remoteFs.mtime(c.src) }.getOrDefault(0L)
                        if (c.mtime != 0L && cur != c.mtime) { skips.add(c.label to ProjectReplace.Skip.CHANGED_ON_SERVER); continue }
                        undoStore.append(ReplaceUndo.Entry(true, c.src, c.label, oldBytes, newBytes))
                        remoteFs.writeBytes(c.src, newBytes)
                    } else {
                        val uri = Uri.parse(c.src)
                        val current = contentResolver.openInputStream(uri)?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) }
                        if (current == null || !current.contentEquals(oldBytes)) { skips.add(c.label to ProjectReplace.Skip.CHANGED_SINCE_PLAN); continue }
                        undoStore.append(ReplaceUndo.Entry(false, c.src, c.label, oldBytes, newBytes))
                        val os = contentResolver.openOutputStream(uri, "wt")
                        if (os == null) { skips.add(c.label to ProjectReplace.Skip.WRITE_FAILED); continue }
                        os.use { it.write(newBytes) }
                    }
                    done.add(ReplaceUndo.Entry(c.remote, c.src, c.label, oldBytes, newBytes))
                    refresh.add(c to newBytes)
                } catch (e: Throwable) { skips.add(c.label to ProjectReplace.Skip.WRITE_FAILED) }
            }
            undoStore.commit(done.size)
            undoStore.notes.forEach { logSaid("undo.cap", it) }
            skips.forEach { (label, why) -> logSaid("replace.skip", ProjectReplace.skipLine(label, why)) }
            runOnUiThread {
                for ((c, _) in refresh) {
                    docs.firstOrNull { d -> !d.dirty && ((!c.remote && d.uri?.toString() == c.src) || (c.remote && d.remote == c.src)) }?.let { d ->
                        d.content.replace(0, d.content.length, c.new)
                        d.dirty = false
                        if (!c.remote) d.uri?.let { u -> d.diskMtime = diskMtimeOf(u) }
                        if (c.remote) d.remoteMtime = runCatching { remoteFs.mtime(c.src) }.getOrDefault(0L)
                    }
                }
                val capNote = if (undoStore.notes.isEmpty()) "" else ". Undo covers fewer files than that: see undo.cap in the log"
                toast("Replaced ${done.sumOf { e -> todo.firstOrNull { it.src == e.src }?.count ?: 0 }} in ${done.size} files" + ProjectReplace.skipNote(skips.map { it.first }) + ". Undo: palette 'Undo Last Replace'" + capNote)
            }
        }.start()
    }

    private fun <T> runOnUiThreadResult(f: () -> T): T {
        val latch = java.util.concurrent.CountDownLatch(1)
        var r: T? = null
        runOnUiThread { r = f(); latch.countDown() }
        latch.await()
        @Suppress("UNCHECKED_CAST")
        return r as T
    }

    private fun undoReplace() {
        if (!undoStore.exists()) { say("undo.nothing", "Nothing to undo"); return }
        toast("Undoing last replace...")
        Thread {
            val plan = undoStore.load()
            // VERIFY EVERY FILE BEFORE WRITING ANY. A snapshot is one user action - a replace across the folder, or
            // one cross-file rename - and putting back the files that happen to still match while leaving the rest
            // would leave the project with two spellings of the same name. That is worse than refusing: the user can
            // see a refusal, and cannot see half an undo. So one file that moved blocks the whole level, and the
            // snapshot stays where it is.
            var blocked = ""
            for (e in plan) {
                blocked = try {
                    val dirtyOpen = runOnUiThreadResult {
                        docs.any { d -> d.dirty && ((!e.remote && d.uri?.toString() == e.src) || (e.remote && d.remote == e.src)) }
                    }
                    when {
                        dirtyOpen -> "${e.label}: it has an unsaved tab"
                        e.remote -> {
                            val (cur, _) = remoteFs.readBytes(e.src)
                            if (cur.contentEquals(e.new)) "" else "${e.label}: it changed since"
                        }
                        else -> {
                            val cur = contentResolver.openInputStream(Uri.parse(e.src))?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) }
                            if (cur != null && cur.contentEquals(e.new)) "" else "${e.label}: it changed since"
                        }
                    }
                } catch (t: Throwable) { "${e.label}: it could not be read" }
                if (blocked.isNotEmpty()) break
            }
            if (blocked.isNotEmpty()) {
                logSaid("undo.blocked", blocked)
                runOnUiThread { toast("Nothing was restored - $blocked. The undo is kept") }
                return@Thread
            }
            var ok = 0
            var skipped = 0
            val back = ArrayList<Pair<ReplaceUndo.Entry, String>>()
            for (e in plan) {
                try {
                    if (e.remote) remoteFs.writeBytes(e.src, e.old)
                    else {
                        val uri = Uri.parse(e.src)
                        val os = contentResolver.openOutputStream(uri, "wt")
                        if (os == null) { skipped++; continue }
                        os.use { it.write(e.old) }
                    }
                    ok++
                    back.add(e to EncodingTools.decode(e.old).text)
                } catch (t: Throwable) { skipped++ }
            }
            // One level per undo: the newest snapshot goes only when every file it recorded was restored, so a
            // partly-written level is retried rather than skipped over, and the next undo reaches the level before it.
            if (skipped == 0 && ok == plan.size) undoStore.drop()
            runOnUiThread {
                for ((e, text) in back) {
                    docs.firstOrNull { d -> !d.dirty && ((!e.remote && d.uri?.toString() == e.src) || (e.remote && d.remote == e.src)) }?.let { d ->
                        d.content.replace(0, d.content.length, text); d.dirty = false
                        if (!e.remote) d.uri?.let { u -> d.diskMtime = diskMtimeOf(u) }
                        if (e.remote) d.remoteMtime = runCatching { remoteFs.mtime(e.src) }.getOrDefault(0L)
                    }
                }
                val skipNote = if (skipped > 0) ", $skipped could not be written" else ""
                val more = if (undoStore.exists()) ". Undo again for the one before it" else ""
                toast("Restored $ok files$skipNote$more")
            }
        }.start()
    }

    private fun openAt(uri: Uri, line: Int) {
        openUri(uri)
        handler.postDelayed({
            editor?.let { it.jumpToLine((line - 1).coerceIn(0, it.text.lineCount - 1)) }
        }, 300)
    }

    /**
     * A COMMITTED PALETTE ROW SAYS WHICH ROW IT WAS, AND A COMMIT THAT TOOK NO ROW SAYS THAT TOO.
     *
     * No dump in this app carries which palette row is selected, so on 1e0de47b a row opened the palette, saw
     * "Run: Run Current File (server terminal)    F5" on screen, pressed Enter, and nothing happened - and nothing in
     * the log could say whether the commit took a row, took no row, or never arrived at all. The side panel got this
     * line first (see panelKey); this is the palette's.
     *
     * Enter and a tap both come through here, because a tap is a commit too: a row that logged the keyboard and not
     * the tap would leave the next reader exactly where this one started. Logging only - the index, the row count and
     * the row's own label, which is what a reader needs to tell "wrong row" from "no row".
     */
    private fun paletteCommit(where: String, i: Int) {
        val row = palRows.getOrNull(i)
        android.util.Log.i("KeyPort", "palette $where mode=$palMode index=$i of ${palRows.size} " +
            (if (row == null) "row=<none> committed=nothing reason=no-row-at-index"
             else "row='${row.label}' committed=row"))
    }

    private fun paletteKey(event: KeyEvent) {
        // A HANDLER THAT IS NEVER ENTERED SAYS NOTHING, WHICH IS THE SAME SILENCE ONE LEVEL DOWN. dispatchKeyEvent logs
        // every key it is given (dpad-key) and then routes a key with focus=PALETTE here at the palette branch, so this
        // line is what tells "the activity never saw the key" from "the activity saw it and this handler did not run".
        android.util.Log.i("KeyPort", "palette key code=${event.keyCode} action=${event.action} mode=$palMode rows=${palRows.size} index=$paletteSel")
        if (palMode == PalMode.REMOTE && remoteKey(event)) return
        val last = (palRows.size - 1).coerceAtLeast(0)
        // Ctrl+A/C/X/V on the query itself. These are the only Ctrl chords the palette owns besides Ctrl+P and
        // Ctrl+N below, so every other Ctrl chord still falls through to the activity (save, tabs, ...).
        if (event.isCtrlPressed && !event.isAltPressed && !event.isShiftPressed) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_A -> { querySelected = query.isNotEmpty(); return }
                KeyEvent.KEYCODE_C -> { if (query.isNotEmpty()) setClipboard(query); return }
                KeyEvent.KEYCODE_X -> { if (query.isNotEmpty()) { setClipboard(query); query = ""; querySelected = false; updateMatches() }; return }
                KeyEvent.KEYCODE_V -> {
                    val t = clipboardText().replace("\n", " ")
                    if (t.isNotEmpty()) { query = (if (querySelected) "" else query) + t; querySelected = false; updateMatches() }
                    return
                }
            }
        }
        when (event.keyCode) {
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> { querySelected = false; goFocus(if (palMode == PalMode.INPUT) inputReturn else palReturn) }
            KeyEvent.KEYCODE_P -> if (event.isCtrlPressed) goFocus(Focus.EDITOR) else typeChar(event)
            KeyEvent.KEYCODE_C -> if (event.isAltPressed && searchFlagsApply()) { caseSens = !caseSens; searchedQuery = ""; palInfo = flagsLabel() } else typeChar(event)
            KeyEvent.KEYCODE_R -> if (event.isAltPressed && searchFlagsApply()) { useRegex = !useRegex; searchedQuery = ""; palInfo = flagsLabel() } else typeChar(event)
            KeyEvent.KEYCODE_W -> if (event.isAltPressed && searchFlagsApply()) { wholeWord = !wholeWord; searchedQuery = ""; palInfo = flagsLabel() } else typeChar(event)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                // Ctrl+Enter is the row's second action: in the git palette it opens the file's hunks instead of
                // staging the whole file, so file-level staging keeps Enter and hunk staging gets its own chord.
                if (event.isCtrlPressed && palMode == PalMode.GIT) {
                    val alt = palRows.getOrNull(paletteSel)?.alt
                    if (alt != null) { goFocus(Focus.EDITOR); alt(); return }
                }
                if (palMode == PalMode.INPUT) {
                    val a = inputAction; val allow = inputAllowEmpty; val raw = query
                    val q = if (allow || inputNoTrim) raw else raw.trim()
                    goFocus(inputReturn); inputFlags = false
                    if (q.isNotEmpty() || allow) a(q)
                    return
                }
                if (palMode == PalMode.RGREP && query != searchedQuery) { runRemoteGrep(); return }
                if (palMode == PalMode.SEARCH && query != searchedQuery) { runSearch(); return }
                paletteCommit("enter", paletteSel)
                val r = palRows.getOrNull(paletteSel)
                if (r != null && r.stay) { r.run(); return }
                // palReturn is the pane the palette was opened from. Enter used to hardcode the editor, so a command
                // run from the terminal left the app saying EDITOR while the terminal was the pane on screen: the
                // editor could not take real focus behind the terminal, and the next keystrokes went nowhere.
                goFocus(palReturn)
                r?.run?.invoke()
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> { querySelected = false; paletteSel = (paletteSel + 1).coerceAtMost(last) }
            KeyEvent.KEYCODE_DPAD_UP -> { querySelected = false; paletteSel = (paletteSel - 1).coerceAtLeast(0) }
            KeyEvent.KEYCODE_N -> if (event.isCtrlPressed) paletteSel = (paletteSel + 1).coerceAtMost(last) else typeChar(event)
            KeyEvent.KEYCODE_DEL -> { query = if (querySelected) "" else TextOps.dropLastCodePoint(query); querySelected = false; updateMatches() }
            else -> typeChar(event)
        }
    }

    private fun searchFlagsApply() = palMode == PalMode.SEARCH || palMode == PalMode.RGREP || (palMode == PalMode.INPUT && inputFlags)

    private var imeBridge: ImeBridge? = null

    private fun imeKey(code: Int) {
        val ev = KeyEvent(KeyEvent.ACTION_DOWN, code)
        when (focus) {
            Focus.PALETTE -> paletteKey(ev)
            Focus.FIND, Focus.GOTO -> barKey(ev)
            else -> {}
        }
    }

    /** Text from the soft keyboard / IME for whichever bar is open. */
    private fun imeText(t: String) {
        when (focus) {
            Focus.PALETTE -> { query = (if (querySelected) "" else query) + t; querySelected = false; updateMatches() }
            Focus.GOTO -> {
                val d = gotoDigits(t)
                if (d.isNotEmpty()) { gotoText = (if (gotoSelected) "" else gotoText) + d; gotoSelected = false }
            }
            Focus.FIND -> if (inReplField) { replText = (if (replSel) "" else replText) + t; replSel = false } else { findApply(findField().also { f -> t.forEach { f.type(it) } }); runSearch(true) }
            else -> {}
        }
    }

    /** The bridge owns Android focus (and the IME) while the palette, find bar or go-to bar is open. */
    private fun syncImeFocus() {
        val b = imeBridge ?: return
        val imm = getSystemService(android.view.inputmethod.InputMethodManager::class.java)
        if (focus == Focus.PALETTE || focus == Focus.FIND || focus == Focus.GOTO) {
            b.numeric = focus == Focus.GOTO
            b.requestFocus()
            imm?.restartInput(b)
            bridgeIme = true   // the overlay's own keyboard: not the user's editor/terminal IME state
            android.util.Log.d("KeyPort", "settings-ime bridge show (focus=$focus)")
            b.post { imm?.showSoftInput(b, 0) }
        } else if (b.hasFocus() && (focus == Focus.EDITOR || focus == Focus.TERMINAL)) {
            // bridgeIme stays set: the bridge's show animation can still be in flight and its end must stay
            // suppressed. A hide animation end clears it; editor/terminal show call sites set keyboardUp directly.
            if (focus == Focus.EDITOR) editor?.requestFocus() else term?.requestFocus()
        }
    }

    private fun typeChar(event: KeyEvent) {
        if (event.isCtrlPressed || event.isAltPressed) return
        val c = event.unicodeChar
        if (c > 31 && c != 127) { query = (if (querySelected) "" else query) + c.toChar(); querySelected = false; updateMatches() }
    }

    /** Ctrl+C / Ctrl+X source for the hand-drawn bars: the whole field, since the caret sits at its end. */
    /** The last few things the clipboard held, remembered in memory only (see [ClipRing]). */
    private val clipRing = ClipRing(8)

    private fun setClipboard(t: String) {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        cm.setPrimaryClip(android.content.ClipData.newPlainText("KeyPort", t))
        clipRing.add(t)
    }

    private fun clipboardText(): String {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        return cm.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString().orEmpty()
    }

    /**
     * Paste lands in a tab. With no tab open the editor refuses input at the door (see the doc-less editor), so a
     * paste used to go nowhere and say nothing: the clipboard text was dropped in silence. It becomes an untitled
     * tab holding that text instead, the same way typed characters are adopted (see the ContentChangeEvent
     * handler), with the caret at the end of what was pasted. Nothing pasted is lost, so no refusal note is due.
     */
    /**
     * Edit: Paste from Clipboard History - what the clipboard held, most recent first, as rows that paste it.
     *
     * THE SYSTEM CLIPBOARD IS READ FIRST, so text copied in another app is in the list without the user knowing this feature
     * exists: opening the history is the one moment the app is sure to look. Past items that are no longer on the clipboard are
     * the whole point - the phone can only hold one.
     *
     * Nothing is persisted. [ClipRing] keeps them in memory for this process only, so a restart forgets them; a clipboard is
     * where passwords pass through and a history written to disk is one more place to leak from.
     */
    /**
     * Find: Replace All (preview) - say how many matches would go and what they become, then do it only when that row is picked.
     *
     * THE COUNT COMES FROM THE SEARCH THAT IS ALREADY RUNNING, so the number is the one the find row is showing and not a second
     * count that could disagree with it. A count the searcher capped is passed on as a floor ([ReplacePreview] says "at least"),
     * because a preview that promises 2000 and replaces 41000 is worse than no preview.
     *
     * The row that does the work is the first one, so the reader who is sure presses Enter twice; Cancel is the second, so the
     * list is never a trap where the only way out is the back key.
     */
    /**
     * Edit: Select All Occurrences - one caret on every occurrence, and the count on the status line.
     *
     * The editor does the selection ([KpEditor.selectAllOccurrences]); this says how many carets the reader should now see, which
     * is the only feedback there is: the extra carets draw as carets, not as a list.
     */
    /**
     * Edit: Delete Line at every caret. A KpEditor goes through the multi-caret path so two carets delete two lines rather than
     * the primary's alone; any other editor keeps the deletion it always had.
     */
    /**
     * Edit: Duplicate Line at every caret. One caret keeps the old behaviour (the copy is selected, as it always was); several go
     * through [KpEditor.duplicateLinesAll], so each line gets its own copy below it instead of the primary's line being copied once.
     */
    /**
     * Edit: Move Line Up/Down at every caret. Several carets go through [KpEditor.moveLinesAll], where the ordering lives; one caret
     * keeps [EditOps.moveLines], whose block swap and caret placement are what a keyboard user already has in their fingers.
     */
    private fun moveLine(down: Boolean) {
        val ed = editor
        val kp = ed as? KpEditor
        if (kp != null && kp.extras.isNotEmpty()) { kp.moveLinesAll(down); return }
        ed?.let { EditOps.moveLines(it, if (down) 1 else -1) }
    }

    private fun duplicateLine() {
        val ed = editor
        val kp = ed as? KpEditor
        if (kp != null && kp.extras.isNotEmpty()) { kp.duplicateLinesAll(); return }
        ed?.let { EditOps.duplicate(it) }
    }

    private fun deleteLine() {
        val ed = editor
        if (ed is KpEditor) { ed.deleteLinesAll(); return }
        ed?.let { EditOps.deleteLines(it) }
    }

    /**
     * Edit: Add a Cursor on Each Selected Line - the block the reader has already selected becomes one caret per line
     * through KpEditor.caretsForSelectedLines, so the next keystroke lands on every selected line instead of one. A
     * selection of a single line (or no selection) is refused out loud: there is no block to split, and quietly moving
     * the caret would be worse than saying so.
     */
    private fun addCaretPerLine() {
        val ed = editor as? KpEditor ?: run { say("edit.caretPerLine", "No editor to place cursors in"); return }
        val n = ed.caretsForSelectedLines()
        if (n < 2) { say("edit.caretPerLine", "Select more than one line first"); return }
        say("edit.caretPerLine", "$n cursors")
    }

    /**
     * Edit: Find the Next Occurrence of the Selection - select the word, run this, and the caret and selection move to
     * the next place it appears, wrapping to the first when it reaches the end. Select Next Occurrence ADDS a caret;
     * this only moves, which is what a reader checking "where else does this name appear" wants on a phone without
     * opening the find bar and typing the word again. [MultiOps.nextOccurrence] does the search, so the wrap and the
     * "skip the one already selected" rule are the ones the multi-caret command already uses.
     */
    private fun findNextOccurrence() {
        val ed = editor ?: run { say("edit.findNextSelection", "No editor to search"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.findNextSelection", "Select the text to find first"); return }
        val needle = ed.text.substring(c.left, c.right)
        if (needle.isEmpty() || needle.contains('\n')) { say("edit.findNextSelection", "Select one word or phrase to find"); return }
        val hit = MultiOps.nextOccurrence(ed.text.toString(), listOf(Sel(c.left, c.right)), needle)
        if (hit == null) { say("edit.findNextSelection", "No other occurrence"); return }
        val p = ed.text.indexer.getCharPosition(hit.start)
        val q = ed.text.indexer.getCharPosition(hit.end)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.findNextSelection", "Line " + (p.line + 1))
    }

    /**
     * Edit: Find the Previous Occurrence of the Selection - the backward half of Find the Next Occurrence: the selection
     * is the needle, [MultiOps.prevOccurrence] searches before it and wraps to the last occurrence at the top, and the
     * hit is selected and scrolled into view with its line reported. Same refusals as the forward command.
     */
    private fun findPrevOccurrence() {
        val ed = editor ?: run { say("edit.findPrevSelection", "No editor to search"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.findPrevSelection", "Select the text to find first"); return }
        val needle = ed.text.substring(c.left, c.right)
        if (needle.isEmpty() || needle.contains('\n')) { say("edit.findPrevSelection", "Select one word or phrase to find"); return }
        val hit = MultiOps.prevOccurrence(ed.text.toString(), listOf(Sel(c.left, c.right)), needle)
        if (hit == null) { say("edit.findPrevSelection", "No other occurrence"); return }
        val p = ed.text.indexer.getCharPosition(hit.start)
        val q = ed.text.indexer.getCharPosition(hit.end)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        ed.ensureSelectionVisible()
        say("edit.findPrevSelection", "Line " + (p.line + 1))
    }

    /**
     * Edit: Count the Occurrences of the Selection - how many times the selected text appears in the document, on the
     * status line. "Is this still used?" is a question a reader asks before deleting a name, and on a phone the answer
     * meant Select All Occurrences and counting carets. [MultiOps.allOccurrences] does the counting with the same
     * non-overlapping rule the carets use, capped so a one-character needle cannot walk a huge file; nothing is edited,
     * so the document is not marked dirty.
     */
    private fun countOccurrences() {
        val ed = editor ?: run { say("edit.countOccurrences", "No editor to count in"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("edit.countOccurrences", "Select the text to count first"); return }
        val needle = ed.text.substring(c.left, c.right)
        if (needle.isEmpty() || needle.contains('\n')) { say("edit.countOccurrences", "Select one word or phrase to count"); return }
        val cap = 1000
        val hits = MultiOps.allOccurrences(ed.text.toString(), needle, cap)
        if (hits.isEmpty()) { say("edit.countOccurrences", "No occurrence"); return }
        say("edit.countOccurrences", hits.size.toString() + (if (hits.size >= cap) "+" else "") + " occurrence(s)")
    }

    /**
     * Edit: Show the Character Codes of the Selection - the code points of the selected text (or the word at the caret)
     * on the status line, through [CharCodes.describe]. A zero-width space pasted from a web page, a no-break space where
     * a normal one looks identical, a carriage return left by a Windows file: on a phone they are invisible and the
     * difference is the whole bug. Nothing is edited, so the document is not marked dirty.
     */
    private fun showCharCodes() {
        val ed = editor ?: run { say("edit.charCodes", "No editor to read"); return }
        val c = ed.cursor
        val text = if (c.isSelected) ed.text.substring(c.left, c.right) else {
            val w = MultiOps.wordAt(ed.text.toString(), c.left)
            if (w == null) { say("edit.charCodes", "Select the text to inspect first"); return }
            ed.text.substring(w.first, w.second)
        }
        val out = CharCodes.describe(text)
        if (out == null) { say("edit.charCodes", "Nothing to inspect"); return }
        say("edit.charCodes", out)
    }

    private fun selectAllOccurrences() {
        val ed = editor as? KpEditor ?: return
        val n = ed.selectAllOccurrences()
        if (n <= 1) return   // the refusal already spoke; one occurrence needs no announcement
        say("edit.selectAllOccurrences", "$n occurrences selected")
    }

    /**
     * Search: Replace All in Selection - the find bar's query and replacement applied ONLY inside the selected text.
     * Replace All (preview) rewrites the whole document, so restricting a replace to one block meant replacing the
     * document and undoing the rest by hand. The engine is the one the project replace already uses
     * ([ProjectReplace.compile] + [ProjectReplace.replaceAll], so the case/regex/whole-word flags and `$1` expansion are
     * the same rules), the scope is the selection, and the result replaces the selection in one edit and one undo.
     * No selection, no query, no replacement text or no match inside the scope is refused with a message.
     */
    private fun replaceAllInSelection() {
        val ed = editor ?: run { say("find.replaceInSelection", "No editor to change"); return }
        val doc = docs.getOrNull(active) ?: run { say("find.replaceInSelection", "No file is open"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("find.replaceInSelection", "Select the text to replace in first"); return }
        if (findText.isEmpty()) { say("find.replaceInSelection", "Nothing to find"); return }
        if (replText.isEmpty()) { say("find.replaceInSelection", "Nothing to replace with: set the replacement first"); return }
        val scope = ed.text.substring(c.left, c.right)
        val o = searchOpts()
        val re = try { ProjectReplace.compile(findText, o) } catch (e: ProjectReplace.BadPattern) {
            say("find.replaceInSelection", "Bad pattern: " + (e.message ?: "?") + ""); return
        }
        val r = try { ProjectReplace.replaceAll(scope, re, replText, o) } catch (e: ProjectReplace.BadPattern) {
            say("find.replaceInSelection", "Bad replacement: " + (e.message ?: "?") + ""); return
        }
        if (r == null) { say("find.replaceInSelection", "No match in the selection"); return }
        val t = ed.text
        t.beginBatchEdit()
        try {
            t.replace(c.left, c.right, r.first)
        } finally {
            t.endBatchEdit()
        }
        val p = t.indexer.getCharPosition(c.left)
        val q = t.indexer.getCharPosition(c.left + r.first.length)
        ed.setSelectionRegion(p.line, p.column, q.line, q.column)
        doc.dirty = true
        say("find.replaceInSelection", "Replaced " + r.second + " in the selection")
    }

    /**
     * Search: Replace All in Selection (preview) - the same scoped replace as [replaceAllInSelection], but it COUNTS
     * first and asks: the count comes from the same engine and the same scope, so the number the reader confirms is the
     * number of replacements that will happen. Replace All in the whole document already confirms; a replace confined to
     * a block is no less destructive, and on a phone the selection is easy to get wrong by one line.
     *
     * Nothing is written until the confirm row is chosen, and the apply is the same one batch edit and one undo.
     */
    private fun replaceInSelectionPreview() {
        val ed = editor ?: run { say("find.replaceInSelectionPreview", "No editor to change"); return }
        val c = ed.cursor
        if (!c.isSelected) { say("find.replaceInSelectionPreview", "Select the text to replace in first"); return }
        if (findText.isEmpty()) { say("find.replaceInSelectionPreview", "Nothing to find"); return }
        if (replText.isEmpty()) { say("find.replaceInSelectionPreview", "Nothing to replace with: set the replacement first"); return }
        val scope = ed.text.substring(c.left, c.right)
        val o = searchOpts()
        val re = try { ProjectReplace.compile(findText, o) } catch (e: ProjectReplace.BadPattern) {
            say("find.replaceInSelectionPreview", "Bad pattern: " + (e.message ?: "?")); return
        }
        val r = try { ProjectReplace.replaceAll(scope, re, replText, o) } catch (e: ProjectReplace.BadPattern) {
            say("find.replaceInSelectionPreview", "Bad replacement: " + (e.message ?: "?")); return
        }
        if (r == null) { say("find.replaceInSelectionPreview", "No match in the selection"); return }
        val count = r.second
        showList(listOf(
            PRow(if (count == 1) "Replace 1 match in the selection" else "Replace " + count + " matches in the selection") {
                val t = ed.text
                t.beginBatchEdit()
                try {
                    t.replace(c.left, c.right, r.first)
                } finally {
                    t.endBatchEdit()
                }
                val p = t.indexer.getCharPosition(c.left)
                val q = t.indexer.getCharPosition(c.left + r.first.length)
                ed.setSelectionRegion(p.line, p.column, q.line, q.column)
                docs.getOrNull(active)?.dirty = true
                say("find.replaceInSelectionPreview", "Replaced " + count + " in the selection")
            },
            PRow("Cancel") { },
        ), "replace in selection")
    }

    private fun replaceAllPreview() {
        val ed = editor ?: return
        if (!replMode) { say("find.replacePreview", "Open replace first: Ctrl+H"); return }
        if (findText.isEmpty()) { say("find.replacePreview", "Nothing to find"); return }
        val n = ed.searcher.matchedPositionCount
        if (n == 0) { say("find.replacePreview", "No matches to replace"); return }
        val truncated = ed.searcher.isResultTruncated
        showList(
            listOf(
                PRow(ReplacePreview.sentence(n, truncated, replText)) {
                    runCatching { ed.searcher.replaceAll(replText) { refreshInfo() } }
                        .onFailure { say("find.replacePreview", "Replace failed: ${it.message ?: it.javaClass.simpleName}") }
                    handler.postDelayed({ refreshInfo() }, 100)
                },
                PRow("Cancel") { },
            ),
            "replace all",
        )
    }

    private fun pasteHistory() {
        clipRing.add(clipboardText())
        if (clipRing.isEmpty()) { say("edit.pasteHistory", "The clipboard is empty"); return }
        val rows = clipRing.items().map { t -> PRow(ClipRing.label(t)) { pasteIntoEditor(t) } }
        showList(rows, "${rows.size} clipboard item" + (if (rows.size == 1) "" else "s"))
    }

    private fun pasteIntoEditor(text: String) {
        if (text.isEmpty()) return
        // A paste is remembered too: on a phone the same text is often pasted twice, and it should still be in the list.
        clipRing.add(text)
        if (docs.isEmpty() && focus == Focus.EDITOR) {
            val lines = text.count { it == '\n' }
            val col = text.length - (text.lastIndexOf('\n') + 1)
            docs.add(Doc(null, "untitled.txt", text).also { it.dirty = true; it.caretLine = lines; it.caretCol = col; it.setCaret(true, lines, col, true) })
            active = docs.size - 1
            cursorText = "Ln ${lines + 1}, Col ${col + 1}"
            crumbs = ""
            editor?.tag = null
            return
        }
        editor?.pasteText(text)
    }

    /** The first tab of a start with nothing to restore: Welcome on every such start unless "Don't show this again" turned it off (showWelcome=false). Closing it never persists anything. */
    private fun startDoc() {
        // Welcome when it is on, otherwise an empty untitled tab: an editor with no tab behind it took the first
        // characters of typing and lost them (F20DIAG, run 48340840561), so a start never leaves it that way.
        newDoc(showWelcomeOn)
    }

    private var doclessNoteAt = 0L
    /** A printable key with no tab open is refused with one visible note (at most every 4 s); everything else (shortcuts, Ctrl+N) passes. */
    private fun refuseDoclessTyping(ev: KeyEvent): Boolean {
        if (docs.isNotEmpty() || ev.action != KeyEvent.ACTION_DOWN || ev.isCtrlPressed || ev.isAltPressed || ev.isMetaPressed) return false
        if (ev.unicodeChar == 0 && ev.keyCode != KeyEvent.KEYCODE_ENTER && ev.keyCode != KeyEvent.KEYCODE_DEL) return false
        val now = android.os.SystemClock.uptimeMillis()
        if (now - doclessNoteAt > 4000) { doclessNoteAt = now; toast("No tab is open. Press Ctrl+N for a new one.") }
        return true
    }

    private fun closeWelcomeTabs() {
        var i = docs.indexOfFirst { it.isWelcome && !it.dirty }
        while (i >= 0) { if (i != active) active = i; closeActive(); i = docs.indexOfFirst { it.isWelcome && !it.dirty } }
        // "Don't show this again" must not strand the user in a tab-less editor: the next thing they do is type.
        if (docs.isEmpty()) newDoc(false)
    }

    private fun persistSettingsFile() { runCatching { settingsFile.writeText(settingsFromPrefs().toJson()) } }

    /** Reopen the Welcome tab on demand (menu), even when it is turned off for launches. */
    private fun showWelcomeTab() {
        val i = docs.indexOfFirst { it.isWelcome }
        if (i >= 0) { active = i; return }
        newDoc(true)
    }

    private fun newDoc(welcome: Boolean = false) {
        docs.add(Doc(null, if (welcome) "Welcome" else "untitled.txt", "").also { it.isWelcome = welcome })
        active = docs.size - 1
        cursorText = "Ln 1, Col 1"
        crumbs = ""
    }

    private fun switchBy(delta: Int) {
        if (docs.size < 2) return
        showEditorColumn()
        clearRevertArm()
        bulkCloseArmedAt = -1
        active = (active + delta + docs.size) % docs.size
        docs.getOrNull(active)?.let { cursorText = "Ln ${it.caretLine + 1}, Col ${it.caretCol + 1}"; updateCrumbs(it.caretLine) }
    }

    private fun cycleTheme() {
        val next = Syntax.themes[(Syntax.themes.indexOf(themeName) + 1) % Syntax.themes.size]
        themeName = next
        Pal.name = next
        Syntax.setTheme(next)
        editor?.let { ed ->
            ed.colorScheme = Syntax.colorScheme()
            val doc = docs.getOrNull(active)
            if (doc != null) ed.setEditorLanguage(editorLanguage(doc))
        }
        prefs.edit().putString("theme", next).apply()
    }

    /**
     * View: Set the Color Theme... - the theme list with the current one marked, so a reader who wants solarized gets
     * it in one press instead of cycling past the other three. The choice goes through the SAME path Cycle Color Theme
     * uses (themeName, Pal.name, Syntax.setTheme, the editor's colour scheme and language, the `theme` preference), so
     * there is one place a theme is applied and no second path to drift.
     */
    private fun pickTheme() {
        val themes = Syntax.themes
        if (themes.isEmpty()) { say("view.theme", "No themes are available"); return }
        showList(themes.map { t -> PRow(if (t == themeName) t + "  (current)" else t) { applyTheme(t) } }, "color theme")
    }

    /** Apply [next] through the same steps [cycleTheme] uses. */
    private fun applyTheme(next: String) {
        themeName = next
        Pal.name = next
        Syntax.setTheme(next)
        editor?.let { ed ->
            ed.colorScheme = Syntax.colorScheme()
            val doc = docs.getOrNull(active)
            if (doc != null) ed.setEditorLanguage(editorLanguage(doc))
        }
        prefs.edit().putString("theme", next).apply()
        say("view.theme", "Theme " + next)
    }

    /** The revert arm is per tab and dies with the state it was taken against. */
    private fun clearRevertArm() { revertArmDoc = null; revertArmEdits = -1 }

    /**
     * File: Revert File to Saved - throw the buffer away and reload the bytes from disk.
     *
     * ARMED, BECAUSE IT CANNOT BE UNDONE. The first run warns and remembers the tab together with the edit counter;
     * the second one reverts, and any edit in between voids the warning - a revert that went ahead after a keystroke
     * would discard work the user did after reading it, which is the one thing a revert cannot take back. The arm is
     * also dropped on a tab switch, on a close, and after a revert that completed.
     *
     * The body is reopenAs()'s without its refusal of a dirty tab, which is the case this exists for, plus the remote
     * path: a server tab reads through remoteFs and a local one through the provider. The caret is clamped because the
     * file on disk may be shorter than the buffer (Revert.caretAfter).
     */
    private fun revertActive() {
        val d = docs.getOrNull(active) ?: return
        val why = Revert.refusal(d.uri?.toString(), d.remote, d.readOnly, d.noWrite, d.isWelcome)
        if (why != null) { clearRevertArm(); toast("Cannot revert: $why"); return }
        if (revertArmDoc !== d || !Revert.stillArmed(revertArmEdits, edits)) {
            revertArmDoc = d
            revertArmEdits = edits
            toast("Revert discards the edits in ${d.name}; run it again")
            return
        }
        clearRevertArm()
        val uri = d.uri
        val remote = d.remote
        val known = d.enc?.charset
        Thread {
            try {
                val bytes = if (remote != null) remoteFs.readBytes(remote).first
                            else contentResolver.openInputStream(uri!!)?.use { readLimited(it, 5_000_000) }
                if (bytes == null || bytes.isEmpty()) {
                    runOnUiThread { toast("Nothing was read; the tab is unchanged") }
                    return@Thread
                }
                val dec = EncodingTools.decode(bytes, known)
                runOnUiThread {
                    val line = d.caretLine; val col = d.caretCol
                    d.content.replace(0, d.content.length, dec.text)
                    d.enc = dec.info
                    d.dirty = false
                    d.closeArmed = false
                    val lines = d.content.lineCount
                    val lastLen = if (lines > 0) d.content.getLineString(lines - 1).length else 0
                    val (l, c) = Revert.caretAfter(line, col, lines, lastLen)
                    d.caretLine = l; d.caretCol = c; d.setCaret(true, l, c, true)
                    editor?.tag = null
                    toast("Reverted ${d.name}")
                }
            } catch (e: Exception) { runOnUiThread { toast("Revert failed: ${e.message}") } }
        }.start()
    }

    /**
     * Put the most recently closed tab back, buffer and all.
     *
     * IT RESTORES A BUFFER, IT DOES NOT REOPEN A FILE. The entry's text is what the tab held when it was closed, so a
     * discarded edit comes back still dirty and is never written: nothing here calls save. A uri that is already open
     * is left alone and its tab is selected instead, because a second Doc on one file is how a save lands on the wrong
     * buffer. The tab goes back to the index it came from, not to the end of the strip.
     */
    private fun reopenClosed() {
        val t = closedTabs.takeLast()
        if (t == null) { toast("No closed tab to reopen"); return }
        val same = t.uri?.let { u -> docs.indexOfFirst { it.uri?.toString() == u } } ?: -1
        if (same >= 0) { active = same; toast("${t.name} is already open; left as it is"); return }
        val d = Doc(t.uri?.let { Uri.parse(it) }, t.name, t.text)
        d.dirty = t.dirty
        d.remote = t.remote
        d.caretLine = t.caretLine
        d.caretCol = t.caretCol
        d.setCaret(true, t.caretLine, t.caretCol, true)
        docs.add(t.index.coerceIn(0, docs.size), d)
        clearRevertArm()
        active = docs.indexOf(d)
        tabClosedByUser = false
        editor?.tag = null
        toast(if (t.dirty) "Restored ${t.name} (unsaved)" else "Restored ${t.name}")
    }

    private fun closeActive() {
        val doc = docs.getOrNull(active) ?: return
        if (doc.dirty && !doc.closeArmed) {
            doc.closeArmed = true
            toast("Unsaved changes. Save, or close again to discard.")
            return
        }
        closeAt(active)
    }

    /**
     * File: Close Other Tabs / File: Close All Tabs - the same close as Ctrl+W, applied to a set of tabs.
     *
     * ONE CLOSE, TWO DOORS. The per-tab work lives in closeAt, so a bulk close cannot drift from the single one: the same
     * closedTabs entry (which is what makes this recoverable), the same lspClose, the same empty-strip handling and the
     * same IME hide.
     *
     * ARMED ONCE, BECAUSE IT CANNOT BE UNDONE PAST TEN. A bulk close can discard several buffers and the stack holds ten,
     * so the first run only warns - how many tabs, how many of them modified, and that Ctrl+Shift+T brings them back -
     * and the arm dies with any edit since the warning, the same rule a revert's arm follows. Clean tabs need no warning.
     */
    private var bulkCloseArmedAt = -1

    private fun closeTabs(keepActive: Boolean) {
        val victims = TabClose.victims(docs.size, active, keepActive)
        val dirty = victims.count { docs.getOrNull(it)?.dirty == true }
        val armed = bulkCloseArmedAt >= 0 && TabClose.stillArmed(bulkCloseArmedAt, edits)
        when (TabClose.step(victims.size, dirty, armed)) {
            TabClose.Step.NOTHING -> {
                bulkCloseArmedAt = -1
                toast(if (keepActive) "No other tab to close" else "No tab to close")
                return
            }
            TabClose.Step.WARN -> {
                bulkCloseArmedAt = edits
                toast(TabClose.warning(victims.size, dirty))
                return
            }
            TabClose.Step.CLOSE -> bulkCloseArmedAt = -1
        }
        val keep = docs.getOrNull(active)
        for (i in victims) closeAt(i)   // descending, so every index still names its own tab
        if (keepActive && keep != null) {
            val at = docs.indexOf(keep)
            if (at >= 0) active = at
        } else {
            active = 0
        }
        if (TabClose.reseed(docs.size)) newDoc()
        editor?.tag = null
        toast("Closed ${victims.size} tab${if (victims.size == 1) "" else "s"}")
    }

    /**
     * File: Close Saved Tabs - close every tab with no unsaved changes in one command, leaving modified buffers alone.
     * [TabClose.savedVictims] chooses the clean indices descending; every close goes through [closeAt], the same door
     * as Ctrl+W and Close All (so closed-tab recovery, LSP cleanup and the empty-strip handling are shared). If every
     * tab was clean and the strip empties, the same reseed as Close All opens one fresh tab; the count is reported.
     */
    private fun closeSavedTabs() {
        val victims = TabClose.savedVictims(docs.map { it.dirty })
        if (victims.isEmpty()) { toast("No saved tabs to close"); return }
        for (i in victims) closeAt(i)
        if (TabClose.reseed(docs.size)) newDoc()
        editor?.tag = null
        toast("Closed ${victims.size} saved tab${if (victims.size == 1) "" else "s"}")
    }

    /**
     * File: Close Tabs to the Right / Left - every tab strictly on one side of the active one, through the same
     * closeAt door and the same once-armed bulk warning as Close All/Others (the arm dies on any edit since it was
     * taken, via TabClose.stillArmed), so unsaved buffers are warned about and recoverable from Ctrl+Shift+T. The
     * active tab is kept whatever its index, and the count says how many closed.
     */
    private fun closeTabsSide(right: Boolean) {
        val victims = TabClose.sideVictims(docs.size, active, right)
        if (victims.isEmpty()) { bulkCloseArmedAt = -1; toast(if (right) "No tab to the right" else "No tab to the left"); return }
        val dirty = victims.count { docs.getOrNull(it)?.dirty == true }
        val armed = bulkCloseArmedAt >= 0 && TabClose.stillArmed(bulkCloseArmedAt, edits)
        when (TabClose.step(victims.size, dirty, armed)) {
            TabClose.Step.NOTHING -> return
            TabClose.Step.WARN -> {
                bulkCloseArmedAt = edits
                toast(TabClose.warning(victims.size, dirty))
                return
            }
            TabClose.Step.CLOSE -> bulkCloseArmedAt = -1
        }
        val keep = docs.getOrNull(active)
        for (i in victims) closeAt(i)
        val at = keep?.let { docs.indexOf(it) } ?: -1
        if (at >= 0) active = at else active = 0
        if (TabClose.reseed(docs.size)) newDoc()
        editor?.tag = null
        toast("Closed ${victims.size} tab${if (victims.size == 1) "" else "s"}")
    }

    /** Close the tab at [i] - everything closeActive did inline, so the bulk path and the single path are one close. */
    private fun closeAt(i: Int) {
        val doc = docs.getOrNull(i) ?: return
        bulkCloseArmedAt = -1
        // REMEMBER IT BEFORE IT IS DROPPED. The Doc is the only copy of a discarded buffer (ClosedTabs says why),
        // so the entry is taken here, from the Doc itself, and the close below runs exactly as it did. Synthetic tabs
        // (Welcome, Settings, keybindings) and a truncated light tab are not remembered: one would come back as a
        // file that never existed, the other as a buffer that is only the first window of its file.
        if (!doc.isWelcome && !doc.light) {
            val kept = closedTabs.remember(
                ClosedTab(
                    uri = doc.uri?.toString(),
                    name = doc.name,
                    text = doc.content.toString(),
                    dirty = doc.dirty,
                    caretLine = doc.caretLine,
                    caretCol = doc.caretCol,
                    index = i,
                    remote = doc.remote,
                )
            )
            if (!kept) toast("Closed. Too large to keep for Ctrl+Shift+T.")
        }
        clearRevertArm()
        snippetSession = null
        lspClose(doc)
        docs.removeAt(i)
        tabClosedByUser = true
        // Closing Welcome (or the last tab) leaves an empty editor: no tab is created and none comes back.
        active = active.coerceAtMost(docs.size - 1).coerceAtLeast(0)
        if (docs.isEmpty()) {
            cursorText = ""; crumbs = ""
            // Refuse typing now, not at the next recomposition: until then the editor kept accepting characters with no tab behind them.
            editor?.let {
                it.isEditable = false
                it.setOnKeyListener { _, _, ev -> refuseDoclessTyping(ev) }
                // AND EMPTY IT HERE, NOT IN THE PANE UPDATE. That block empties a doc-less editor only while tag != null or
                // isEditable is still true (:1528), and the two lines above close the very door it waits on, so whether the
                // last document's text was wiped depended on which side of a recomposition the close landed. Run 48426146561
                // landed the other way: strip empty, no tab behind it, and the editor still drawing 'kpPaste7'.
                // THIS FIX HAS NO RED-FIRST CONTROL, and it is recorded as a race fix, not a proven one: the state that
                // leaked was the paste row's in 48426146561, and the close row (F01-LASTTAB-EMPTY) passed on a build
                // without this fix even after its last edit became a paste (run 48438030209), so no row reds on the bug
                // this closes. The row stays because the property is real and a regression would show there.
                if (it.tag != null || it.text.isNotEmpty()) { it.tag = null; it.setText("") }
            }
            // And put the keyboard down with it: an IME left up by the tab that just closed swallows the next chord
            // (run 48431351208), and there is nothing here for it to type into. The terminal keeps its own keyboard.
            if (focus != Focus.TERMINAL) {
                androidx.core.view.WindowInsetsControllerCompat(window, window.decorView).hide(androidx.core.view.WindowInsetsCompat.Type.ime())
                keyboardUp = false
            }
        }
        editor?.tag = null // force reload of the new active doc
    }

    private fun readLimited(input: java.io.InputStream, max: Int): ByteArray? {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(16 * 1024)
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            out.write(buf, 0, n)
            if (out.size() > max) return null
        }
        return out.toByteArray()
    }

    private fun recordRecent(key: String, uri: Uri) {
        val l = (prefs.getString(key, null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()).toMutableList()
        l.remove(uri.toString()); l.add(0, uri.toString())
        prefs.edit().putString(key, l.take(20).joinToString("\n")).apply()
    }

    private fun recentName(s: String): String = RecentNames.get(prefs.getString("recent_names", null), s)
        ?: android.net.Uri.decode(s.substringAfterLast("%2F").substringAfterLast('/').substringAfterLast(':'))

    private fun pruneRecent(old: Uri, new: Uri?) {
        val l = (prefs.getString("recent_files", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()).toMutableList()
        val i = l.indexOf(old.toString())
        if (i < 0) return
        if (new != null) l[i] = new.toString() else l.removeAt(i)
        prefs.edit().putString("recent_files", l.joinToString("\n")).apply()
    }

    /**
     * The recent files that are in [ws], most recent first, as the workspace spells their paths.
     *
     * The store holds URIs and the quick-open list holds workspace paths, so the two are joined here rather than by
     * string surgery at the call site: a URI is matched whole first, and a document-provider URI is then matched on the
     * path it carries, because the same file can be reached through either. Anything that does not resolve inside this
     * folder is dropped - a recent file from another folder is not a row in this one.
     */
    private var recentSrc: List<Entry>? = null
    private var recentStored: String? = null
    private var recentPathCache: List<String> = emptyList()
    private fun recentPathsIn(ws: Workspace): List<String> {
        val raw = prefs.getString("recent_files", null).orEmpty()
        // CACHED, BECAUSE THIS RUNS ON EVERY KEYSTROKE THAT LEAVES THE QUERY EMPTY. The cache is keyed on both the scan
        // result and the stored list: the file list moving means the paths changed, and the stored list moving means the
        // order did - opening a file and pressing Ctrl+P again has to show that file on top.
        if (ws.files === recentSrc && raw == recentStored) return recentPathCache
        val stored = raw.split("\n").filter { it.isNotBlank() }
        val byUri = HashMap<String, String>(ws.files.size)
        for (f in ws.files) byUri.putIfAbsent(f.uri.toString(), f.path)
        val out = ArrayList<String>(stored.size)
        for (s in stored) {
            val direct = byUri[s]
            if (direct != null) { out.add(direct); continue }
            val p = Uri.parse(s).path ?: continue
            val hit = ws.files.firstOrNull { f -> f.path == p || p.endsWith("/" + f.path) } ?: continue
            out.add(hit.path)
        }
        recentSrc = ws.files; recentStored = raw; recentPathCache = out
        return out
    }

    private fun recentNames(): List<String> =
        (prefs.getString("recent_files", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()).take(6).map { recentName(it) }

    private fun showRecentFiles() {
        val l = prefs.getString("recent_files", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()
        if (l.isEmpty()) { say("recent.nofiles", "No recent files"); return }
        // TWO FILES WITH THE SAME NAME ARE TWO IDENTICAL ROWS OTHERWISE: the folder is appended only where the name repeats.
        val labels = RecentLabels.disambiguate(l.map { recentName(it) }, l.map { SharedStorage.folderOf(it) })
        showList(l.mapIndexed { i, s -> PRow(labels[i]) { openUri(Uri.parse(s)) } }, "Recent files")
    }

    private fun showRecentFolders() {
        val l = prefs.getString("recent_folders", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()
        if (l.isEmpty()) { say("recent.nofolders", "No recent folders"); return }
        // Two folders called src are two identical rows as well; the parent names them apart, by the same rule the file list uses.
        val labels = RecentLabels.disambiguate(l.map { recentName(it) }, l.map { DocPath.folder(it) })
        showList(l.mapIndexed { i, s -> PRow(labels[i]) { openFolder(Uri.parse(s), remember = true) } }, "Recent folders")
    }

    private fun openUri(uri: Uri) {
        // THE APP'S OWN ANSWER TO "OPEN THIS", in one line, before anything else can fail. A picker return says what the
        // user chose; this says the app took it, so a row can follow pick -> open -> document without inferring the
        // middle step from the absence of an error.
        //
        // THE NAME IS LOOKED UP DEFENSIVELY. displayName queries the ContentResolver, so on a uri whose grant was revoked
        // it throws SecurityException - and this line sat before the guard that shows "No permission", so the instrument
        // crashed the Activity for exactly the case that guard exists for (S11Test, scratch build). A log line is not
        // free: anything that calls a function rather than formatting values has to be wrapped or moved after the guards.
        android.util.Log.i("KeyPort", "file.open name=" + (runCatching { displayName(uri) }.getOrNull() ?: "?"))
        showEditorColumn()      // a document the user asked for has to be visible, terminal or not
        closeOverlaySidebar()   // phone widths: the floating sidebar covers the status bar, so any file open closes it
        val existing = docs.indexOfFirst { it.uri == uri }
        if (existing >= 0) { recordRecent("recent_files", uri); active = existing; return }
        try {
            contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: SecurityException) {
            // Read-only share: keep at least the read grant so the tab survives a restart.
            try { contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) } catch (_: SecurityException) { }
        }
        Thread {
            try {
                // Size first, so an over-cap file is read only as far as its window: the rest is thrown away anyway.
                val knownSize = runCatching { contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } }.getOrNull()?.takeIf { it > 0 }
                // Only a known over-cap size buys the small read; with no size the cap has to stay the light cap, or a
                // provider that hides its length would silently show one window of a file that would have fit.
                val cap = if (knownSize != null && knownSize > LargeFileStrategy.LIGHT_MAX_BYTES) LargeOpen.VIEW_BYTES.toLong()
                          else LargeFileStrategy.LIGHT_MAX_BYTES + 1
                val bytes = contentResolver.openInputStream(uri)?.use { LargeOpen.readWindow(it, cap) }
                if (bytes == null) { runOnUiThread { openFailed("The file provider returned no data.", uri, IllegalStateException("null stream")) }; return@Thread }
                val name = displayName(uri)
                // A TEXT FILE OVER THE CAP BELONGS IN THE EDITOR, TRUNCATED, WITH ITS NOTE. This branch used to send
                // anything past the cap to the big viewer and return, so LargeOpen.prepare never ran on that path: the
                // "read-only, first 2 of N MB" note was never produced, and typing was "refused" by a surface that has
                // no typing to refuse. The viewer is the destination for a BINARY file - which is exactly what a null
                // from prepare below means - not for source that is merely large.
                val size = knownSize ?: bytes.size.toLong()
                val pr = LargeOpen.prepare(bytes, size)
                if (pr == null) { askBinary(name) { showBigViewer(name) { f -> contentResolver.openInputStream(uri)?.use { i -> f.outputStream().use { o -> i.copyTo(o) } } ?: error("cannot read") } }; return@Thread }
                val text = pr.text
                runOnUiThread {
                    // The file is already open: the run aimed at it can go now, and the pending id must not survive to
                    // the next file that opens.
                    if (docs.any { it.uri == uri }) {
                        pendingRunCmd?.let { id -> pendingRunCmd = null; active = docs.indexOfFirst { it.uri == uri }; runCmdId(id) }
                        return@runOnUiThread
                    }
                    // Replace an untouched empty untitled tab instead of stacking tabs.
                    val first = docs.singleOrNull()
                    if (first != null && first.uri == null && first.remote == null && !first.dirty && first.content.length == 0) docs.clear()
                    docs.add(Doc(uri, name, text).also { LargeOpen.apply(it, pr); it.diskMtime = diskMtimeOf(uri)
                        // What the tab last saw on disk: the guard's baseline is these bytes, so a file the app opens
                        // and never writes is not an unknown case - it is the bytes it read.
                        it.contentHash = ContentHash.of(bytes); it.contentSize = bytes.size; it.fileLength = size })
                    recordRecent("recent_files", uri)
                    prefs.edit().putString("recent_names", RecentNames.put(prefs.getString("recent_names", null), uri.toString(), name)).apply()
                    active = docs.size - 1
                    // A GLOBAL RUN AIMED AT A TREE SELECTION: the file it was aimed at is open now, so run it. The id
                    // is cleared before the call, so a run that opens another file cannot recurse through here.
                    pendingRunCmd?.let { id -> pendingRunCmd = null; runCmdId(id) }
                    pr.policy.takeIf { it.mode != FileMode.NORMAL }?.let { toast(it.reason) }
                }
            } catch (e: SecurityException) {
                android.util.Log.w("KeyPort", "open $uri: no read permission", e)
                runOnUiThread { openFailed("No permission to read this file. The app that sent it did not grant read access.", uri, e) }
            } catch (e: Exception) {
                android.util.Log.w("KeyPort", "open $uri failed", e)
                runOnUiThread { openFailed("Open failed: ${e.message ?: e.javaClass.simpleName}", uri, e) }
            }
        }.start()
    }

    /** A failed open stays on screen until dismissed (a toast is easy to miss) and says which file and why. */
    private fun openFailed(msg: String, uri: Uri, e: Throwable) {
        // A run aimed at this file has no file now, so it must not fire on the next one that opens.
        pendingRunCmd = null
        runCatching {
            showTrackedDialog("openfail", android.app.AlertDialog.Builder(this).setTitle("Cannot open file")
                .setMessage("$msg\n\n${uri}\n(${e.javaClass.simpleName})").setPositiveButton("OK", null).create())
        }.onFailure { toast(msg) }
    }

    /**
     * File: Save All - submit every modified tab, and say what could not be submitted.
     *
     * ONE TAB AT A TIME IS THE ONLY SAVE THERE IS. save() takes the active document (its first line is
     * `docs.getOrNull(active)`), and autosave on a focus change skips remote tabs, read-only tabs and unwritable ones in
     * silence, so a user with several tabs open has to visit each one. This walks them instead: the rule is
     * SaveAll.plan, a local tab goes through write() - the same call autosave makes - and a remote tab through save(),
     * which is where the server mtime check and the encoding conversion live, and is why active is moved for that one
     * tab and put back afterwards.
     *
     * A REMOTE TAB IS CHECKED BEFORE IT IS SUBMITTED, on a worker thread, with the same comparison save() makes: if the
     * server copy moved since the tab was opened, the tab is skipped as REMOTE_CHANGED and is NOT saved. Save All must
     * never be the way a stale overwrite happens.
     *
     * IT DOES NOT CLAIM A SAVE THAT HAS NOT LANDED. Both paths post their work to a thread, so the summary says
     * "Saving"; a write that fails afterwards surfaces through the save path's own toast and its log line, never through
     * a claim made here. The skips are counted by kind for the toast and logged one per tab with its name.
     */
    private fun saveAll() {
        if (docs.isEmpty()) { toast("Nothing to save"); return }
        val plans = docs.map { SaveAll.plan(it.dirty, it.uri != null || it.remote != null, it.readOnly, it.noWrite) }
        val remotes = docs.filterIndexed { i, d -> plans[i] == SaveAll.Plan.SAVE && d.remote != null }
        if (remotes.isEmpty()) { submitSaveAll(plans, emptySet()); return }
        Thread {
            val changed = remotes.filter { d ->
                val rp = d.remote ?: return@filter false
                val cur = runCatching { remoteFs.mtime(rp) }.getOrDefault(0L)
                d.remoteMtime != 0L && cur != 0L && cur != d.remoteMtime
            }.toSet()
            runOnUiThread { submitSaveAll(plans, changed) }
        }.start()
    }

    /** The submitting half of saveAll(), on the UI thread, once the remote check has answered. */
    private fun submitSaveAll(plans: List<SaveAll.Plan>, remoteChanged: Set<Doc>) {
        val final = docs.mapIndexed { i, d -> if (d in remoteChanged) SaveAll.Plan.REMOTE_CHANGED else plans[i] }
        val (saving, skipped) = SaveAll.count(final)
        val wasActive = active
        docs.forEachIndexed { i, d ->
            if (final[i] == SaveAll.Plan.REMOTE_CHANGED) android.util.Log.i("KeyPort", "save-all: skipped ${d.name}, the server copy changed")
            if (final[i] != SaveAll.Plan.SAVE) return@forEachIndexed
            if (d.remote != null) { active = i; save(false) } else write(d)
        }
        if (wasActive in docs.indices) active = wasActive
        skipped.forEach { android.util.Log.i("KeyPort", "save-all: skipped a tab, ${SaveAll.reason(it)}") }
        toast(SaveAll.summary(saving, skipped))
    }

    /**
     * AUTOSAVE AFTER A DELAY: one write, [autosaveDelayMs] after the last keystroke in a tab.
     *
     * WHY IT IS A TIMER AND NOT A SAVE PER EDIT. A write per keystroke would hammer the provider and put a truncated
     * file on disk between every pair of letters; the deadline moves with each edit ([AutoSave.deadline]), so a typed
     * word is one write at the end of it. One pending Runnable per tab, and a second edit cancels and re-arms it.
     *
     * IT WRITES THROUGH `write(..., auto = true)`, THE SAME CALL Ctrl+S MAKES. That is what keeps the promise the save
     * guard exists for: `write` asks [ExternalChange] whether the file still holds the bytes this tab last saw or wrote,
     * and a file changed on disk under the waiting tab is refused, said on the status line once per episode
     * (`save.autorefused`), left dirty with its text intact, and armed so the next Ctrl+S overwrites deliberately. A
     * delayed save therefore cannot be the thing that silently overwrites an edit made elsewhere - which is the whole
     * risk a save nobody asked for introduces.
     */
    private val autoSaveAt = java.util.concurrent.ConcurrentHashMap<Doc, Long>()
    private val autoSavePending = java.util.concurrent.ConcurrentHashMap<Doc, Runnable>()

    private fun setAutoSaveMode(m: AutosaveMode) {
        autosaveMode = m
        prefs.edit().putString("autosaveMode", m.id).putBoolean("autosave", autosave).apply()
        toast(when (m) {
            AutosaveMode.OFF -> "Auto save off"
            AutosaveMode.AFTER_DELAY -> "Auto save ${AutoSave.delayFor(m, autosaveDelayMs)} ms after the last edit"
            AutosaveMode.ON_FOCUS_CHANGE -> "Auto save when the app goes to the background"
        })
        android.util.Log.i("KeyPort", "autosave.mode mode=" + m.id + " delay=" + AutoSave.delayFor(m, autosaveDelayMs))
    }

    private fun autoSaveSoon(d: Doc) {
        val delay = AutoSave.delayFor(autosaveMode, autosaveDelayMs)
        if (delay <= 0) return
        autoSaveAt[d] = android.os.SystemClock.uptimeMillis()
        autoSavePending.remove(d)?.let { handler.removeCallbacks(it) }
        val r = Runnable { autoSaveFire(d) }
        autoSavePending[d] = r
        handler.postDelayed(r, delay.toLong())
    }

    private fun autoSaveFire(d: Doc) {
        autoSavePending.remove(d)
        val at = autoSaveAt[d] ?: return
        // THE MODE IS READ WHEN THE TIMER FIRES, NOT WHEN IT WAS ARMED. Turning autosave off cancels the pending write by
        // this line rather than by hunting down every armed Runnable, and a settings.json that changed the mode under a
        // waiting tab takes effect on the next edit.
        if (AutoSave.delayFor(autosaveMode, autosaveDelayMs) <= 0) { autoSaveAt.remove(d); return }
        // A LATE TIMER STILL SAVES, AN EARLY ONE DOES NOT. The deadline is checked against the edit the tab last made
        // rather than trusted from the timer, so a fire that arrives after another edit re-armed the tab does nothing
        // and the write happens on the timer that edit armed.
        if (!AutoSave.due(at, android.os.SystemClock.uptimeMillis(), autosaveDelayMs)) return
        autoSaveAt.remove(d)
        if (!docs.contains(d)) return
        // A REMOTE TAB IS A TARGET ONLY WHEN THE USER TURNED THAT ON BY NAME, and never both: a tab has one target.
        val local = d.uri != null
        val remote = d.remote != null && autosaveRemote
        if (!AutoSave.eligible(d.dirty, local || remote, !d.noWrite, d.isSettings || d.isKeys || d.isTasks)) {
            // A DECLINE IS NOT A SILENT NO-OP: the tab was edited, a timer was armed for it, and nothing was written.
            // The reason is one of these, and a row that reads no write can tell which without a second run.
            android.util.Log.i("KeyPort", "autosave.skip doc='" + d.name + "' dirty=" + d.dirty + " local=" + local +
                " remote=" + (d.remote != null) + " remoteAllowed=" + autosaveRemote + " writable=" + !d.noWrite +
                " ownPath=" + (d.isSettings || d.isKeys || d.isTasks))
            return
        }
        if (remote && !local) {
            // ONE UPLOAD AT A TIME PER TAB. A second upload started while the first is in flight reads a stamp the first
            // one is about to move, so it would refuse itself and leave the tab looking conflicted when it is not.
            if (remoteSaving.contains(d)) { autoSaveSoon(d); return }
            android.util.Log.i("KeyPort", "autosave.delay doc='" + d.name + "' target=server delay=" + AutoSave.delayFor(autosaveMode, autosaveDelayMs) + " dirty=" + d.dirty)
            saveRemote(d, auto = true)
            return
        }
        // ONE LINE, SO A ROW CAN TELL A TIMER THAT NEVER FIRED FROM A WRITE THAT WAS ASKED FOR: the guard's refusal and
        // the save's own begin/ok/refused lines follow this one.
        android.util.Log.i("KeyPort", "autosave.delay doc='" + d.name + "' target=disk delay=" + AutoSave.delayFor(autosaveMode, autosaveDelayMs) + " dirty=" + d.dirty)
        write(d, sync = false, auto = true)
    }

    private fun toggleAutoSaveRemote() {
        autosaveRemote = !autosaveRemote
        prefs.edit().putBoolean("autosaveRemote", autosaveRemote).apply()
        val delay = AutoSave.delayFor(autosaveMode, autosaveDelayMs)
        toast(when {
            !autosaveRemote -> "Auto save on the server off"
            delay <= 0 -> "Auto save on the server ON, but autosave itself is off: turn on 'File: Toggle Auto Save (after a delay)' first"
            else -> "Auto save on the server ON: a remote tab is uploaded ${delay} ms after the last edit, and refused if the server copy changed"
        })
        android.util.Log.i("KeyPort", "autosave.remote enabled=" + autosaveRemote + " delay=" + delay)
    }

    /**
     * THE UPLOAD PATH, ONCE, FOR THE HAND AND FOR THE TIMER.
     *
     * It was inline in [save] and only the hand could reach it. Both callers want the same three steps - read the
     * server's stamp, ask [RemoteGuard], upload - and they differ only in what a refusal does: the hand arms the
     * overwrite for the next Ctrl+S, and the timer does not, because an armed autosave would turn the next tick into an
     * overwrite of a file the tab never read. A refusal either way says so on the status line (`save.autorefused`) or
     * in a toast, and a failed upload never leaves the tab looking saved.
     *
     * [auto] is also what makes the guard strict: a stamp it cannot read refuses rather than writes.
     */
    private val remoteSaving = java.util.Collections.synchronizedSet(HashSet<Doc>())

    private fun saveRemote(doc: Doc, auto: Boolean) {
        val rp = doc.remote ?: return
        // Snapshot on the UI thread: the upload runs on another thread while the user keeps typing.
        val snap = doc.content.toString()
        val encBefore = doc.enc
        if (auto) remoteSaving.add(doc)
        Thread {
            try {
                val cur = runCatching { remoteFs.mtime(rp) }.getOrDefault(0L)
                val verdict = RemoteGuard.decide(doc.remoteMtime, cur, doc.overwriteArmed, strict = auto)
                if (verdict != RemoteGuard.Verdict.SAVE) {
                    if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, LspOutcome.save("refused", doc.name, rp, snap.length, snap.hashCode()) +
                        " recordedMtime=" + doc.remoteMtime + " serverMtime=" + cur + " verdict=" + verdict.name.lowercase() + " strict=" + auto)
                    runOnUiThread {
                        // A REFUSAL THE USER ASKED FOR ARMS THE OVERWRITE; ONE NOBODY ASKED FOR DOES NOT.
                        if (!auto) doc.overwriteArmed = true
                        val msg = when {
                            verdict == RemoteGuard.Verdict.UNVOUCHED ->
                                "Cannot tell whether the server copy of " + doc.name + " changed. Ctrl+S again to overwrite it"
                            doc.remoteMtime == 0L -> "Could not check the server copy when you opened it. Ctrl+S again to overwrite."
                            else -> "File changed on the server since you opened it. Ctrl+S again to overwrite."
                        }
                        if (auto) { if (!doc.externalSaid) { doc.externalSaid = true; say("save.autorefused", msg) } } else toast(msg)
                    }
                    return@Thread
                }
                val (rbytes, rinfo) = EncodingTools.encodeOrUtf8(snap, encBefore ?: EncodingInfo("UTF-8", false, LineEnding.LF, false, false, true))
                val converted = encBefore != null && rinfo !== encBefore
                remoteFs.writeBytes(rp, rbytes)
                val nm = runCatching { remoteFs.mtime(rp) }.getOrDefault(0L)
                runOnUiThread {
                    if (converted) doc.enc = rinfo
                    if (doc.content.toString() == snap) doc.dirty = false
                    doc.closeArmed = false; doc.overwriteArmed = false; doc.externalSaid = false; doc.remoteMtime = nm; doc.gitBaseState = 0; listOfNotNull(ed1 as? KpEditor, ed2 as? KpEditor).forEach { scheduleGitMarks(it) }
                    diffView?.onSaved(doc.remote)
                    // A TIMER THAT WORKED SAYS SO IN THE LOG AND NOT ON THE SCREEN: one toast per keystroke pause is the
                    // noise that makes people turn autosave off, and the dirty marker clearing is the visible signal.
                    if (auto) android.util.Log.i("KeyPort", "autosave.remote ok doc='" + doc.name + "' bytes=" + rbytes.size + " dirty=" + doc.dirty)
                    else toast(if (converted) "Uploaded ${doc.name} as UTF-8: ${encBefore?.charset} cannot hold some characters" else "Uploaded ${doc.name}")
                }
            } catch (e: Throwable) {
                runOnUiThread {
                    if (auto) {
                        if (!doc.externalSaid) { doc.externalSaid = true; say("save.autorefused", "Upload failed: " + e.message + ". Your text is kept in the tab") }
                        android.util.Log.i("KeyPort", "autosave.remote failed doc='" + doc.name + "' error=" + e.message)
                    } else toast("Upload failed: ${e.message}")
                }
            } finally {
                if (auto) remoteSaving.remove(doc)
            }
        }.start()
    }

    private fun save(saveAs: Boolean) {
        val doc = docs.getOrNull(active) ?: return
        if (doc.isSettings) { saveSettings(doc); return }
        if (doc.isKeys) { saveKeys(doc); return }
        if (doc.isTasks) { saveTasks(doc); return }
        if (doc.readOnly) { toast("Read-only: ${doc.note ?: "large file"}"); return }
        val rp = doc.remote
        if (rp != null && !saveAs) { saveRemote(doc, auto = false); return }
        if (doc.uri == null || saveAs) launchSavePicker(doc.name)
        else if (formatOnSave && doc.scope == "source.python") formatThenWrite(doc)
        else write(doc)
    }

    private fun diskMtimeOf(uri: Uri): Long = runCatching {
        contentResolver.query(uri, arrayOf(android.provider.DocumentsContract.Document.COLUMN_LAST_MODIFIED), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else 0L
        } ?: 0L
    }.getOrDefault(0L)

    /**
     * SAVE AS, AND ONLY SAVE AS. The tab has never seen this target, the picker has already asked the user whether to
     * replace it, and there is no baseline of theirs to protect - so the guard must not ask a second time. Without
     * this, a Save As onto a file whose provider reports no stamp would come back as UNVOUCHED and demand a second
     * Ctrl+S for a save the user had just confirmed in the picker.
     *
     * IT IS A FUNCTION AND NOT A FLAG AT THE CALL SITE ON PURPOSE. A named boolean at a call site reads like
     * something to copy; this name says what it is, there is exactly one of them, and SaveGuardTest asserts that the
     * only place the adopt flag is passed is inside this function, which is called from the Save As result callback
     * and nowhere else.
     */
    private fun writeNewTarget(doc: Doc) = write(doc, adoptBaseline = true)

    private fun write(doc: Doc, sync: Boolean = false, auto: Boolean = false, adoptBaseline: Boolean = false) {
        val uri = doc.uri ?: return
        if (doc.noWrite) { if (!sync) toast("No write access to ${doc.name}. Use Save As (Ctrl+Shift+S)"); return }
        val text = doc.content.toString()
        val info = doc.enc ?: EncodingInfo("UTF-8", false, LineEnding.LF, false, false, true)
        // What this save is about to write, logged before the write and again after it: a row can then tell a lost
        // Ctrl+S (no line at all) from a save that wrote the text from before an edit (a line whose hash is not the
        // buffer's). See LspOutcome.save.
        if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, LspOutcome.save("begin", doc.name, uri.toString(), text.length, text.hashCode()))
        val recordedMtime = doc.diskMtime
        val recordedHash = doc.contentHash
        val recordedSize = doc.contentSize
        val recordedFileLength = doc.fileLength
        // The write truncates the target first: make sure a recoverable copy of the text is on disk before it starts.
        // It runs before the guard decides, so a refused save still leaves the user's text recoverable.
        saveHot(true)
        val job = Runnable {
            // THE GUARD ASKS ABOUT THE FILE'S BYTES, NOT ABOUT A TIMESTAMP THE APP DOES NOT CONTROL. Run 47760415002
            // refused PY4C twice with the numbers in it: the read taken right after the app's own write returned the
            // value recorded BEFORE that write (recordedMtime == wroteMtime to the millisecond), and 22 s later the
            // same row reported a stamp 48 s and 57 s further on with no write by anyone. The provider's stamp is on a
            // constant +7200 s offset (the device's timezone) across all 18 save lines of that run, so the values were
            // comparable and the arithmetic fine - the read-back was stale. Asking "does the file still hold what I
            // last saw?" is answered by the file, and cannot be made stale by when the provider decides to stamp it.
            //
            // The read happens on this thread, not on the UI thread, and only when there is a baseline hash to compare
            // against: with no baseline the timestamp branch decides and reading the file would prove nothing.
            //
            // NOT ATOMIC, AND SAYING SO ON PURPOSE. Another process can write the file between this read and the write
            // below on any OS, and DocumentsContract offers no compare-and-swap to close that. What this buys is that
            // the window is microseconds of straight-line code on one thread instead of a decision taken on the UI
            // thread and a write issued later on another. A reader who sees a compare and a write in one function will
            // assume it is atomic; it is not, and moving either half to another thread reopens the window this guard
            // exists to close.
            val currentBytes = if (recordedHash != null) runCatching { contentResolver.openInputStream(uri)?.use { LargeOpen.readCapped(it) } }.getOrNull() else null
            val currentHash = currentBytes?.let { ContentHash.of(it) }
            val currentSize = currentBytes?.size ?: 0
            val diskNow = diskMtimeOf(uri)
            // THE FILE'S OWN LENGTH, BESIDE THE WINDOW IT SHOWS. readCapped above returns the same first window the tab
            // loaded, so for a file over the cap the hash and size above are both blind past it; the descriptor's length
            // is not. Read here, BEFORE the write, so a length compared after it cannot refuse every save.
            val diskLength = runCatching {
                contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: 0L
            }.getOrNull() ?: 0L
            val verdict = if (adoptBaseline) ExternalChange.Verdict.SAVE
                else ExternalChange.decide(recordedHash, recordedSize, recordedMtime, currentHash, currentSize, diskNow,
                    recordedFileLength, diskLength)
            // THE ARM IS READ ONCE, HERE, AND CARRIED INTO THE OK LINE. It decides whether the guard is consulted at all,
            // so a save that went through armed has to say so - otherwise "the guard let it through" and "the guard was
            // never asked" are the same reading, which is exactly the ambiguity a reproduced overwrite ran into.
            val armedAtGuard = doc.overwriteArmed
            if (verdict != ExternalChange.Verdict.SAVE && !armedAtGuard) {
                // The whole refusal on one line: the two mtimes, the two hashes and the two sizes, so the next refusal
                // can be diagnosed from the log alone rather than from a re-run.
                if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, LspOutcome.save("refused", doc.name, uri.toString(), text.length, text.hashCode()) +
                    " recordedMtime=" + recordedMtime + " diskMtime=" + diskNow +
                    " recordedHash=" + (recordedHash ?: "unknown") + " diskHash=" + (currentHash ?: "unknown") +
                    " recordedSize=" + recordedSize + " diskSize=" + (if (currentBytes != null) currentSize.toString() else "unknown") +
                    " recordedFileLength=" + recordedFileLength + " diskFileLength=" + diskLength +
                    " verdict=" + verdict.name.lowercase() + " why=" +
                    (if (verdict == ExternalChange.Verdict.UNVOUCHED) "cannot-tell" else "changed-on-disk"))
                // THE REFUSAL NAMES THE TWO READINGS IT COMPARED, in the log and on screen. "changed on disk" alone leaves
                // the next person unable to tell a real edit from a stale baseline, and the lengths are what say which.
                //
                // AN AUTOSAVE THAT REFUSES DOES NOT DO SO IN SILENCE. Autosave runs without the user asking, so a refusal
                // that said nothing left their work unsaved with no reason to look: the file changed under the tab,
                // autosave declined, and the tab still read as saved. It says so on the status line - the channel this
                // app already speaks on - once per episode rather than once per timer cycle. A save that lands clears
                // the flag.
                //
                // AND IT DOES NOT ARM THE OVERWRITE, WHICH IS THE ONE THING THIS PATH USED TO DO THAT IT MUST NOT.
                // Arming means "the next save may overwrite what is on the disk without asking again". The hand may
                // arm that, because the hand is the user deciding after being told; a timer cannot, or the next pause in
                // typing becomes an overwrite of a file this tab never read - the exact silent write autosave exists to
                // avoid. A refusal nobody asked for therefore leaves the tab dirty and refuses again, quietly, until the
                // user presses Ctrl+S, which refuses once and arms it in their own name.
                runOnUiThread {
                    if (!auto) doc.overwriteArmed = true
                    // A REFUSAL SAYS WHICH OF THE TWO IT IS. "changed on disk" is a claim about the file; UNVOUCHED is
                    // the guard admitting it cannot tell, and telling the user so instead of inventing an explanation.
                    val msg = if (verdict == ExternalChange.Verdict.UNVOUCHED)
                        "Cannot tell whether ${doc.name} changed on disk. Ctrl+S again to overwrite it"
                    else "${doc.name} changed on disk (" + (if (recordedFileLength > 0) "$recordedFileLength" else "?") +
                        " -> " + (if (diskLength > 0) "$diskLength" else "?") + " bytes). Save again to overwrite it"
                    if (auto) { if (!doc.externalSaid) { doc.externalSaid = true; say("save.autorefused", msg) } } else toast(msg)
                }
                return@Runnable
            }
            try {
                val (bytes, usedInfo) = EncodingTools.encodeOrUtf8(text, info)
                val converted = usedInfo !== info
                contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                    ?: error("cannot open file for writing")
                val back = runCatching { contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
                if (back != null && !SaveVerify.matches(bytes, back)) error("verify failed: file on disk differs after write; your text is kept in the tab")
                if (lspLogEnabled) android.util.Log.i(LspOutcome.TAG, LspOutcome.save("ok", doc.name, uri.toString(), text.length, text.hashCode())
                    + " wrote=" + (back?.size ?: -1) + " buffer=" + doc.content.length + "/" + doc.content.toString().hashCode())
                runOnUiThread {
                    if (doc.content.toString() == text) doc.dirty = false
                    doc.closeArmed = false
                    doc.overwriteArmed = false
                    doc.externalSaid = false
                    // The baseline for the next save is the bytes THIS save put on disk, after the charset and BOM
                    // decisions - never the in-memory text, which would not match a file that carries a BOM, a CRLF
                    // line ending or a charset that is not UTF-8.
                    doc.contentHash = ContentHash.of(bytes)
                    doc.contentSize = bytes.size
                    // A SAVE MOVES THE BASELINE THE BREAKPOINTS ARE STORED AGAINST. Without this the next open would
                    // compare the lines against the file as it was before this save and drop them - the breakpoints
                    // would die on the first save rather than on a real change, which is the worst of both rules.
                    if (doc.breakpoints.isNotEmpty()) saveBreakpoints(doc)
                    // The length baseline moves with the write, or the next save compares the file it just wrote against
                    // the length it had before, and every save after an edit that changed the length would refuse.
                    doc.fileLength = (back?.size?.toLong() ?: bytes.size.toLong())
                    // The same values as the refusal line, so a refusal's numbers have something to be compared
                    // against: recordedMtime and diskMtime are the pair the guard saw, wroteMtime is what the file
                    // reports after this write, and wroteHash is the bytes this save actually wrote.
                    val wroteMtime = diskMtimeOf(uri)
                    doc.diskMtime = wroteMtime
                    // TWO READS, TWO SECONDS APART, BOTH ON THE OK LINE - a log-only measurement kept from 125dc4c3,
                    // so the next save says whether the stale read-back is replaced by the true value on the next
                    // read. Nothing decides from wroteMtime2.
                    if (lspLogEnabled) handler.postDelayed({
                        val wroteMtime2 = diskMtimeOf(uri)
                        // THE OK LINE CARRIES WHAT THE REFUSAL LINE CARRIES. It used to print the stamps and the hash it
                        // wrote and nothing about the decision, so a save that went through could not say which branch
                        // allowed it - and the case that matters most, a write that lands, was the least instrumented
                        // line in the save path. verdict= is the branch, armed= says whether the guard was consulted at
                        // all, read= says whether the file was re-read, and the two hash/size/length pairs are what the
                        // branch compared.
                        android.util.Log.i(LspOutcome.TAG, "op=save result=ok file=" + doc.name +
                            " bytes=" + bytes.size + " uri=" + uri + " verdict=" + verdict.name.lowercase() +
                            " armed=" + armedAtGuard + " read=" + (if (currentBytes != null) "ok" else "none") +
                            " recordedMtime=" + recordedMtime + " diskMtime=" + diskNow +
                            " wroteMtime=" + wroteMtime + " wroteMtime2=" + wroteMtime2 +
                            " recordedHash=" + (recordedHash ?: "unknown") + " diskHash=" + (currentHash ?: "unknown") +
                            " recordedSize=" + recordedSize + " diskSize=" + (if (currentBytes != null) currentSize.toString() else "unknown") +
                            " recordedFileLength=" + recordedFileLength + " diskFileLength=" + diskLength +
                            " wroteHash=" + doc.contentHash)
                    }, 2000L)
                    if (converted) { doc.enc = usedInfo; toast("Saved ${doc.name} as UTF-8: ${info.charset} cannot hold some characters") }
                    else toast("Saved ${doc.name}")
                    // Extension may have changed (save as): re-apply language.
                    if (docs.getOrNull(active) === doc) editor?.let { it.setEditorLanguage(editorLanguage(doc)) }
                }
            } catch (e: java.io.FileNotFoundException) {
                // Some providers refuse writes with EACCES surfaced as FileNotFoundException.
                doc.noWrite = true
                runOnUiThread { toast("Cannot write ${doc.name} (${e.message?.take(60)}). Use Save As (Ctrl+Shift+S)") }
            } catch (e: SecurityException) {
                doc.noWrite = true
                runOnUiThread { toast("No write access to ${doc.name} (shared read-only). Use Save As (Ctrl+Shift+S)") }
            } catch (e: Exception) {
                runOnUiThread { toast("Save failed: ${e.message}") }
            }
        }
        if (sync) job.run() else Thread(job).start()
    }

    // A TAB THE USER CLOSED IS NOT A TAB TO RECREATE. restoreSession()'s background load lands on the UI thread later,
    // and on a start with nothing to restore it called startDoc() whenever docs was empty - so closing Welcome while
    // that load was still running brought it straight back. This is the mirror of the guard beside it, which protects a
    // tab the user OPENED meanwhile; this one protects a tab the user CLOSED.
    private var tabClosedByUser = false

    private fun restoreSession() {
        val saved = prefs.getString("open", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()
        val act = prefs.getInt("active", 0)
        val orderKeys = prefs.getString("order", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()
        val activeKey = prefs.getString("activeKey", null)
        val metas = HotStore.metaDecode(prefs.getString("hotmeta", null))
        // Parsed once: both restore branches below ask the same question and must answer it the same way.
        val eols = HotStore.eolDecode(prefs.getString("hoteol", null))
        Thread {
            val loaded = ArrayList<Doc>()
            for (s in saved) {
                val uri = Uri.parse(s)
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { LargeOpen.readCapped(it) } ?: continue
                    val size = (runCatching { contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } }.getOrNull()?.takeIf { it > 0 }) ?: bytes.size.toLong()
                    val prepared = LargeOpen.prepare(bytes, size) ?: continue
                    loaded.add(Doc(uri, displayName(uri), prepared.text).also { LargeOpen.apply(it, prepared); it.diskMtime = diskMtimeOf(uri)
                        it.contentHash = ContentHash.of(bytes); it.contentSize = bytes.size; it.fileLength = size })
                } catch (_: Exception) {
                }
            }
            // Unsaved tabs (hot exit). A tab whose file can no longer be opened still comes back, with its text.
            val unavailable = ArrayList<String>()
            for (e in HotStore.load(java.io.File(filesDir, "hot"), prefs.getString("hotnames", null))) {
                if (e.uri == "-") {
                    loaded.add(Doc(null, e.name, e.text).also {
                        it.hotId = e.id; it.dirty = true
                        val meta = metas[e.id]
                        if (meta != null && meta.remote != null) { it.remote = meta.remote; it.remoteMtime = meta.remoteMtime }
                        // The charset hot-exit stored, so a windows-1252 file on the server is not uploaded as UTF-8
                        // after a restart; an older store has none and restores as UTF-8, as it always did.
                        it.enc = HotStore.restoredEncoding(meta, eols[e.id])
                        // Debug builds only: the restore rows read this line to know which branch ran.
                        if (perfLog) android.util.Log.i("KeyPort", "restore branch=hot-only-remote")
                        if (it.remote != null) { /* a server file that happens to be named settings.json is not the app settings */ } else if (e.name == "settings.json") it.isSettings = true else if (e.name == "keybindings.json") it.isKeys = true
                        // A restored copy that equals the file on disk is not an unsaved change.
                        val disk = if (it.isKeys) (if (keysFile.exists()) keysFile.readText() else "[\n]\n") else if (it.isSettings && settingsFile.exists()) settingsFile.readText() else null
                        if (disk != null && disk == e.text) it.dirty = false
                    })
                } else {
                    val k = loaded.indexOfFirst { it.uri?.toString() == e.uri }
                    if (k >= 0) { val same = loaded[k].content.toString() == e.text; if (perfLog) android.util.Log.i("KeyPort", "restore branch=reopen"); loaded[k] = Doc(loaded[k].uri, loaded[k].name, e.text).also { it.hotId = e.id; it.dirty = !same
                        // The unsaved buffer keeps the encoding hot exit stored. The file on disk is what the tab will
                        // overwrite, not what it is: re-detecting it here made a UTF-16LE tab come back as whatever the
                        // file had been rewritten to, and save in that instead. An older store has no charset and keeps
                        // the file's own detection, as it always did.
                        it.enc = HotStore.restoredEncoding(metas[e.id], eols[e.id]) ?: loaded[k].enc
                        // Keep the mtime the unsaved text was based on: if the file changed meanwhile, Save must warn instead of overwriting.
                        it.diskMtime = metas[e.id]?.diskMtime?.takeIf { t -> t != 0L } ?: loaded[k].diskMtime
                        // The bytes the unsaved text was based on, from the store - NOT loaded[k]'s, which are the
                        // file as it is right now: a tab that was killed, edited elsewhere and restarted would then
                        // treat the other app's bytes as its own baseline and overwrite them without a word.
                        it.contentHash = metas[e.id]?.hash; it.contentSize = metas[e.id]?.size ?: 0 } }
                    else {
                        loaded.add(Doc(Uri.parse(e.uri), e.name, e.text).also { it.hotId = e.id; it.dirty = true; it.enc = HotStore.restoredEncoding(metas[e.id], eols[e.id]); if (perfLog) android.util.Log.i("KeyPort", "restore branch=hot-only") })
                        unavailable.add(e.name)
                    }
                }
            }
            if (unavailable.isNotEmpty()) runOnUiThread { toast("Recovered unsaved text of ${unavailable.joinToString()} (original file unavailable: use Save As)") }
            runOnUiThread {
                loaded.forEach { if (it.uri == null && it.name == "Welcome" && it.content.isEmpty()) it.isWelcome = true }
                if (!showWelcomeOn) loaded.removeAll { it.isWelcome }
                // Put the tabs back in their old order (hot-only tabs used to land after all file tabs).
                if (orderKeys.isNotEmpty()) loaded.sortBy { HotStore.orderOf(orderKeys, docKey(it)) }
                docs.addAll(0, loaded)
                if (docs.isEmpty()) { if (!tabClosedByUser) startDoc() } else if (docs.size > loaded.size) { /* a doc was opened meanwhile */ }
                val byKey = if (activeKey != null) docs.indexOfFirst { docKey(it) == activeKey } else -1
                active = (if (byKey >= 0) byKey else act).coerceIn(0, (docs.size - 1).coerceAtLeast(0))
                editor?.tag = null
                viewQueue.onRestored()?.let { openUri(Uri.parse(it)) }
                handleViewIntent(intent)
            }
        }.start()
    }

    private var hotSavedAt = 0
    private var hotSig = ""

    /** Open local URIs and the active index, so a kill (no onPause) still restores the tab set. */
    private fun docKey(d: Doc): String = d.uri?.toString() ?: d.hotId
    private fun persistOpen() {
        prefs.edit().putString("open", docs.mapNotNull { it.uri?.toString() }.joinToString("\n")).putInt("active", active)
            .putString("order", docs.joinToString("\n") { docKey(it) }).putString("activeKey", docs.getOrNull(active)?.let { docKey(it) }).apply()
    }
    private val hotLock = Any()
    private val hotTick = object : Runnable {
        override fun run() {
            val sig = docs.size.toString() + "|" + active + "|" + docs.joinToString("\n") { (it.uri?.toString() ?: "-") + "\t" + it.name }
            if (edits != hotSavedAt || sig != hotSig) { hotSig = sig; saveHot(false); persistOpen() }
            handler.postDelayed(this, 5000)
        }
    }

    /** Hot exit: keep unsaved tabs (untitled and edited files) across process death. Also runs every 5 s while edits happen. */
    private fun saveHot(sync: Boolean) {
        hotSavedAt = edits
        val u = docs.filter { (it.remote != null && it.dirty) || (it.remote == null && ((it.uri == null && it.content.length > 0) || (it.uri != null && it.dirty))) }
        val meta = HotStore.metaEncode(u.associate { it.hotId to HotStore.Meta(it.diskMtime, it.remoteMtime, it.remote, it.enc?.charset, it.enc?.bom == true, it.contentHash, it.contentSize) })
        val items = u.map { HotStore.Entry(it.hotId, if (it.remote != null) "-" else it.uri?.toString() ?: "-", it.name, it.content.toString()) }
        val eols = HotStore.eolEncode(u.mapNotNull { d -> d.enc?.let { d.hotId to it.lineEnding } }.toMap())
        val job = Runnable {
            synchronized(hotLock) {
                HotStore.save(java.io.File(filesDir, "hot"), items)
                prefs.edit().remove("hotnames").putString("hoteol", eols).putString("hotmeta", meta).apply()
            }
        }
        if (sync) job.run() else Thread(job).start()
    }

    /** Set when a picker covers this activity, so onResume can tell "the picker is gone" from "it is still in front". */
    private var pickerSawStop = false

    /**
     * Set in onCreate when the three picker flags come back TRUE from saved state, and consumed by the first onResume.
     *
     * THE STRAND THIS EXISTS FOR. pickerSawStop is an ordinary field: it is set by onStop and onPause, it is NOT saved, and
     * a recreated activity starts with it false. So after a recreation that restores folderPickerOpen true - the picker's
     * process killed, its task removed, or it finishing by itself while the app sat behind it - onResume finds the mark
     * false, skips the release block entirely, and the restored true is never cleared: every later Ctrl+Shift+O logs
     * "folder.picker ignored, one is already open" for the life of the process.
     *
     * The evidence that no result is coming is the restore itself plus a resume with the flag still set: a result is
     * delivered BEFORE onResume, so if one had arrived the callback would have cleared the flag first. That is why this
     * needs no lifecycle change - only the fact that this instance was born from a restore.
     */
    private var restoredPickerFlags = false

    override fun onStop() {
        if (folderPickerOpen || filePickerOpen || savePickerOpen) pickerSawStop = true
        super.onStop()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean("keyport.folderPickerOpen", folderPickerOpen)
        outState.putBoolean("keyport.filePickerOpen", filePickerOpen)
        outState.putBoolean("keyport.savePickerOpen", savePickerOpen)
    }

    /**
     * WHETHER THIS WINDOW HAS THE INPUT FOCUS, SAID OUT LOUD. dispatchKeyEvent logs every key before any branch
     * (dpad-key, :2570), so a chord that produces no line at all did not reach this activity - and until now nothing
     * recorded the one fact that explains it: whether the app's window was focused at the time. A dialog left up, the
     * system Settings screen opened from the ALLOW prompt, or any overlay that took the window shows here and nowhere
     * else. Log only; nothing decides from it.
     */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // ENOUGH TO PLACE IT IN A SEQUENCE. This fires on ordinary transitions too, so a bare focus=false among two
        // hundred others decides nothing: the app's own focus, whether the panel and the terminal are on screen, how
        // many dialogs are up and whether the editor view holds the focus are what turn the line into an interval.
        // dialogs= COUNTS THIS APP'S OWN DIALOGS AND NOTHING ELSE. It was read as "nothing is in front of me" while a
        // system window - the folder picker's own confirmation, a Settings screen opened from the ALLOW prompt - was over
        // the app, and the line said dialogs=0 truthfully: those windows are not tracked here and cannot be. A field that
        // answers a narrower question than its name suggests is how a reader concludes the opposite of what it says, so
        // the field now says what it counts.
        android.util.Log.i("KeyPort", "window focus=$hasFocus focus=$focus panel=${if (panelVisible()) sidePanel.name.lowercase() else "none"} sidebar=${if (sidebar) 1 else 0} term=${if (termOpen) 1 else 0} dialogs=$dialogsUp(kp-only) edFocus=${editor?.hasFocus()}")
    }

    /**
     * DIALOGS THAT OWN THE WINDOW, COUNTED. A dialog takes input focus while it is up, so keys go to it and not to
     * dispatchKeyEvent - which is invisible unless something says so. Every dialog in this activity goes through here,
     * so the count on the window line is the number of windows that could be holding the keyboard.
     */
    private var dialogsUp = 0

    private fun showTrackedDialog(name: String, dlg: android.app.AlertDialog) {
        dlg.setOnDismissListener {
            dialogsUp = (dialogsUp - 1).coerceAtLeast(0)
            android.util.Log.i("KeyPort", "dialog dismissed name=$name up=$dialogsUp")
        }
        dialogsUp++
        android.util.Log.i("KeyPort", "dialog shown name=$name up=$dialogsUp")
        dlg.show()
    }

    override fun onResume() {
        super.onResume()
        // A RESTORED FLAG WHOSE PICKER NEVER CAME BACK WOULD WEDGE THE COMMANDS FOR THE LIFE OF THE PROCESS. The saved-state
        // restore closed the rotation hole and opened this one: if the picker is recreated away - its process killed, the
        // task removed, or it finishing by itself while the app sits in the background - the result registry delivers
        // nothing, so the restored true is never cleared and every later launch early-returns. The evidence that the
        // picker is gone is the app being back in front: a result is delivered BEFORE onResume, so a flag still set here,
        // after the activity was stopped by a picker covering it, means no result is coming. Released with its own line,
        // so a stuck flag reads differently from the guard doing its job.
        // THE RESTORED CASE, RELEASED BY THE RESTORE ITSELF. A flag carried through recreation whose picker never came back
        // has no result coming - a result is delivered before onResume, so the callback would have cleared it first - and
        // pickerSawStop cannot say so because it does not survive the recreation. Its own line, so a run can tell this
        // path from the stopped-then-resumed one instead of reading one release as the other.
        if (restoredPickerFlags) {
            restoredPickerFlags = false
            if (folderPickerOpen || filePickerOpen || savePickerOpen) {
                android.util.Log.i("KeyPort", "picker.flag released reason=restored-no-result folder=$folderPickerOpen file=$filePickerOpen save=$savePickerOpen")
                folderPickerOpen = false
                filePickerOpen = false
                savePickerOpen = false
            }
        }
        if (pickerSawStop) {
            pickerSawStop = false
            if (folderPickerOpen || filePickerOpen || savePickerOpen) {
                android.util.Log.i("KeyPort", "picker.flag released reason=no-result-after-resume folder=$folderPickerOpen file=$filePickerOpen save=$savePickerOpen")
                folderPickerOpen = false
                filePickerOpen = false
                savePickerOpen = false
            }
        }
        refreshAllFiles()
        handler.removeCallbacks(hotTick)
        handler.postDelayed(hotTick, 5000)
    }

    override fun onPause() {
        handler.removeCallbacks(hotTick)
        saveHot(true)
        // Never write on the main thread here (slow providers cause ANR). The hot copy above already protects the text.
        if (autosave) docs.filter { it.dirty && it.uri != null && !it.noWrite }.forEach { write(it, sync = false, auto = true) }
        super.onPause()
        persistOpen()
    }

    private fun displayName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        } ?: (uri.lastPathSegment ?: "file")

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()

    /**
     * True when this keystroke was swallowed by a truncated tab, after announcing the truncation the first time.
     *
     * Only a tab whose note says the file is cut speaks: a read-only tab with no note has nothing to explain, and a
     * writable tab is not read-only at all. A shortcut is not a swallowed keystroke - Ctrl+S and Ctrl+F work in a
     * truncated tab - so only a key that would have inserted text counts, and the announcement is not spent on one.
     */
    private fun refuseTyping(doc: Doc, ev: android.view.KeyEvent): Boolean {
        if (ev.action != android.view.KeyEvent.ACTION_DOWN) return false
        if (!doc.readOnly) return false
        val note = doc.statusNote ?: return false
        if (ev.isCtrlPressed || ev.isAltPressed || ev.unicodeChar == 0) return false
        // The toast is for the person at the screen; the log line is for the row that has to count the announcement,
        // because a toast never reaches a uiautomator dump. Both are spent on the same first keystroke and on no other.
        val refusal = LspOutcome.refuse(doc.refusalAnnounced, doc.name, doc.caretLine, doc.caretCol, note)
        if (!doc.refusalAnnounced) {
            doc.refusalAnnounced = true
            toast(note)
            if (lspLogEnabled && refusal != null) android.util.Log.i(LspOutcome.TAG, refusal)
        }
        return true
    }
    /**
     * A git action the user asked for says something when it did not happen: git's own refusal, or the exception.
     * A tap that did nothing and said nothing reads exactly like a tap that worked.
     */
    private fun sayIfFailed(said: String) {
        if (said.contains("fatal") || said.contains("error:") || said.startsWith("Failed:"))
            toast(said.lineSequence().firstOrNull()?.trim().orEmpty().take(140))
    }
}
