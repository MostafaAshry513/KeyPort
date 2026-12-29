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
    private fun problemsFor(doc: Doc?): List<Diag> = problemsView(doc).first

    // The server's own type in the panel's terms: the palette's rows are [Diag], and lspDiags holds [Diagnostic]. The
    // conversion the LSP push already does inline, named once so the two readers of that map cannot disagree with it.
    private fun toDiag(d: Diagnostic): Diag = Diag(
        d.range.start.line, d.range.start.character, if (d.severity == 1) 1 else 2,
        d.message, d.source, d.code, if (d.code == "E999") "parse" else null,
    )

    /**
     * The problems this document is shown, and whether they are a memory rather than a reading.
     *
     * THREE SILENCES, ONE SENTENCE UNTIL NOW. A file never checked, a file whose list belongs to the tab the user left,
     * and a file checked and found clean all drew an empty palette saying "No problems". Only the third is a reading.
     * A list that this document's uri still holds from an earlier check is shown instead - labelled, because a count of
     * what was found in older text is not a count of what is in this text - and the absence of any list is named as what
     * it is rather than answered.
     */
    private fun problemsView(doc: Doc?): Pair<List<Diag>, Boolean> {
        if (doc != null && problemsDoc === doc) return problems to false
        val remembered = doc?.let { d -> lspDiags[lspUri(d)] }.orEmpty().map { toDiag(it) }
        return remembered to remembered.isNotEmpty()
    }

    /**
     * Every file's problems, for the palette: the reading the current document has, and what each uri still holds.
     *
     * THE PANEL SHOWED ONE FILE BECAUSE IT ASKED ONE LIST. lspDiags already holds a list per uri - the server's last push
     * for each file opened this session - so the panel asks all of them, and the reading for the current document wins
     * for the uri it was taken for, because that is the one the squiggles and the status bar are showing.
     *
     * Ordered by uri so the rows do not move between two openings of the same palette. The name travels with each row and
     * the caller prints it only when there is more than one file to tell apart.
     */
    private fun problemsEverywhere(): List<ProblemRow> {
        val shown = docs.getOrNull(active)
        val liveUri = shown?.let { lspUri(it) }
        val fresh = shown != null && problemsDoc === shown
        val byUri = LinkedHashMap<String, List<Diag>>()
        for ((u, ds) in lspDiags) if (ds.isNotEmpty()) byUri[u] = ds.map { toDiag(it) }
        if (shown != null) {
            val rows = problemsView(shown).first
            if (rows.isNotEmpty()) byUri[lspUri(shown)] = rows
        }
        return byUri.entries.sortedBy { it.key }.flatMap { (u, ds) ->
            // A LIST IS A READING ONLY FOR THE DOCUMENT THAT PRODUCED IT. Every other uri's rows are what a check found
            // the last time that file was open - the close-and-reopen case - and the row says so. The current document's
            // own list is live and carries no label.
            val lastChecked = !(fresh && u == liveUri)
            // THE LIST OPENS AT THE CARET, NOT AT LINE 2: see ProblemRows.fromCaret. Only the live document's own list is
            // rotated - a remembered list from another file has no caret in it to start from.
            val ordered = if (!lastChecked) {
                val caret = editor?.cursor?.leftLine ?: 0
                ProblemRows.fromCaret(ds.map { it.line }, caret).map { ds[it] }
            } else ds
            ordered.map { ProblemRow(UriName.of(android.net.Uri.decode(u)), u, it, lastChecked) }
        }
    }

    /** One palette row: the file it belongs to, the problem, and whether that list is a reading or a memory. */
    private data class ProblemRow(val name: String, val uri: String, val diag: Diag, val lastChecked: Boolean)

    /** Which of the three things this document's list is. One answer, asked by the panel and by the palette. */
    private fun problemState(doc: Doc?): ProblemCount.State {
        val remembered = doc != null && lspDiags[lspUri(doc)].orEmpty().isNotEmpty()
        return ProblemCount.state(problemsDoc, doc, remembered)
    }

    /** The Problems palette's sentence when it has no rows: only one of the three is a reading. */
    private fun problemsEmptyNote(doc: Doc?): String = ProblemRows.emptyNote(problemState(doc))
    private val git by lazy { GitRemote { remoteFs.exec(it) } }

    /**
     * The same wrapper, running on this device instead of over SFTP.
     *
     * GitRemote takes the executor its owner supplies, so a local folder needs no second implementation of git - only a
     * second way to run the same commands. The shell is the terminal's own (LocalShell), so a Termux git and a system
     * git both resolve from PATH the way a user's would.
     */
    private val gitLocal by lazy { GitRemote { cmd -> LocalGit.run(localShell(), cmd) } }

    /**
     * The last answer to "is git installed", with its age.
     *
     * Not `by lazy`: a device DOES gain git while the app is open (a Termux install, a package manager), and a
     * process-lifetime answer kept saying "git isn't installed on this device" until the app was restarted. The panel
     * reads it through [LocalGit.Check.fresh], which expires it, and asks again when it has expired.
     */
    private var gitCheck by mutableStateOf<LocalGit.Check?>(null)

    /**
     * Whether the last push this session was refused.
     *
     * The panel offers the token when the folder has a remote AND either a token is saved or a push has already failed.
     * A row on every folder would tell a user who never pushes that something is wrong, which is a warning about a
     * problem they do not have.
     */
    private var gitPushFailed by mutableStateOf(false)

    /** The one remote this panel reads and writes. Every git command here already assumes it. */
    private val ORIGIN = "origin"

    /** Git host tokens: AES-GCM under a Keystore key, one entry per host. The value is never shown anywhere. */
    private val gitTokens by lazy { GitTokenVault(this) }

    /**
     * The askpass script git calls for credentials. It carries no secret - it answers from the environment of the one
     * child process that runs the command - so writing it once at startup is enough, and it is written again only if it
     * went missing.
     */
    private val askpassPath: String by lazy {
        val f = java.io.File(filesDir, "git-askpass.sh")
        if (!f.exists() || f.readText() != GitToken.askpassScript()) f.writeText(GitToken.askpassScript())
        f.setExecutable(true, true)
        f.absolutePath
    }

    /**
     * The credentials one git command needs, or nothing at all.
     *
     * THREE THINGS HAVE TO AGREE before a token is handed over: the folder has an upstream, the upstream's host is one a
     * token was saved for, and the token decrypts. The script checks the host a second time, so a mistake here cannot
     * send it anywhere else.
     */
    private fun gitCredentialsFor(dir: String): Map<String, String> {
        val url = runCatching { gitNow().remoteUrl(dir) }.getOrNull() ?: return emptyMap()
        val host = GitToken.hostFor(url, gitTokens.hosts()) ?: return emptyMap()
        val token = runCatching { gitTokens.token(host) }.getOrNull() ?: return emptyMap()
        return GitToken.credentialEnv(host, token, askpassPath)
    }

    /**
     * Run [f] with the credentials in the environment of the git commands it starts, and take them out again.
     *
     * The decrypted token lives for the length of one command: [LocalGit.credentials] is a supplier, so nothing keeps a
     * decrypted token in a field, and the finally clears the supplier even when the command throws.
     */
    private fun <T> withGitCredentials(dir: String, f: () -> T): T {
        LocalGit.credentials = { gitCredentialsFor(dir) }
        try { return f() } finally { LocalGit.credentials = null }
    }

    /**
     * Whether Termux is installed - the one place a git this app cannot run is likely to be.
     *
     * Not cached: it is a package-manager read with no shell behind it, and it answers a question whose answer changes
     * only when the user installs or removes an app.
     */
    private fun termuxInstalled(): Boolean = LocalGit.termuxInstalled { p ->
        runCatching { packageManager.getPackageInfo(p, 0) }.isSuccess
    }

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
        // A FILE NO TAB HAS OPEN. The panes read EVERY changed file and most of them are not open, so an open tab's uri
        // cannot be the only source: the path is resolved to the provider's document id instead and the read goes through
        // the grant. Additive on purpose - the tab's own uri still wins, because that is the handle the user actually gave,
        // and changing the arm that already works is how a fix becomes a regression.
        ?: documentUriForPath(path)?.toString()

    /**
     * The document uri for a file no tab has open, or null when the path is not one this app can resolve.
     *
     * The tree is built from the path by treeUriForPath and the document id by SafPath; a provider that names documents
     * with opaque ids answers null in both, and the pane keeps the refusal it had. What a device still has to prove: that
     * the provider ACCEPTS the id this builds, and that the id is right for the shared volume only - a card or a
     * third-party provider is out of scope here on purpose.
     */
    private fun documentUriForPath(path: String): Uri? {
        val id = SafPath.docId(path) ?: return null
        val tree = treeUriForPath(path) ?: return null
        return runCatching { android.provider.DocumentsContract.buildDocumentUriUsingTree(tree, id) }.getOrNull()
    }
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

    /**
     * Whether the input line draws its text as dots.
     *
     * THE VALUE IS STILL THE VALUE - only what is DRAWN changes - so nothing downstream has to know: the answer is read
     * from `query` exactly as before. It exists because a token typed on a phone in a public place is the difference
     * between "on the device" and "on the device safely", and the app had no masked input path at all.
     */
    private var inputMask by mutableStateOf(false)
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
    private class Cmd(val name: String, val id: String? = null, val keys: String = "", val run: () -> Unit)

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
        Cmd("File: Save", id = "file.save") { save(false) },
        Cmd("File: Save As", id = "file.saveAs") { save(true) },
        Cmd("File: Open File", id = "file.open") { launchFilePicker() },
        Cmd("File: Open Folder", id = "file.openFolder") { launchFolderPicker(null) },
        // KEYBOARD SWITCHING INSIDE THE GRANTED FOLDER. The system picker's folder list cannot be entered by keys
        // (measured), but a subfolder of a tree the user already granted needs no picker at all: every URI is built
        // "using tree", so this only moves the workspace's root docId and takes no new permission.
        Cmd("File: Open Subfolder", keys = "") { subfolderPicker() },
        // THE SYSTEM PICKER'S FOLDER LIST CANNOT BE ENTERED BY KEYS. Measured on the emulator at 2400x1080/density 420:
        // TAB, DPAD_DOWN and DPAD_RIGHT, 24 presses each from three freshly opened pickers, never put focus on a folder
        // tile, while a control proved the keys do reach that window (Enter on the button the picker itself reported as
        // focused opened its New folder dialog). Opening the picker AT the folder leaves only its own USE THIS FOLDER
        // button to reach, which is the kind of control the keys did reach - so a path typed here gives a keyboard-only
        // open without changing the SAF grant the project already uses.
        Cmd("File: Open Folder at Path", keys = "") { openFolderAtPathPrompt() },
        Cmd("File: New File", id = "file.new") { newDoc() },
        Cmd("File: Close File", id = "tab.close") { closeActive() },
        Cmd("File: Close Other Tabs", id = "file.closeOthers") { closeTabs(true) },
        Cmd("File: Close All Tabs", id = "file.closeAll") { closeTabs(false) },
        Cmd("File: Reopen Closed File", id = "file.reopenClosed") { reopenClosed() },
        Cmd("File: Revert File to Saved", id = "file.revert") { revertActive() },
        Cmd("File: Save All", id = "file.saveAll") { saveAll() },
        Cmd("View: Toggle Sidebar", id = "view.toggleSidebar") { toggleSidebar() },
        Cmd("View: Explorer Panel", id = "view.explorerPanel") { showSidePanel(SidePanel.EXPLORER) },
        Cmd("View: Explorer Tree", id = "view.explorerTree") { focusTree() },
        Cmd("View: Search Panel", id = "view.searchPanel") { showSidePanel(SidePanel.SEARCH) },
        Cmd("View: Git Panel", id = "view.gitPanel") { showSidePanel(SidePanel.GIT) },
        Cmd("View: Run Panel", id = "view.runPanel") { showSidePanel(SidePanel.RUN) },
        Cmd("View: Devices Panel", id = "view.devicesPanel") { showSidePanel(SidePanel.DEVICES) },
        Cmd("View: Toggle Terminal", id = "view.toggleTerminal") { toggleTerminal() },
        Cmd("View: Show / Hide Terminal Panel", id = "view.togglePanel") { togglePanel() },
        Cmd("View: Cycle Color Theme", id = "view.cycleTheme") { cycleTheme() },
        Cmd("Go: Quick Open File", id = "palette.files") { openPalette(PalMode.FILES) },
        Cmd("Go: Recent Files", id = "palette.recent") { showRecentFiles() },
        Cmd("Go: Command Palette", id = "palette.commands") { openPalette(PalMode.COMMANDS) },
        Cmd("Go: Next Tab", id = "tab.next") { switchBy(1) },
        Cmd("Go: Previous Tab", id = "tab.prev") { switchBy(-1) },
        Cmd("Remote: Join as Guest", keys = "") { startActivity(Intent(this, LinkTerminalActivity::class.java)) },
        Cmd("Remote: Server Folder in Sidebar (toggle)", id = "remote.tree") { toggleRemoteTree() },
        // TWO ROWS, ONE COMMAND. Both entries run newTerminal(), so the id names the command, not the row: a
        // command may have more than one way in, and the check that guards this asks for at least one row per
        // command rather than exactly one. Giving either row an id of its own would have hidden the fact that
        // they are the same command behind two labels.
        Cmd("Terminal: New Terminal", id = "terminal.new") { newTerminal() },
        Cmd("View: Split Editor / Close Split", id = "view.split") { toggleSplit() },
        Cmd("View: Focus Left Pane", id = "view.focusLeft") { focusPane(false) },
        Cmd("View: Focus Right Pane", id = "view.focusRight") { focusPane(true) },
        Cmd("View: Open Menu Bar", id = "view.menuBar") { openMenuBar() },
        // THE TREE RE-READS THE FOLDER WHEN SOMEBODY ASKS FOR IT, AND UNTIL NOW ASKING MEANT "LEAVE AND COME BACK".
        // focusTree() refreshes on entry and a file-changing git command refreshes on its own, but a file that arrived from
        // another app while the tree was open had no action to reach for. One row, no button, no gesture.
        Cmd("View: Refresh Tree", id = "view.refreshTree") { refreshTree() },
        Cmd("View: Focus Next Part", id = "view.nextPart") { focusNextPart(1) },
        Cmd("View: Focus Previous Part", id = "view.prevPart") { focusNextPart(-1) },
        Cmd("Terminal: Close Terminal", id = "terminal.close") { closeTerminal() },
        Cmd("Go: Recent Folders", keys = "") { showRecentFolders() },
        Cmd("Go: Go to Line", id = "goto.line") { gotoText = ""; focus = Focus.GOTO },
        Cmd("Remote: Browse Server Files (SFTP)", id = "remote.browse") { openPalette(PalMode.REMOTE) },
        Cmd("Remote: Quick Open File", keys = "Alt+P") { openPalette(PalMode.RFILES) },
        Cmd("Remote: Search in Files (grep)", keys = "Alt+G") { openPalette(PalMode.RGREP) },
        Cmd("Remote: Disconnect SFTP", keys = "") { remoteFs.close(); toast("SFTP closed") },
        Cmd("Remote: Pair Devices (room code)", keys = "") { toggleLinkPairing() },
        Cmd("Remote: Linked Devices (view / access / kick)", keys = "") { showLinkedDevices() },
        Cmd("Remote: Link Self-Test", keys = "") { linkSelfTest() },
        Cmd("File: Toggle Auto Save (on focus loss)", keys = "") { setAutoSaveMode(if (autosave) AutosaveMode.OFF else AutosaveMode.ON_FOCUS_CHANGE) },
        // THE SECOND ENTRY POINT IS A SEPARATE COMMAND ON PURPOSE: the one above is the toggle the QA row EF18 drives and
        // reads settings.json's onFocusChange from, so it keeps meaning what it meant. This one turns the delay on and
        // off, and the palette is how a phone reaches it without a keyboard.
        Cmd("File: Toggle Auto Save (after a delay)", keys = "") { setAutoSaveMode(if (autosaveMode == AutosaveMode.AFTER_DELAY) AutosaveMode.OFF else AutosaveMode.AFTER_DELAY) },
        Cmd("File: Toggle Auto Save on the Server (SFTP)", keys = "") { toggleAutoSaveRemote() },
        // FORMAT ON SAVE IS THE LAST MANUAL STEP IN THE EDIT-SAVE LOOP once autosave is on. Off by default, and the
        // status line says when a save went out unformatted, so a reader is never left believing black ran.
        Cmd("File: Toggle Format on Save (Python)", keys = "") { toggleFormatOnSave() },
        Cmd("Python: Hover Docs at Cursor (pylsp)", id = "lsp.hover") { hoverAtCursor() },
        Cmd("Markdown: Preview", id = "markdown.preview") { showPreview() },
        // THE PREVIEW DRAWS TO A CANVAS, SO THE DOCUMENT COULD NOT LEAVE THE PHONE except as raw markdown. This is the
        // export: one standalone HTML file from the same parse, with what it could not carry over said out loud.
        Cmd("Markdown: Copy HTML", keys = "") { copyMarkdownHtml() },
        Cmd("Markdown: Export HTML...", keys = "") { exportMarkdownHtml() },
        // THE OTHER END OF THE EXPORT. A file the reader cannot open or send is an export that stopped one step short,
        // and on a phone that step is the difference between a document that left the app and one they have to go find
        // with another app. Both chords are in the keymap table, so the palette shows them and keybindings.json can move
        // them; the ids are in cmdIds so a user binding reaches the same two functions.
        Cmd("Markdown: Open Exported HTML", id = "mdhtml.open", keys = "Ctrl+Alt+O") { openLastExport() },
        Cmd("Markdown: Send Exported HTML", id = "mdhtml.send", keys = "Ctrl+Alt+X") { sendLastExport() },
        // A CONTENTS LIST IS THE CHORE EVERY LONG README HAS: every heading copied, every anchor spelled the way the
        // preview spells it. MdToc builds it from the preview's own slug function and updates its own block.
        Cmd("Markdown: Insert Table of Contents", keys = "") { insertToc() },
        // THE OTHER HALF OF A CONTENTS LIST: renaming a heading breaks every link that named it, and this renames and
        // rewrites those fragments in one edit - see MdHeadingRename for what it refuses and why.
        Cmd("Markdown: Rename Heading...", keys = "") { renameHeading() },
        // THE LOOP THE OTHER TWO OPEN: the contents writer and the heading renamer both write `](#anchor)` fragments, and
        // nothing checked that they resolve. This reads the document the way a tap does and names the dead ones by line.
        Cmd("Markdown: Check Links", keys = "") { checkMarkdownLinks() },
        Cmd("Python: Go to Definition", id = "lsp.gotoDefinition") { lspDefinition() },
        Cmd("Python: Go to Type Definition", id = "lsp.typeDefinition") { lspTypeDefinition() },
        Cmd("Python: Find References", id = "lsp.references") { lspReferences() },
        Cmd("Terminal: Next", keys = "Ctrl+PgDn") { switchTerminal(1) },
        Cmd("Terminal: Previous", keys = "Ctrl+PgUp") { switchTerminal(-1) },
        Cmd("View: Terminal Full Screen", keys = "") {
            termFull = !termFull
            android.util.Log.i("KeyPort", "term.band full=$termFull")
            say("term.band", if (termFull) "Terminal takes the whole column" else "Terminal shares the column again")
        },
        // COPY MODE HAD THE PROBLEMS CHORD AND THE PROBLEMS BRANCH IS THE ONE THAT RUNS. Two entries carried Ctrl+Shift+M
        // and the dispatcher answers it with View: Problems, so the copy-mode entry advertised a chord that could never
        // reach it. Problems keeps the chord it actually runs and copy mode moves to Ctrl+Alt+M, which neither table
        // assigns: giving the lying entry a true chord is the fix, taking a working binding away is not.
        Cmd("Terminal: Copy mode", keys = "Ctrl+Alt+M") { term?.let { it.startCopyMode(); termOpen = true; goFocus(Focus.TERMINAL) } },
        Cmd("Terminal: Show SSH Public Key", keys = "") { if (term == null) newTerminal(); term?.let { it.showSshKey(); termOpen = true; goFocus(Focus.TERMINAL) } },
        Cmd("Terminal: SSH connect", keys = "") { promptInput("ssh user@host[:port]") { t -> if (term == null) newTerminal(); term?.let { it.sshConnect(t.trim().removePrefix("ssh ").trim()); termOpen = true; goFocus(Focus.TERMINAL) } } },
        Cmd("Terminal: Local shell (new tab)", id = "terminal.new") { newTerminal() },
        Cmd("Python: Rename Symbol", id = "lsp.rename") { lspRename() },
        Cmd("Python: Quick Fix", id = "lsp.quickfix") { lspQuickFix() },
        Cmd("Python: Format Document", id = "lsp.format") { lspFormat() },
        // THE ONE PYTHON REFACTOR THAT NEEDS NO LANGUAGE SERVER: black does not order imports, so the block at the
        // top of the file was reordered by hand or left unsorted. Pure text, refused rather than guessed - see
        // PythonImports.
        Cmd("Python: Organize Imports", keys = "") { organizeImports() },
        // RUNNING ONE TEST IS A DAILY LOOP AND THE APP COULD ONLY RUN THE FILE. The id form and its refusals live in
        // PyTestTarget; this command only decides where the file is and hands the terminal the command.
        Cmd("Python: Run Nearest Test", keys = "") { runNearestTest() },
        // THE DOCSTRING SKELETON, FROM THE SIGNATURE. Six lines of indentation and parameter names typed by thumb is the
        // expensive part of documenting on a phone; PyDocstring writes them and refuses when it cannot read the def.
        Cmd("Python: Insert Docstring", keys = "") { insertDocstring() },
        Cmd("Settings: Open Settings", id = "settings.ui") { showSettingsUi = true },
        Cmd(AllFilesAccess.PALETTE_LABEL, "") { maybeAskAllFiles(true) },
        Cmd("Settings: Show Welcome on launch (toggle)", keys = "") { changeSettings { it.copy(showWelcome = !it.showWelcome) }; toast("Welcome on launch: " + (if (showWelcomeOn) "on" else "off")) },
        Cmd("File: Show Welcome", keys = "") { showWelcomeTab() },
        Cmd("Preferences: Open Settings (JSON)", id = "settings.open") { openSettings() },
        Cmd("Preferences: Open Keyboard Shortcuts (JSON)", id = "settings.keybindings") { openKeybindings() },
        Cmd("Preferences: Keyboard Shortcut Command Ids", id = "settings.defaultKeybindings") { showKeyList() },
        Cmd("Edit: Add Cursor Below", id = "edit.addCursorBelow") { (editor as? KpEditor)?.addCaretLine(true) },
        Cmd("Edit: Add Cursor Above", id = "edit.addCursorAbove") { (editor as? KpEditor)?.addCaretLine(false) },
        Cmd("Go: Jump to Matching Bracket", id = "go.bracket") { jumpBracket() },
        Cmd("Edit: Select Enclosing Brackets (repeat to grow)", id = "go.encloseBrackets") { selectEnclosingBrackets() },
        Cmd("Edit: Toggle Auto-Close Brackets", keys = "") { toggleAutoBrackets() },
        Cmd("Go: Outline (symbols)", id = "go.outline") { outline() },
        Cmd("Edit: Line Endings -> LF", keys = "") { setEol(LineEnding.LF) },
        Cmd("Edit: Line Endings -> CRLF", keys = "") { setEol(LineEnding.CRLF) },
        Cmd("File: Reopen with Encoding UTF-8", keys = "") { reopenAs("UTF-8") },
        Cmd("File: Reopen with Encoding Windows-1252", keys = "") { reopenAs("windows-1252") },
        Cmd("View: Problems", id = "palette.problems") { openPalette(PalMode.PROBLEMS) },
        Cmd("Go: Next Problem", id = "problems.next") { problemStep(true) },
        Cmd("Go: Previous Problem", id = "problems.prev") { problemStep(false) },
        Cmd("Go: Symbol in Project", id = "symbols.project") { openPalette(PalMode.SYMBOLS) },
        Cmd("Git: Status / Changes", id = "git.status") { openPalette(PalMode.GIT) },
        // THE FIRST COMMAND A NEW PROJECT NEEDS, and the only one the panel could not offer: every other entry here
        // assumes a repository, so a folder of files had no way to become one.
        Cmd("Git: Init Repository Here", keys = "") { initRepoRun() },
        // THE OTHER HALF: a repository that already exists somewhere else, brought onto this device.
        Cmd("Git: Clone Repository...", keys = "") { cloneRepoRun() },
        // THE CREDENTIALS PUSH AND PULL NEED. One entry for all three states: none saved, one saved, remove it.
        Cmd("Git: Host Token...", keys = "") { gitTokenRun() },
        // WHERE THIS FOLDER PUSHES TO. Without it a repository created here had no remote and no way to get one, so the
        // init this app just learned to do produced a repository that could not leave the device.
        Cmd("Git: Set Remote URL...", keys = "") { remoteSetRun() },
        Cmd("Git: Remove Remote...", keys = "") { remoteRemoveRun() },
        Cmd("Git: Commit All Tracked", keys = "") { promptInput("Commit message") { m -> gitRun("Commit") { gitNow().commit(gitDir(), m) } } },
        // Fetch before pull: it is the read that tells you whether a pull is what you want, and it touches neither the
        // working tree nor the branch.
        Cmd("Git: Fetch", keys = "") { gitRun("Fetch") { gitNow().fetch(gitDir()) } },
        // THROUGH GitRemote, WHICH JUDGES THEM BY THEIR EXIT STATUS. These two were the last raw command lines in the
        // panel, and the ones where "it worked" and "it was refused" looked identical: a rejected push drew a document
        // titled like a successful one, on the command whose whole job is to move a user's work off the device.
        Cmd("Git: Pull", keys = "") { gitRun("Pull", refresh = true) { withGitCredentials(gitDir()) { gitNow().pull(gitDir()) } } },
        Cmd("Git: Push", keys = "") {
            gitRun("Push", onFailure = { gitPushFailed = true }) {
                withGitCredentials(gitDir()) { gitNow().push(gitDir()) }.also { gitPushFailed = false }
            }
        },
        Cmd("Git: Log", keys = "") { gitRun("Log") { gitNow().log(gitDir(), 30).joinToString("\n") { "${it.hash.take(8)} ${it.date} ${it.author}: ${it.subject}" } } },
        Cmd("Git: Diff Current File", keys = "") { docs.getOrNull(active)?.remote?.let { r -> gitRun("Diff") { gitNow().diffFile(gitDir(), r) } } },
        Cmd("Git: Diff View (working tree vs HEAD)", id = "git.diff") { openDiffView() },
        Cmd("Git: Commit Staged", keys = "") { promptInput("Commit message (staged)") { m -> gitRun("Commit staged") { gitNow().commitStaged(gitDir(), m) } } },
        // Amend rewrites HEAD. On a branch whose commits are already on the server that rewrite needs a force push, and a
        // plain push is refused afterwards - so the document this opens is titled with that consequence instead of
        // leaving the user to discover it at the next push. The title is the surface because the body is an editor
        // buffer that nothing but a human reads.
        Cmd("Git: Amend Last Commit...", keys = "") { promptInput("Amend message") { m -> amendLast(m) } },
        Cmd("Git: Switch Branch...", keys = "") { gitBranches() },
        Cmd("Git: New Branch...", keys = "") { promptInput("New branch name") { n -> gitRun("New branch") { gitNow().createBranch(gitDir(), n) } } },
        // Deleting is the one branch command that was missing, and it is the one a user needs after creating a branch by
        // mistake. `-d` first: git refuses a branch whose commits are not merged, so the refusal is shown with the
        // commits it would have left behind, and a second run of the same command deletes it with `-D`.
        Cmd("Git: Delete Branch...", keys = "") { gitDeleteBranch() },
        // Undo is the counterpart of amend: amend rewrites the message, this takes the commit back and keeps its content.
        // --soft only, and the document says which of the two happened.
        Cmd("Git: Undo Last Commit (keep changes)", keys = "") { undoLastCommitRun() },
        Cmd("Git: Stash Changes", keys = "") { gitRun("Stash") { gitNow().stashPush(gitDir()) } },
        Cmd("Git: Stash Pop", keys = "") { gitRun("Stash pop", refresh = true) { gitNow().stashPop(gitDir()) } },
        // Pop takes the stash with it. Apply is the same work with the entry kept, which is what a user wants when they
        // are trying a stash on a branch, or keeping it until they are sure - and drop is how a stash they no longer
        // want stops sitting in the list forever.
        Cmd("Git: Stash Apply (keep the stash)", keys = "") { stashApplyRun() },
        Cmd("Git: Stash Drop...", keys = "") { gitStashDrop() },
        Cmd("Go: Current Block Range", keys = "") { val r = foldCurrent(); toast(if (r.isEmpty()) "No enclosing block" else "Block lines $r") },
        Cmd("Fold: Fold Block At Caret", keys = "Ctrl+Shift+[") { foldHere() },
        Cmd("Fold: Unfold Block At Caret", keys = "Ctrl+Shift+]") { unfoldHere() },
        Cmd("Fold: Fold All Blocks", keys = "") { foldAllBlocks() },
        Cmd("Fold: Unfold All", keys = "") { unfoldAllBlocks() },
        Cmd("Go: Select Current Block (repeat for the parent block)", id = "go.selectBlock") { selectBlock() },
        Cmd("Git: Stage All", keys = "") { gitRun("Stage all") { gitNow().stageAll(gitDir()) } },
        Cmd("Git: Unstage All", keys = "") { gitRun("Unstage all") { gitNow().unstageAll(gitDir()) } },
        Cmd("Git: Discard Changes In Current File...", keys = "") { gitDiscard() },
        Cmd("Git: Browse Log (Enter shows commit)", keys = "") { gitLogList() },
        Cmd("Git: Stash List", keys = "") { gitRun("Stash list") { gitNow().stashList(gitDir()) } },
        Cmd("Git: Changed Lines In File", keys = "") { gitHunks() },
        Cmd("Git: Blame Current Line", keys = "") { gitBlame() },
        Cmd("Git: Toggle Gutter Marks", keys = "") { toggleGitMarks() },
        Cmd("Search: Find", id = "find.open") { openFind(false) },
        Cmd("Search: Replace", id = "find.replace") { openFind(true) },
        Cmd("Search: Find in Files", id = "search.project") { openPalette(PalMode.SEARCH) },
        Cmd("Tasks: Run Task...", id = "task.run") { showTasks() },
        Cmd("Run: Run Current File (server terminal)", id = "run.start") { runCurrentFile() },
        Cmd("Debug: Toggle Breakpoint", id = "debug.toggleBreakpoint") { toggleBreakpoint() },
        Cmd("Debug: Run Current File Under pdb", id = "debug.start") { debugCurrentFile() },
        Cmd("Debug: Next (n)", id = "debug.next") { pdbKey("n") },   // F10 is the menu bar outside a session; inside one DebugKeys sends n
        Cmd("Debug: Step Into (s)", id = "debug.step") { pdbKey("s") },
        Cmd("Debug: Step Out (return)", id = "debug.return") { pdbKey("r") },
        Cmd("Debug: Continue (c)", id = "debug.continue") { pdbKey("c") },   // F6 cycles focus outside a session; inside one DebugKeys sends c
        Cmd("Debug: Stop (q)", id = "debug.quit") { pdbKey("q") },
        Cmd("Debug: Clear All Breakpoints", keys = "") { docs.getOrNull(active)?.let { d -> d.breakpoints.clear(); saveBreakpoints(d) }; editor?.postInvalidate() },
        Cmd("Run: Rerun Last Task", id = "run.rerun") { rerunLast() },
        Cmd("Tasks: Edit tasks.json", id = "task.edit") { openTasksFile() },
        Cmd("Terminal: Go to Error Location in Output", id = "terminal.errors") { showTerminalErrors() },
        Cmd("Search: Replace in Files (folder)", id = "search.replaceInFiles") { startReplace(false) },
        Cmd("Search: Replace in Files Again (last find/replace)", keys = "") { repeatReplace() },
        Cmd("Remote: Replace in Files (server folder)", id = "remote.replaceInFiles") { startReplace(true) },
        Cmd("Search: Undo Last Replace in Files", id = "search.undoReplace") { undoReplace() },
        Cmd("Edit: Toggle Line Comment", id = "edit.toggleComment") { toggleCommentHere() },
        Cmd("Edit: Toggle Block Comment", id = "edit.toggleBlockComment") { toggleBlockCommentHere() },
        Cmd("Edit: Duplicate Line", id = "edit.duplicateLine") { editOp { EditOps.duplicate(it) } },
        // THE ONE EDIT OF THE GROUP THAT HAD NO COMMAND AT ALL: not a chord, not a cmdId, not a palette entry. A chord
        // bound to a command nothing implements is the same mistake as a row that measures a log line the app never
        // writes, so the command exists before its chord does.
        Cmd("Edit: Duplicate Selection", id = "edit.duplicateSelection") { editOp { EditOps.duplicateSelection(it) } },
        Cmd("Edit: Delete Line", id = "edit.deleteLine") { editOp { EditOps.deleteLines(it) } },
        Cmd("Edit: Move Line Up", id = "edit.moveLineUp") { editOp { EditOps.moveLines(it, -1) } },
        Cmd("Edit: Move Line Down", id = "edit.moveLineDown") { editOp { EditOps.moveLines(it, 1) } },
        Cmd("Edit: Select Next Occurrence", id = "edit.selectNext") { (editor as? KpEditor)?.addNextOccurrence() },
        Cmd("Edit: Select Line", id = "edit.selectLine") { editOp { EditOps.selectLine(it) } },
        Cmd("View: Toggle Word Wrap", id = "view.toggleWrap") { toggleWrap() },
        Cmd("View: Zoom In", id = "view.zoomIn") { zoom(2f) },
        Cmd("View: Zoom Out", id = "view.zoomOut") { zoom(-2f) },
        Cmd("Edit: Undo", id = "edit.undo") { editor?.undo() },
        Cmd("Edit: Redo", id = "edit.redo") { editor?.redo() },
        Cmd("Edit: Cut", id = "edit.cut") { editor?.cutText() },
        Cmd("Edit: Copy", id = "edit.copy") { editor?.copyText() },
        Cmd("Edit: Paste", id = "edit.paste") { pasteIntoEditor(clipboardText()) },
        Cmd("Edit: Select All", id = "edit.selectAll") { editor?.selectAll() },
        Cmd("Edit: Copy Line Up", id = "edit.duplicateUp") { editOp { EditOps.duplicateUp(it) } },
        Cmd("Edit: Insert Line Below", id = "edit.insertLineBelow") { editOp { EditOps.insertLine(it, true) } },
        Cmd("Edit: Insert Line Above", id = "edit.insertLineAbove") { editOp { EditOps.insertLine(it, false) } },
        Cmd("Edit: Join Lines", id = "edit.joinLines") { editOp { EditOps.joinLines(it) } },
        Cmd("Edit: Sort Lines Ascending", id = "edit.sortAsc") { editOp { EditOps.sortLines(it, false) } },
        Cmd("Edit: Sort Lines Descending", id = "edit.sortDesc") { editOp { EditOps.sortLines(it, true) } },
        Cmd("Edit: Transform to Uppercase", id = "edit.upper") { editOp { EditOps.changeCase(it, true) } },
        Cmd("Edit: Transform to Lowercase", id = "edit.lower") { editOp { EditOps.changeCase(it, false) } },
        Cmd("Edit: Trim Trailing Whitespace", id = "edit.trimTrailing") { editOp { val n = EditOps.trimTrailing(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") } },
        Cmd("Edit: Indent", id = "edit.indent") { editOp { EditOps.indent(it, false) } },
        Cmd("Edit: Outdent", id = "edit.outdent") { editOp { EditOps.indent(it, true) } },
    ) }

    // ---- Keymap (R08): user keybindings.json layered over the built-in shortcuts ----
    private val keysFile by lazy { java.io.File(filesDir, "keybindings.json") }
    private var keymap: Keymap = Keymap(Keymap.DEFAULTS)
    private var keyUser: KeymapDispatcher? = null
    private var keyRemoved: Set<KeyChord> = emptySet()
    private var keyPendingToast = 0L

    private val cmdIds: Map<String, () -> Unit> by lazy { mapOf(
        "file.save" to { save(false) }, "file.saveAs" to { save(true) }, "file.new" to { newDoc() }, "file.reopenClosed" to { reopenClosed() }, "file.closeOthers" to { closeTabs(true) }, "file.closeAll" to { closeTabs(false) }, "file.revert" to { revertActive() }, "file.saveAll" to { saveAll() },
        "file.open" to { launchFilePicker() }, "file.openFolder" to { launchFolderPicker(null) },
        "mdhtml.open" to { openLastExport() }, "mdhtml.send" to { sendLastExport() },
        "tab.close" to { closeActive() }, "tab.next" to { switchBy(1) }, "tab.prev" to { switchBy(-1) },
        "palette.files" to { openPalette(PalMode.FILES) }, "palette.commands" to { openPalette(PalMode.COMMANDS) },
        "palette.recent" to { showRecentFiles() }, "palette.problems" to { openPalette(PalMode.PROBLEMS) },
        "find.open" to { openFind(false) }, "find.replace" to { openFind(true) },
        "search.project" to { openPalette(PalMode.SEARCH) }, "run.start" to { runCurrentFile() }, "debug.toggleBreakpoint" to { toggleBreakpoint() }, "debug.start" to { debugCurrentFile() }, "debug.next" to { pdbKey("n") }, "debug.step" to { pdbKey("s") }, "debug.return" to { pdbKey("r") }, "debug.continue" to { pdbKey("c") }, "debug.quit" to { pdbKey("q") }, "run.rerun" to { rerunLast() }, "task.run" to { showTasks() }, "task.edit" to { openTasksFile() }, "terminal.errors" to { showTerminalErrors() }, "problems.next" to { problemStep(true) }, "problems.prev" to { problemStep(false) }, "symbols.project" to { openPalette(PalMode.SYMBOLS) }, "search.replaceInFiles" to { startReplace(false) }, "search.undoReplace" to { undoReplace() }, "remote.replaceInFiles" to { startReplace(true) }, "goto.line" to { gotoText = ""; focus = Focus.GOTO },
        "edit.undo" to { editor?.undo() }, "edit.redo" to { editor?.redo() },
        "edit.cut" to { editor?.cutText() }, "edit.copy" to { editor?.copyText() }, "edit.paste" to { pasteIntoEditor(clipboardText()) },
        "edit.selectAll" to { editor?.selectAll() },
        "edit.selectNext" to { (editor as? KpEditor)?.addNextOccurrence() },
        "edit.addNextOccurrence" to { (editor as? KpEditor)?.addNextOccurrence() },
        "edit.addCursorBelow" to { (editor as? KpEditor)?.addCaretLine(true) },
        "edit.addCursorAbove" to { (editor as? KpEditor)?.addCaretLine(false) },
        "edit.clearCursors" to { (editor as? KpEditor)?.clearExtras() },
        "edit.selectLine" to { editOp { EditOps.selectLine(it) } },
        "edit.toggleComment" to { toggleCommentHere() },
        "edit.toggleBlockComment" to { toggleBlockCommentHere() },
        "edit.deleteLine" to { editOp { EditOps.deleteLines(it) } },
        "edit.duplicateLine" to { editOp { EditOps.duplicate(it) } },
        "edit.moveLineUp" to { editOp { EditOps.moveLines(it, -1) } },
        "edit.moveLineDown" to { editOp { EditOps.moveLines(it, 1) } },
        "edit.duplicateUp" to { editOp { EditOps.duplicateUp(it) } },
        "edit.duplicateSelection" to { editOp { EditOps.duplicateSelection(it) } },
        "edit.insertLineBelow" to { editOp { EditOps.insertLine(it, true) } }, "edit.insertLineAbove" to { editOp { EditOps.insertLine(it, false) } },
        "edit.joinLines" to { editOp { EditOps.joinLines(it) } },
        "edit.sortAsc" to { editOp { EditOps.sortLines(it, false) } }, "edit.sortDesc" to { editOp { EditOps.sortLines(it, true) } },
        "edit.upper" to { editOp { EditOps.changeCase(it, true) } }, "edit.lower" to { editOp { EditOps.changeCase(it, false) } },
        "edit.trimTrailing" to { editOp { val n = EditOps.trimTrailing(it); toast(if (n == 0) "No trailing whitespace" else "Trimmed $n line(s)") } },
        "edit.indent" to { editOp { EditOps.indent(it, false) } }, "edit.outdent" to { editOp { EditOps.indent(it, true) } },
        "view.toggleSidebar" to { toggleSidebar() }, "view.toggleTerminal" to { toggleTerminal() },
        "view.explorerPanel" to { showSidePanel(SidePanel.EXPLORER) }, "view.searchPanel" to { showSidePanel(SidePanel.SEARCH) },
        "view.gitPanel" to { showSidePanel(SidePanel.GIT) }, "view.runPanel" to { showSidePanel(SidePanel.RUN) },
        "view.devicesPanel" to { showSidePanel(SidePanel.DEVICES) },
        "view.togglePanel" to { togglePanel() }, "view.toggleWrap" to { toggleWrap() },
        "view.zoomIn" to { zoom(2f) }, "view.zoomOut" to { zoom(-2f) }, "view.cycleTheme" to { cycleTheme() },
        "view.split" to { toggleSplit() }, "view.focusLeft" to { focusPane(false) }, "view.focusRight" to { focusPane(true) },
        "view.menuBar" to { openMenuBar() }, "view.nextPart" to { focusNextPart(1) }, "view.prevPart" to { focusNextPart(-1) },
        "view.explorerTree" to { focusTree() },
        "view.refreshTree" to { refreshTree() },
        "settings.open" to { openSettings() }, "settings.ui" to { showSettingsUi = true }, "settings.keybindings" to { openKeybindings() },
        "settings.defaultKeybindings" to { showKeyList() },
        "lsp.gotoDefinition" to { lspDefinition() }, "lsp.typeDefinition" to { lspTypeDefinition() }, "lsp.references" to { lspReferences() }, "lsp.rename" to { lspRename() }, "lsp.quickfix" to { lspQuickFix() },
        "lsp.format" to { lspFormat() }, "lsp.hover" to { hoverAtCursor() },
        "git.status" to { openPalette(PalMode.GIT) }, "git.diff" to { openDiffView() }, "go.outline" to { outline() }, "go.selectBlock" to { selectBlock() }, "go.bracket" to { jumpBracket() }, "go.encloseBrackets" to { selectEnclosingBrackets() },
        "remote.tree" to { toggleRemoteTree() }, "remote.browse" to { openPalette(PalMode.REMOTE) },
        "terminal.new" to { newTerminal() }, "terminal.close" to { closeTerminal() },
        "markdown.preview" to { showPreview() },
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
            workspace?.let { ws -> if (r != ws.rootDocId) runCatching { Workspace(this, ws.treeUri, r).also { it.loadRoot(); workspace = it } } }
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
                val notice = termNotice.ifEmpty { statusMsg.ifEmpty { exportNotice } }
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
                                MenuBar(run { val d = docs.getOrNull(active); val v = problemsView(d); LspFreshness.label(v.first.size, lspBarBehind(d), v.second).ifEmpty { null } }, if (showTerm && !band) null else ({ TabBar() }))
                                androidx.compose.runtime.SideEffect { tabBarBottom = 0 }
                            } else {
                                MenuBar(if (squeezed) docs.getOrNull(active)?.let { d -> val v = problemsView(d); val probs = v.first; val behind = lspBarBehind(d); (if (d.isWelcome && (d.dirty || d.content.isNotEmpty())) "untitled.txt" else d.name) + (if (d.dirty) " \u25CF" else "") + (if (probs.isNotEmpty() || behind) "  " + LspFreshness.label(probs.size, behind, v.second) else "") } else null)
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
            // A TYPED DOT ASKS FOR THE MEMBERS, AND ONLY WHEN NOTHING IS ON SCREEN. Replacing a popup the person is
            // reading is worse than not opening one, so a window that is already up is left to the keystroke path that
            // filters it. The capability is the language's, not a file-extension test: see AsksOnDot. A dot inside a
            // string asks too - "abc". is real member access in Python and the members are str's - and a dot in a
            // comment costs one dismissible popup, which is cheaper than a parser in front of a one-line feature.
            // THE REQUEST LINE AND THE PUBLISH LINE ARE READ TOGETHER: this one says a member request was made and
            // where, and PythonCompletion's "published ... member=true" line says what came back. A row needs both,
            // because "asked and got nothing" and "never asked" are the same screen.
            if (ev.action == io.github.rosemoe.sora.event.ContentChangeEvent.ACTION_INSERT && ev.changedText == "." && ed === editor) {
                val lang = (ed.tag as? Doc)?.let { d -> runCatching { editorLanguage(d) }.getOrNull() }
                val asks = (lang as? AsksOnDot)?.asksOnDot == true
                val win = runCatching { ed.getComponent(io.github.rosemoe.sora.widget.component.EditorAutoCompletion::class.java) }.getOrNull()
                if (asks && win != null && !win.isShowing()) {
                    android.util.Log.i("KeyPort", "popup-dot-request line=" + (ed.cursor.leftLine + 1) + " col=" + (ed.cursor.leftColumn + 1) + " lang=" + (lang?.javaClass?.simpleName ?: "?"))
                    win.requireCompletion()
                }
            }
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
                text = "SFTP " + rt.status + if (focus == Focus.TREE) "  \u25C0" else "" +
                    TreeRefresh.ageLabel(rt.lastListed, System.currentTimeMillis()),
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
            // A FOLDER THAT IS NOT A REPOSITORY IS NOT AN ERROR, it is a folder with one thing to do about it. Kept
            // apart from [err] because the two are drawn differently: an error is a sentence with nothing to press, and
            // this is one sentence with the one row that changes it.
            var notRepo by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
            var remoteHost by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf("") }
            var tokenSaved by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
            // A FOLDER ON THIS DEVICE IS A GIT FOLDER TOO, and the two questions are asked once, here, so the rows below
            // act on the same folder the header names. This used to ask only about the SFTP cwd, so a real repository in
            // the phone's own storage was told to open a server folder.
            val localDir = localFolderPath()
            val dir = LocalGit.dir(localDir, remoteFs.cwd)
            androidx.compose.runtime.LaunchedEffect(tick) {
                if (!LocalGit.readable(localDir, remoteFs.cwd)) { panelGitDir = ""; err = "Open a server folder (SFTP) to use Git here"; changes = null; return@LaunchedEffect }
                // AND AN ABSENT GIT SAYS SO, rather than drawing an empty list: "no changes" and "nothing was read"
                // are the same picture otherwise, which is the defect this whole panel has been rebuilt around.
                // ASKED HERE, ONCE PER OPENING: an answer that is still fresh is reused, so the stage and commit clicks
                // that re-run this effect do not spawn a shell each time.
                val installed = LocalGit.Check.fresh(gitCheck, System.currentTimeMillis())
                    ?: LocalGit.installed(localShell()).also { gitCheck = LocalGit.Check(it, System.currentTimeMillis()) }
                LocalGit.localError(localDir, installed, termuxInstalled())?.let { msg ->
                    panelGitDir = dir; err = msg; changes = null; return@LaunchedEffect
                }
                // THE TREE THESE ROWS COME FROM, RECORDED WHERE THE READ HAPPENS. Reading remoteFs.cwd at draw time would
                // let the header name a directory the rows were not read from, which is the very disagreement this line
                // exists to prevent.
                panelGitDir = dir
                err = ""; note = ""
                notRepo = false
                changes = runCatching {
                    kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        val remote = gitFor(dir, localDir)
                        // ASKED FIRST, SO "NO REPOSITORY" NEVER ARRIVES AS AN EXCEPTION: it is the ordinary state of a
                        // folder nobody has versioned yet, and the panel's answer to it is a row, not a red sentence.
                        if (!remote.isRepo(dir)) { notRepo = true; return@withContext emptyList<GitChange>() }
                        // THE HOST COMES FROM THE REMOTE, so the row below can name it without the user telling us.
                        val remoteUrl = remote.remoteUrl(dir)
                        remoteHost = if (remoteUrl == null) "" else GitToken.hostOf(remoteUrl)
                        tokenSaved = remoteHost.isNotEmpty() && gitTokens.has(remoteHost)
                        remote.status(dir) { skipped ->
                            runOnUiThread { note = "git printed ${skipped.size} line(s) that are not file entries: ${skipped.first()}" }
                        }
                    }
                }.getOrElse {
                    // "NOT A GIT REPO" IS GIT'S ANSWER, NOT OURS TO GUESS. When the read could not be made at all the
                    // sentence says that instead: a folder whose git nobody could read is not a folder without a repo.
                    err = if (it is GitUnknown) GitPanelError.sentence(it) else "not a git repo (${it.javaClass.simpleName})"
                    null
                }
            }
            PanelRow(panelCount++, "Refresh", key = "git:refresh") { gitTick++ }
            if (err.isNotEmpty()) Text(err, color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
            if (note.isNotEmpty()) Text(note, color = Pal.dim, fontSize = 11.sp, modifier = Modifier.padding(10.dp))
            val list = changes
            // THE PANEL KNOWS IT IS READING, and says so through the state the key handler reads. Set after composition
            // so the write does not happen during it; panelBegin() clears it for every panel that is not reading.
            androidx.compose.runtime.SideEffect { panelBusy = err.isEmpty() && list == null && !notRepo }
            // THE COMMIT ROW IS ON SCREEN BEFORE THE INDEX IS READ, AND IT HAS TO BE. The row a key sequence reaches is
            // whichever rows exist at that instant, and the status call runs off the UI thread over SFTP: measured at
            // six to eight seconds on the palette route in run 50747346124, where the panel was opened at 07:06:44 and
            // the file row was on screen by 07:06:52. While it was in flight this panel had ONE row, Refresh, so
            // k/k/k/j - the sequence that reaches the commit row on a loaded panel - landed on Refresh, whose action
            // reloads a list that was already loading. Enter therefore changed nothing at all and the two dumps either
            // side of it were byte-identical, which reads like a dead row and is really a row that was not there yet.
            // Committing the index does not depend on the list, so this row no longer waits for it.
            if (notRepo) {
                // ONE SENTENCE, ONE ACTION, AND NO ERROR DRESSING. The row says what it creates because it writes into
                // the user's folder; nothing here explains git to somebody who asked for a repository.
                Text("This folder isn't a repository yet.", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
                PanelRow(panelCount++, "Make it one", "Creates a .git folder here", key = "git:init") { initRepoRun() }
            }
            if (err.isEmpty() && !notRepo) {
                PanelRow(panelCount++, "Commit staged...", "", key = "git:commit") {
                    promptInput("Commit message") { msg ->
                        Thread({
                            val said = runCatching { gitFor(dir, localDir).commitStaged(dir, msg.trim()) }.getOrElse { GitPanelError.sentence(it) }
                            runOnUiThread { gitTick++; sayIfFailed(said) }
                        }, "git-commit").start()
                    }
                }
            }
            // AUTHENTICATION, ONLY WHEN IT MEANS SOMETHING: the folder has a remote, and either a token is already saved
            // (so it can be replaced or removed from here) or a push has just been refused (so the offer answers a real
            // failure). A user who never pushes never sees this row.
            if (err.isEmpty() && !notRepo && remoteHost.isNotEmpty() && (tokenSaved || gitPushFailed)) {
                PanelRow(
                    panelCount++,
                    if (tokenSaved) "Token saved for $remoteHost" else "No token for $remoteHost - the last push was refused",
                    "Set or remove it", key = "git:token",
                ) { gitTokenRun() }
            }
            // AND THE PANEL SAYS WHY THE FILES ARE NOT THERE YET, as text rather than a row: a row would move every
            // index below it for as long as the load lasts, which is the defect above in a second form.
            if (err.isEmpty() && list == null) {
                Text("Reading the index...", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(10.dp))
            }
            if (err.isEmpty() && list != null && !notRepo) {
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
                                        .getOrElse { GitPanelError.sentence(it) }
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

    @androidx.compose.runtime.Composable
    private fun Sidebar(ws: Workspace?) {
        val sw = (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp * 0.28f).coerceIn(160f, 360f)
        Column(Modifier.width(sw.dp).fillMaxSize().background(Pal.panel)) {
            Text(
                text = (ws?.name ?: "No folder") + if (focus == Focus.TREE) "  \u25C0" else "" +
                    (ws?.let { TreeRefresh.ageLabel(it.lastListed, System.currentTimeMillis()) } ?: ""),
                color = Pal.hi, fontSize = 12.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth().background(Pal.line).padding(8.dp),
            )
            if (ws == null) {
                // A CHORD IS NOT AN INSTRUCTION ON A DEVICE WITH NO CTRL. The Welcome page's rows are tappable and one of
                // them opens a folder, and that page is on screen exactly when this column is empty - so the sentence names
                // the tap first and keeps the chord as the second way, for the keyboards that have one.
                Text("Tap \"Open folder\" on the Welcome page, or press Ctrl+Shift+O with a keyboard", color = Pal.dim, fontSize = 12.sp, modifier = Modifier.padding(8.dp))
                return
            }
            // A FOLDER THAT COULD NOT BE LISTED IS NOT A SMALLER FOLDER. Workspace.scanNote already knows which it was -
            // subfolders the provider refused, or the 20000-file cap - and it was only ever read by the quick-open palette,
            // so the tree drew fewer rows in silence. It is the tree's own sentence, so it sits in the tree.
            if (ws.scanNote.isNotEmpty()) {
                Text(ws.scanNote, color = Pal.dim, fontSize = 11.sp, maxLines = 2,
                    modifier = Modifier.fillMaxWidth().padding(start = 8.dp, end = 8.dp, bottom = 4.dp))
            }
            val state = rememberLazyListState()
            LaunchedEffect(ws.selected) { if (ws.rows.isNotEmpty()) state.animateScrollToItem((ws.selected - 3).coerceAtLeast(0)) }
            LazyColumn(state = state) {
                itemsIndexed(ws.rows) { i, row ->
                    val sel = i == ws.selected && focus == Focus.TREE
                    Row(
                        modifier = Modifier.fillMaxWidth()
                            .semantics(mergeDescendants = true) { stateDescription = if (row.entry.isDir) (if (row.expanded) "folder, expanded" else "folder, collapsed") else "file" }
                            .clickable { ws.selected = i; goFocus(Focus.TREE); activateTree(i) }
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
        FindBarView(findText, !inReplField, findInfo, caseSens, useRegex, if (replMode) replText else null,
            androidx.compose.ui.platform.LocalConfiguration.current.let { Squeeze.compactFind(imeShown, it.screenHeightDp, it.screenWidthDp) }, findSel = findFresh, replSel = inReplField && replSel, onClose = { goFocus(Focus.EDITOR) })
    }

    @androidx.compose.runtime.Composable
    private fun Palette() {
        LaunchedEffect(workspace?.scanning) { if (palMode == PalMode.FILES) updateMatches() }
        val ws = workspace
        val hint = when {
            palMode == PalMode.SEARCH -> if (palInfo.isEmpty()) "Type text, Enter to search all files" + flagsLabel() else palInfo
            palMode == PalMode.FILES && ws == null -> "No folder open. Ctrl+Shift+O"
            palMode == PalMode.FILES -> PaletteHint.files(ws?.scanning == true, matches.size, ws?.scanNote.orEmpty())
            palMode == PalMode.GIT -> palInfo
            palMode == PalMode.PROBLEMS && palRows.isEmpty() -> problemsEmptyNote(docs.getOrNull(active))
            palMode == PalMode.SYMBOLS && palRows.isEmpty() -> if (symbolsBuilding) "Indexing symbols..." else "No symbols match"
            palMode == PalMode.REMOTE -> palInfo + "   Ctrl+N file  Ctrl+Shift+N folder  F2 rename  Del delete"
            palMode == PalMode.RFILES || palMode == PalMode.RGREP -> if (palInfo.isEmpty()) "Type, Enter to search" + (if (palMode == PalMode.RGREP) flagsLabel() else "") else palInfo
            palMode == PalMode.INPUT && inputFlags -> flagsLabel().trim()
            palMode == PalMode.COMMANDS && palRows.isEmpty() -> "No command"
            else -> ""
        }
        val headerPrefix = when (palMode) { PalMode.COMMANDS -> "> "; PalMode.SEARCH -> "/ "; PalMode.REMOTE -> "sftp "; PalMode.RFILES -> "rfile "; PalMode.RGREP -> "rgrep "; PalMode.INPUT -> "$inputPrompt: "; PalMode.GIT -> "git "; PalMode.LIST -> "> "; PalMode.PROBLEMS -> "problems "; PalMode.SYMBOLS -> "@ "; else -> "" }
        // WHAT IS DRAWN IS NOT ALWAYS WHAT IS HELD: a masked prompt shows one dot per character and nothing else.
        val shownQuery = if (palMode == PalMode.INPUT && inputMask) "\u2022".repeat(query.length) else query
        PaletteView(headerPrefix, shownQuery, querySelected, hint, palRows.map { it.label }, paletteSel, onRowTap = { i ->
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
                    KeyEvent.KEYCODE_L -> if (focus == Focus.EDITOR) { keyRan("edit.selectLine"); editOp { EditOps.selectLine(it) }; return true }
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
            // THE EXPORT'S COMPLETION, on the two chords the keymap table carries. Shift is tested for the same reason
            // the T branch below tests it: Ctrl+Shift+Alt+O is not this command and must not be answered as if it were.
            if (ctrl && alt && !shift && event.keyCode == KeyEvent.KEYCODE_O) { keyRan("mdhtml.open"); openLastExport(); return true }
            if (ctrl && alt && !shift && event.keyCode == KeyEvent.KEYCODE_X) { keyRan("mdhtml.send"); sendLastExport(); return true }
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

    /**
     * Re-read the folder the tree is showing, whichever tree that is.
     *
     * THE TREE IS A SNAPSHOT and nothing tells it a file arrived: a push to the server, another app writing into the
     * folder, a git checkout that just created files. Asking again costs one listing (one round trip per expanded folder
     * on a remote, one provider query on a device), so it runs where that cost is paid once - entering the tree, and
     * after a command whose whole point was to change files - and never on a timer or on a keystroke, because a tree that
     * is busy fights the selection and spends the connection to answer a question nobody asked.
     */
    private fun refreshTree() {
        val rt = remoteTree
        if (showRemoteTree && rt != null) rt.refresh() else workspace?.refresh()
    }

    private fun focusTree() {
        sidebar = true; sidePanel = SidePanel.EXPLORER   // the tree lives in the Explorer panel: another open panel would hide it while keys still reach it
        refreshTree()   // asking for the tree is asking what is in the folder now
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
        next.loadRoot()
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
        ws.loadRoot()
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
            KeyEvent.KEYCODE_N -> {
                val dir = rt.targetDir(i); val isDir = event.isShiftPressed
                treePrompt(if (isDir) "New folder" else "New file", "") { n ->
                    if (!validName(n)) { toast("Invalid name"); return@treePrompt }
                    remoteTreeOp(rt, "Created $n") { if (isDir) remoteFs.mkdir("$dir/$n") else remoteFs.create("$dir/$n") }
                }
            }
            KeyEvent.KEYCODE_F2 -> row?.let { r ->
                treePrompt("Rename to", r.name) { n ->
                    if (!validName(n)) { toast("Invalid name"); return@treePrompt }
                    val to = r.path.substringBeforeLast('/') + "/" + n
                    remoteTreeOp(rt, "Renamed") {
                        remoteFs.rename(r.path, to)
                        runOnUiThread { docs.forEach { d -> val rp = d.remote; if (rp == r.path) { d.remote = to; d.name = n } else if (rp != null && rp.startsWith(r.path + "/")) d.remote = to + rp.removePrefix(r.path) } }
                    }
                }
            }
            KeyEvent.KEYCODE_FORWARD_DEL, KeyEvent.KEYCODE_DEL -> row?.let { r ->
                treePrompt("Delete ${r.name}${if (r.isDir) " (folder must be empty)" else ""}? type y", "") { a ->
                    if (a == "y") remoteTreeOp(rt, "Deleted ${r.name}") { remoteFs.remove(r.path, r.isDir) } else toast("Cancelled")
                }
            }
            KeyEvent.KEYCODE_C -> row?.let {
                (getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager).setPrimaryClip(android.content.ClipData.newPlainText("path", it.path))
                toast("Copied ${it.path}")
            }
            KeyEvent.KEYCODE_R -> { rt.refresh(); toast("Refreshing") }
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> goFocus(Focus.EDITOR)
        }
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
            val type = if (useRegex) EditorSearcher.SearchOptions.TYPE_REGULAR_EXPRESSION
            else EditorSearcher.SearchOptions.TYPE_NORMAL
            val opts = EditorSearcher.SearchOptions(type, !caseSens)
            opts.maxResults = findLimit(ed)
            ed.searcher.search(findText, opts)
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
        val r = FindIndex.firstAtOrAfter(ed.text.toString(), findText, useRegex, !caseSens, ed.cursor.left) ?: return false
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
    private fun gotoLine(n: Int) {
        val ed = editor ?: return
        val want = n - 1
        val last = ed.text.lineCount - 1
        val note = (ed.tag as? Doc)?.statusNote
        if (want > last && note != null) {
            say("goto.past-loaded", "Line $n is past what this file loaded: lines 1-${last + 1} are here")
            return
        }
        ed.jumpToLine(want.coerceIn(0, last))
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
                        val t = clipboardText().filter { it in '0'..'9' }
                        if (t.isNotEmpty()) { gotoText = (if (gotoSelected) "" else gotoText) + t; gotoSelected = false }
                        return true
                    }
                }
            }
            when (k) {
                KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BACK -> { gotoSelected = false; goFocus(Focus.EDITOR) }
                KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                    val n = gotoText.toIntOrNull()
                    gotoSelected = false
                    goFocus(Focus.EDITOR)
                    if (n != null) gotoLine(n)
                }
                KeyEvent.KEYCODE_DEL -> { gotoText = if (gotoSelected) "" else gotoText.dropLast(1); gotoSelected = false }
                else -> if (!ctrl && !alt) {
                    val c = event.unicodeChar
                    if (c in '0'.code..'9'.code) { gotoText = (if (gotoSelected) "" else gotoText) + c.toChar(); gotoSelected = false } else return true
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

    private fun zoom(d: Float) {
        fontSize = (fontSize + d).coerceIn(8f, 40f)
        listOf(ed1, ed2).forEach { it?.setTextSize(fontSize) }   // both split panes
        terms.forEach { it.setTextSize(LocalShell.sizeSp(fontSize)) }   // and every terminal: the size setting is the app's, not the editor's
        prefs.edit().putFloat("font", fontSize).apply()
    }

    private fun toggleWrap() {
        wrap = !wrap
        listOf(ed1, ed2).forEach { it?.setWordwrap(wrap, true, true) }
        toast(if (wrap) "Word wrap on" else "Word wrap off")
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
        // Esc returns to the pane the palette was opened from: a terminal chord (Ctrl+Shift+P/G) must not
        // leave the next keystrokes in the file. Non-terminal callers keep the editor as before.
        palReturn = if (focus == Focus.TERMINAL) Focus.TERMINAL else Focus.EDITOR
        focus = Focus.PALETTE
        if (mode == PalMode.REMOTE) remoteCd(remoteFs.cwd.ifEmpty { null })
        if (mode == PalMode.GIT) loadGit()
        if (mode == PalMode.SYMBOLS) ensureSymbolIndex()
        if (mode == PalMode.RFILES) {
            palInfo = "Listing files..."
            Thread {
                try {
                    if (remoteFs.cwd.isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                    // THE STATUS TRAVELS BACK WITH THE LIST: exec drops stderr and returns no exit code, so a refused
                    // find and an empty folder used to answer the same thing, and the palette printed "0 files".
                    val listing = RemoteList.parse(remoteFs.exec(RemoteList.command(shq(remoteFs.cwd))))
                    runOnUiThread {
                        remoteAll = listing.files
                        palInfo = if (!listing.ok) listing.refusal
                                  else "${listing.files.size} files under ${remoteFs.cwd}" + (if (listing.note.isEmpty()) "" else " (${listing.note})")
                        updateMatches()
                    }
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
                else FuzzySearch.filter(query, filePaths, 8).map { ws.files[it.index] }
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
            PalMode.PROBLEMS -> {
                val all = problemsEverywhere()
                val showFile = all.map { it.name }.distinct().size > 1
                val here = docs.getOrNull(active)?.let { lspUri(it) }
                palRows = all.map { r ->
                    val d = r.diag
                    PRow(ProblemRows.prefix(d.severity, r.lastChecked, if (showFile) r.name else null) + "${d.line + 1}:${d.col + 1}  ${d.message.take(80)}") {
                        // A ROW ABOUT ANOTHER FILE JUMPS NOTHING. The jump is this editor's caret, so a line number from
                        // a file that is not open would move the caret in the wrong document - the wrong-answer shape this
                        // panel exists to avoid. Opening the file from here would be a new action, and that is not this.
                        if (r.uri == here) editor?.let { it.jumpToLine(d.line.coerceIn(0, it.text.lineCount - 1)) }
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
        if (perfLog) android.util.Log.d("KpPerf", "perf: quickopen mode=$palMode q=${query.replace(' ', '_')} paths=${filePaths.size} rows=${palRows.size} ms=${(System.nanoTime() - pt0) / 1_000_000}")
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

    /** Ctrl+K Ctrl+I (and Alt+H): pylsp hover (docs/signature) at the cursor, Python tabs only. */
    private fun hoverAtCursor() {
        val doc = docs.getOrNull(active) ?: return
        val ed = editor ?: return
        val line = ed.cursor.leftLine
        val col = ed.cursor.leftColumn
        val text = doc.content.toString()
        val uri = lspUri(doc)
        if (!hasLspFor(doc)) { lspSay("hover", "unsupported", line, col, uri, text); toast("Hover works in Python files, and on the server for TypeScript, JavaScript, Go and Kotlin"); return }
        // WHETHER THERE IS A SYMBOL UNDER THE CARET IS THE CLIENT'S DECISION, NOT THE SERVER'S. Measured on pylsp
        // 1.15.0: a hover on a BLANK line answers a real docstring - "A widget." - belonging to a symbol that is not
        // there, and a position with no symbol answers {"contents": ""}. So a client that shows whatever is non-empty
        // pops the wrong text with confidence. The caret must be on or beside an identifier before anything is asked;
        // if it is not, nothing is shown and the log says why.
        val lineText = try { ed.text.getLineString(line) } catch (_: Throwable) { "" }
        val symbolUnder = HoverTarget.underCaret(lineText, col)
        if (!symbolUnder) { lspSay("hover", "no-symbol", line, col, uri, text); runOnUiThread { hoverText = "" }; return }
        // THE BAR NAMES WHAT IT IS ANSWERING ABOUT, ALWAYS. On pylsp the answer for a name that infers to int is int's
        // documentation, so the reply alone cannot say which name produced it - see HoverTarget.bar.
        val hoverName = LspOutcome.wordAt(text, line, col)
        hoverText = "Loading..."
        Thread {
            try {
                val c = clientFor(doc)
                if (c == null) { lspSay("hover", "nostart", line, col, uri, text); runOnUiThread { hoverText = "Language server failed to start" }; return@Thread }
                lspSync(c, uri, text, lspLangId(doc))
                val reqV = lspSentVersion(uri)
                val h = kotlinx.coroutines.runBlocking { c.hover(uri, line, col) }
                val t = h?.text?.trim()
                // THE SHAPE GOES IN THE LOG: a row has to be able to say "asked, symbol under the caret, answer was
                // empty" and tell it apart from "asked and got a docstring", which is the case the blank line produces.
                lspSay("hover", if (t.isNullOrEmpty()) "empty" else "ok", line, col, uri, text,
                    "symbol=1 shape=" + (h?.shape ?: "none"))
                runOnUiThread { hoverText = HoverTarget.bar(hoverName, t?.take(600) ?: "No info") + LspApply.note(lspSentVersion(uri) != reqV) }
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
                    // THE ACTIVE PARAMETER IS IN THE LOG BECAUSE THE BOUNDARY IS THE SERVER'S, NOT AN OFFSET WE PICK.
                    // Measured on pylsp 1.15.0: inside render(1, 2) the comma itself reads active=0 and the space
                    // after it reads 1, so a row has to be able to see which of the two the client used.
                    android.util.Log.i("KeyPort", "sig: result sigs=${h?.signatures?.size} active=${h?.activeParameter ?: -1} activeSig=${h?.activeSignature ?: -1}")
                    runOnUiThread {
                        if (seq != sigSeq) return@runOnUiThread
                        // THE INDEX IS CHECKED, NOT TRUSTED: an activeSignature past the list blanked the bar while a
                        // signature existed. See SignatureText.pick.
                        val sig = h?.signatures?.getOrNull(SignatureText.pick(h.signatures.size, h.activeSignature))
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

    private fun applyRefusal(uri: String, requestedVersion: Int?, snapshot: String, current: String, what: String,
                             editedVersion: Int? = null): ApplyRefusal? =
        LspApply.refusal(requestedVersion, lspSentVersion(uri), synchronized(lspLock) { uri in lspStale },
            snapshot == current, what, editedVersion)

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
            // A DEATH IS SAID OUT LOUD, NOT ONLY AS STALENESS. See LspServerState: the answers being old and the server
            // being gone are different facts, and only the second tells the reader that nothing new is coming.
            LspServerState.sentence(LspServerState.State.STOPPED)?.let { s -> runOnUiThread { toast(s) } }
        }
        if (!c.start()) { android.util.Log.e("KeyPort", "lsp: start failed"); LspServerState.sentence(LspServerState.State.NOT_STARTED)?.let { s -> runOnUiThread { toast(s) } }; return null }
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

    /** The remote project root per (language, folder): see RemoteRoots for why it is not on the Doc. */
    private val remoteRoots = RemoteRoots()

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
        // THE MAP HOLDS A DEADLINE NOW, so the line reports how long the lock still has to run rather than how long ago it
        // was set: `failedAgoMs` on a deadline reads as a negative age, which is the kind of log line that sends the next
        // reader looking for a clock bug.
        val until = remoteLspFailedAt[key]
        val left = until?.let { it - System.currentTimeMillis() } ?: -1L
        android.util.Log.i("KeyPort", "remote-lsp key=$key why=$why explicit=$explicit locked=${until != null && left > 0} lockedForMs=$left" + (if (detail.isEmpty()) "" else " detail=$detail"))
    }

    /** Passive callers (typing, warm-up) skip a server that failed to start in the last minute; explicit feature use retries at once. */
    private fun ensureRemoteLsp(doc: Doc, lang: RemoteLang, explicit: Boolean = true): LspClient? = synchronized(remoteStartLock) {
        val path = doc.remote
        if (path == null) { remoteLspSay("-", "no-path", explicit, "lang=${lang.id}"); return null }
        val dir = path.substringBeforeLast('/', "/").ifEmpty { "/" }
        // THE ROOT IS A FACT ABOUT THE FOLDER, so it is remembered by the folder: a renamed file changes folder, gets a
        // new key and is computed again, with no invalidation to forget. Two files in one folder share one round trip.
        val root = remoteRoots.of(lang.id, dir) { d ->
            val r = runCatching { remoteFs.exec(RemoteLangs.rootCommand(lang, d)) }
            r.exceptionOrNull()?.let { remoteLspSay(lang.id + "|" + d, "root-threw", explicit, it.javaClass.simpleName) }
            r.getOrDefault("").trim().lineSequence().lastOrNull { it.startsWith("/") } ?: d
        }
        val key = lang.id + "|" + root
        remoteLsp[key]?.let { if (it.isRunning) return it }
        val failed = remoteLspFailedAt[key]   // a deadline, not a timestamp: the window depends on which failure set it
        if (!explicit && failed != null && System.currentTimeMillis() < failed) { remoteLspSay(key, "locked", explicit); return null }
        val check = runCatching { remoteFs.exec(RemoteLangs.checkCommand(lang)) }
        val present = check.getOrDefault("")
        if (!present.contains("KP_OK")) {
            remoteLspSay(key, if (check.isFailure) "check-threw" else "check-missing", explicit, check.exceptionOrNull()?.javaClass?.simpleName ?: "present=" + present.trim().take(40))
            // A CHECK THAT THREW IS NOT A SERVER WITHOUT THE LANGUAGE: the log line already told the two apart, and the
            // sentence the user reads has to as well, or they are sent to install something they already have.
            if (explicit || failed == null) runOnUiThread {
                toast(RemoteLangsHint.missing(check.isFailure, lang.bin, lang.install,
                    check.exceptionOrNull()?.message ?: check.exceptionOrNull()?.javaClass?.simpleName))
            }
            // A TIMEOUT AND A MISSING BINARY DO NOT KEEP THE SAME WINDOW: the deadline is stored, so the check that threw
            // holds the server out for seconds and the check that answered "not installed" holds it out for the minute.
            remoteLspFailedAt[key] = System.currentTimeMillis() + RemoteLspPolicy.lockMs(check.isFailure)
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
            // The server answered and then did not run: a durable failure, not a transient one.
            remoteLspFailedAt[key] = System.currentTimeMillis() + RemoteLspPolicy.lockMs(checkThrew = false)
            return null
        }
        remoteLspSay(key, "started", explicit)
        remoteLspFailedAt.remove(key)
        remoteLsp[key] = c
        sweepRemoteLspClients()   // a move leaves the old root's client with no documents, and no close will ever ask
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
            if (doc.remote != null && RemoteLangs.forScope(doc.scope) != null && lspUri(doc) == uri) applyProblems(doc, ds.map { toDiag(it) })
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

    /**
     * Stop every server client no open document belongs to.
     *
     * One sweep instead of a per-document memory of the key it used to have: the answer is derived from the tabs that are
     * open now, so a move (which leaves a client on a root nobody names any more) is covered by the same code as a close.
     * The map is small - one client per language per project root - so this is a handful of comparisons.
     */
    private fun sweepRemoteLspClients(open: List<Doc> = docs.toList()) {
        val live = open.mapNotNull { d -> RemoteLangs.forScope(d.scope)?.let { l -> remoteRoots.keyFor(l.id, d.remote) } }.toSet()
        val stopped = synchronized(remoteStartLock) {
            val dead = LspSweep.dead(remoteLsp.keys.toList(), live)
            dead.mapNotNull { k -> remoteLsp.remove(k) }
        }
        for (c in stopped) runCatching { c.stop() }
    }

    private fun lspClose(doc: Doc) {
        val uri = lspUri(doc)
        // A CLOSE THAT CANNOT NAME ITS KEY MUST STILL LEAVE NO ORPHAN. The close path stops the client its key names, and a
        // remote tab whose root is not known yet names nothing: the entry then lives on until some later client starts, and
        // if none does it lives until the session ends. The sweep is the only thing that can stop it, and it needs the tabs
        // that REMAIN - taken here, on the UI thread, because the sweep runs inside the close thread and that thread must
        // not read the live tab list. The closing tab is excluded: it is not a user of its own client any more.
        val remaining = docs.filter { it !== doc }
        val lang = if (doc.remote != null) RemoteLangs.forScope(doc.scope) else null
        // peek, not of: this runs on the UI thread from a tab close and must not start a round trip.
        val key = lang?.let { l -> doc.remote?.substringBeforeLast('/', "/")?.ifEmpty { "/" }?.let { d -> remoteRoots.peek(l.id, d)?.let { l.id + "|" + it } } }
        // THE VERSION GUARD AND THE MEMORY ARE TWO DIFFERENT QUESTIONS. forget() is the guard: a reopened tab must not
        // read as behind a buffer it has nothing to do with. The list itself stays, so reopening a file says what was
        // found in it last time - labelled "(last checked)" - instead of "No problems" about a file nobody has looked at
        // yet. One list per uri opened in this session, dropped when the process is.
        lspDiagBook.forget(uri)   // a closed document must not keep the version it last had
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
            // A REMOTE TAB'S CLOSE BELONGS TO THE SERVER'S CLIENT. When its key is not known yet there is nothing to tell,
            // and falling through to the device's client told it that a server uri had closed.
            val c = when (LspCloseTarget.pick(doc.remote != null, key != null)) {
                LspCloseTarget.Pick.REMOTE -> synchronized(remoteStartLock) { if (key == null) null else remoteLsp[key] }
                LspCloseTarget.Pick.LOCAL -> lsp
                LspCloseTarget.Pick.NONE -> {
                    android.util.Log.i("KeyPort", "lsp.close target=none remote=true key=null uri=$uri")
                    null
                }
            } ?: run {
                // Nothing to tell: a remote tab whose root is not known yet. The sweep below is the only thing that can
                // stop the client this close could not name, so it runs here too rather than after the early return.
                sweepRemoteLspClients(remaining)
                return@Thread
            }
            synchronized(lspLock) {
                lspSyncedText.remove(uri)
                if (lspOpen.remove(uri)) runCatching { c.didClose(uri) }
                // A CLIENT WHOSE LAST DOCUMENT CLOSED IS A PROCESS NOBODY IS USING. Until now the map lost an entry only
                // when the client itself disconnected, so a server outlived its documents: a file moved to another project
                // starts a second client for the new root and the old one keeps running on the server, holding memory for
                // a folder no tab has open. The check is on the documents that are still open, by the same key, using
                // peek - a close path must never start a round trip to answer whether it can stop something.
                if (key != null) {
                    val stillUsed = docs.any { d -> RemoteLangs.forScope(d.scope)?.let { l -> remoteRoots.keyFor(l.id, d.remote) } == key }
                    if (!stillUsed) {
                        val mine = synchronized(remoteStartLock) { if (remoteLsp[key] === c) remoteLsp.remove(key) else null }
                        if (mine != null) runCatching { c.stop() }
                    }
                }
                // The staged copy exists only while the document is open: one directory per tab, removed with it, so
                // filesDir does not accumulate a directory per document ever opened.
                if (uri.startsWith(lspStageRoot)) runCatching { stagedFileOf(uri)?.parentFile?.deleteRecursively() }
            }
            sweepRemoteLspClients(remaining)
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
        linkAccess = linkAccessDefault, showWelcome = showWelcomeOn,
    )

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
        // renamePreview GOES INTO PREFS WITH THE REST, or the flag is memory only: startup reads it from prefs
        // (onCreate), and nothing else ever writes it, so a settings.json that set it true applied until the next launch and
        // then silently reverted. Found while writing the device reading for the preview, before the reading ran.
        prefs.edit().putBoolean("showWelcome", s.showWelcome).putBoolean("renamePreview", s.renamePreview).putFloat("font", fontSize).putInt("tab", tabSize).putBoolean("insertSpaces", s.insertSpaces).putString("autosaveMode", autosaveMode.id).putInt("autosaveDelayMs", autosaveDelayMs).putBoolean("autosaveRemote", autosaveRemote).putBoolean("formatOnSave", formatOnSave).putBoolean("autosave", autosave).putBoolean("wrap", wrap).putString("linkAccess", linkAccessDefault).apply()
        listOf(ed1, ed2).forEach { it?.setTextSize(fontSize); it?.tabWidth = tabSize; it?.setWordwrap(wrap, true, true) }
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
        val rp = doc.remote
        if (rp != null) {
            if (doc.dirty) { toast("Save first (Ctrl+S), the server copy is older"); return }
            val node = rp + "::" + target.nodeId
            say("test.run", "pytest " + target.nodeId)
            android.util.Log.i("KeyPort", "test.run node='" + node + "' doc='" + doc.name + "' remote=true")
            runInTerminal("python3 -m pytest -q " + shq(node), rp.substringBeforeLast('/', "/").ifEmpty { "/" })
            return
        }
        // ONE FOLDER PER TAB, AND THE FILE KEEPS ITS OWN NAME. F5 prefixes the tab id to the name to avoid collisions in
        // one shared folder, but pytest collects a file by its name (`test_*.py`), and a copy called `abcd1234_test_x.py`
        // is a file pytest may refuse to look at. A folder per tab keeps the name and still cannot collide.
        val dir = java.io.File(filesDir, "run/" + doc.hotId.take(8)).apply { mkdirs() }
        val fileName = doc.name.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val dest = java.io.File(dir, fileName)
        try { dest.writeText(doc.content.toString()) }
        catch (e: Throwable) { say("run.writefail", "Could not write ${dest.name}: ${e.message}"); return }
        val node = dest.absolutePath + "::" + target.nodeId
        say("test.run", "pytest " + target.nodeId)
        android.util.Log.i("KeyPort", "test.run node='" + node + "' doc='" + doc.name + "' remote=false")
        runInTerminal("python3 -m pytest -q " + shq(node), dir.absolutePath, local = true)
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

    /** The last file the export wrote. The Uri used to be used for the write and then dropped, which is why nothing
     *  could offer to open or send it afterwards. */
    private var exportedUri: Uri? = null
    private var exportedName = ""

    /**
     * THE EXPORT'S LINE, AND WHY IT IS NOT A `say`.
     *
     * statusMsg is cleared by the next ACTION_DOWN, so an offer to open or send the file would vanish on the first
     * keystroke - and in a keyboard-first editor a keystroke is the only way the reader was ever going to reach those
     * two actions. So the line is cleared when it stops being true rather than by the next key: the next export
     * replaces it, and Open or Send replaces it with what it did. Same shape as termNotice, for the same reason.
     */
    private var exportNotice by mutableStateOf("")

    private val htmlSaveLauncher =
        registerForActivityResult(ActivityResultContracts.CreateDocument("text/html")) { uri ->
            val html = pendingHtml
            pendingHtml = null
            if (uri == null) { say("mdhtml.cancel", "Export cancelled, nothing written"); return@registerForActivityResult }
            if (html == null) { say("mdhtml.failed", "Export: there was nothing to write"); return@registerForActivityResult }
            val ok = runCatching { contentResolver.openOutputStream(uri, "wt")?.use { it.write(html.toByteArray()) } }.isSuccess
            if (!ok) { say("mdhtml.failed", "Could not write " + pendingHtmlName); return@registerForActivityResult }
            // A NO IS NOT A SILENCE: the note the question promised is said here, where the file actually went - and
            // the file is kept, so the line can offer to open or send it instead of leaving the reader to find it.
            exportedUri = uri
            exportedName = pendingHtmlName
            sayExport(MdExportDone.Where.PICKER, pendingHtmlName, pendingHtmlRelative)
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
        exportedUri = created
        exportedName = name
        sayExport(MdExportDone.Where.BESIDE, name, pendingHtmlRelative)
        android.util.Log.i("KeyPort", "mdhtml.saved to=beside name='" + name + "' bytes=" + html.length)
    }

    private fun exportMarkdownHtml() {
        val doc = docs.getOrNull(active) ?: run { say("mdhtml.nodoc", "Export HTML: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("mdhtml.notmd", "Export HTML works on .md files"); return }
        exportNoEmbed = false
        val ex = mdHtmlFor(doc)
        // THE QUESTION ONLY EXISTS WHEN THE ANSWER CHANGES THE FILE. Below the threshold there is nothing to ask: twenty
        // screenshots are 1.3 MB and no client refuses them.
        val sizeQuestion = MdExport.sizeQuestion(ex.out.html.toByteArray(Charsets.UTF_8).size, ex.embedded, doc.name)
        if (sizeQuestion != null) {
            android.util.Log.i("KeyPort", "mdhtml.size doc='" + doc.name + "' embedded=" + ex.embedded + " bytes=" + ex.out.html.toByteArray(Charsets.UTF_8).size)
            showTrackedDialog("mdexportsize", android.app.AlertDialog.Builder(this)
                .setTitle("Export HTML")
                .setMessage(sizeQuestion)
                .setPositiveButton("Embed them") { _, _ -> finishExport(doc, ex) }
                .setNegativeButton("Link them instead") { _, _ -> exportNoEmbed = true; finishExport(doc, mdHtmlFor(doc)) }
                .setNeutralButton("Cancel") { _, _ -> say("mdhtml.cancel", "Export cancelled, nothing written") }
                .create())
            return
        }
        finishExport(doc, ex)
    }

    /** Everything after the questions: the file's name, where it goes, and the note that travels with it. */
    private fun finishExport(doc: Doc, ex: HtmlExport) {
        val out = ex.out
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
     * WHAT THE READER DOES WITH THE FILE NEXT, from the line that says where it went.
     *
     * Both go through the Uri the write actually returned, with a read grant attached, because a content:// the app
     * cannot grant is a file the receiving app cannot open. Neither is proved here: the intents and the provider's
     * grant are the platform's, a bare JVM cannot assert them, and only a device read settles whether the share sheet
     * or the browser actually opens.
     */
    private fun openLastExport() {
        val u = exportedUri ?: run { say("mdhtml.none", "No exported HTML yet - Markdown: Export HTML writes one"); return }
        val i = android.content.Intent(android.content.Intent.ACTION_VIEW)
            .setDataAndType(u, "text/html")
            .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val ok = runCatching { startActivity(i) }.isSuccess
        if (!ok) { say("mdhtml.noopen", "No app on this device opens HTML, so " + exportedName + " stays where it is"); return }
        exportNotice = "Opened " + exportedName
        android.util.Log.i("KeyPort", "mdhtml.open name='" + exportedName + "'")
    }

    private fun sendLastExport() {
        val u = exportedUri ?: run { say("mdhtml.none", "No exported HTML yet - Markdown: Export HTML writes one"); return }
        val i = android.content.Intent(android.content.Intent.ACTION_SEND)
            .setType("text/html")
            .putExtra(android.content.Intent.EXTRA_STREAM, u)
            .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val ok = runCatching { startActivity(android.content.Intent.createChooser(i, "Send " + exportedName)) }.isSuccess
        if (!ok) { say("mdhtml.nosend", "No app on this device accepts an HTML file"); return }
        exportNotice = "Sending " + exportedName
        android.util.Log.i("KeyPort", "mdhtml.send name='" + exportedName + "'")
    }

    /**
     * The line after a successful write: where it went, and the two keys that act on it. The wording and whether there
     * is a file to offer are [MdExportDone]'s, so the sentence is asserted on a bare JVM; what is here is the state the
     * two actions read and the log line the device rows read.
     */
    private fun sayExport(where: MdExportDone.Where, name: String, relativeTargets: Int) {
        val done = MdExportDone.done(where, name, relativeTargets, openKey = "Ctrl+Alt+O", sendKey = "Ctrl+Alt+X")
        exportNotice = done.line
        if (!done.open) exportedUri = null
        // The line is the newest news, so the two messages it outlives are cleared rather than shown over it.
        statusMsg = ""
        termNotice = ""
        android.util.Log.i("KeyPort", "mdhtml.saved to=" + (if (where == MdExportDone.Where.BESIDE) "beside" else "picker") + " name='" + name + "' relative=" + relativeTargets)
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
     * THE EXPORT CARRIES ITS OWN IMAGES, and says so when it cannot.
     *
     * [MdHtml] writes the document and leaves every image pointing at the path the markdown used, so an export that
     * opens perfectly on this phone arrives on a laptop with broken pictures - and a broken picture with no alt text
     * looks like nothing was ever there. [MdExportImages] puts the bytes inside the file as data: URIs and replaces an
     * image it could not read with a visible line naming it.
     *
     * [MdExportImageReader] is the half that reaches the bytes: a path in the vault, or a document behind a SAF tree the
     * user granted. Both export paths go through here, the saved file and the copied HTML, because a clipboard full of
     * HTML pasted into a mail has exactly the same problem as a file sent to someone else.
     */
    /** Said once per session: a pack whose entries are skipped must reach the reader, but not on every keystroke. */
    private var packNotesSaid = false

    /**
     * THE PROJECT'S SNIPPET PACK, read from `.keyport/snippets.json` at the folder the document lives in.
     *
     * A document behind a SAF tree has no path on disk, so the pack is read the same way the document itself was: a real
     * path through File, anything else by appending to the document's own uri and reading through the resolver.
     *
     * A PACK THAT IS NOT WHAT ITS AUTHOR THINKS IT IS SAYS SO ONCE. Entries that were skipped and a file that does not
     * parse both arrive in [SnippetPackLoad.Loaded.notes], and they are shown rather than logged: a snippet file whose
     * entries are silently ignored is a file whose author will conclude the feature is broken, and from where they are
     * standing they will be right.
     */
    private fun projectSnippets(doc: Doc): List<Snippet> {
        val text = readProjectPack(doc)
        val loaded = SnippetPackLoad.fromText(text)
        if (loaded.notes.isNotEmpty() && !packNotesSaid) {
            packNotesSaid = true
            loaded.notes.forEach { say("snippets.pack", it) }
            android.util.Log.i("KeyPort", "snippets.pack doc='" + doc.name + "' present=" + loaded.present + " snippets=" + loaded.snippets.size + " notes=" + loaded.notes.size)
        }
        return loaded.snippets
    }

    private fun readProjectPack(doc: Doc): String? {
        val u = doc.uri ?: return null
        return runCatching {
            if (u.scheme == "file") {
                val path = u.path ?: ""
                val dir = path.substringBeforeLast('/', "")
                val f = java.io.File(dir, SnippetPackLoad.RELATIVE)
                if (f.isFile) f.readText() else null
            } else {
                val base = u.toString().substringBeforeLast('/')
                contentResolver.openInputStream(android.net.Uri.parse(base + "/" + SnippetPackLoad.RELATIVE))
                    ?.use { it.readBytes().toString(Charsets.UTF_8) }
            }
        }.getOrNull()
    }

    /** The export as it will be written, with the two numbers the reader's questions are asked about. */
    private data class HtmlExport(val out: MdHtml.Out, val embedded: Int)

    /** Set by the "Link them instead" answer, and cleared at the start of every export: a choice is not a preference. */
    private var exportNoEmbed = false

    private fun mdHtmlFor(doc: Doc): HtmlExport {
        val out = MdHtml.document(doc.content.toString(), title = doc.name.substringBeforeLast('.'))
        // THE READER CHOSE A FILE THAT ARRIVES over a file that is complete and bounced, so the images stay paths and the
        // document is exported as it was written. The LINK CHECK still runs: a relative image is now one of the things
        // that will not resolve where the file is going, and the reader chose that, but the links are a separate answer
        // they did not choose and still need to see.
        if (exportNoEmbed) {
            val linksOnly = MdExportLinks.check(out.html, MdExportImageReader.exists(contentResolver, doc.uri))
            return HtmlExport(out.copy(html = linksOnly.html, notes = MdExportNotes.join(out.notes, MdExportImages.Result(out.html, 0, emptyList()), linksOnly)), 0)
        }
        val embedded = MdExportImages.embed(out.html, MdExportImageReader.reader(contentResolver, doc.uri))
        // A LINK CANNOT BE PUT INSIDE THE FILE the way an image can, so it is checked and named instead: the HTML comes
        // back untouched and the note says which links will not resolve where the export is going.
        val links = MdExportLinks.check(embedded.html, MdExportImageReader.exists(contentResolver, doc.uri))
        if (embedded.embedded > 0 || embedded.missing.isNotEmpty() || links.broken.isNotEmpty()) {
            android.util.Log.i("KeyPort", "mdhtml.images doc='" + doc.name + "' embedded=" + embedded.embedded +
                " missing=" + embedded.missing.size + " brokenLinks=" + links.broken.size +
                " dangling=" + links.dangling.size)
        }
        return HtmlExport(out.copy(html = links.html, notes = MdExportNotes.join(out.notes, embedded, links)), embedded.embedded)
    }

    private fun copyMarkdownHtml() {
        val doc = docs.getOrNull(active) ?: run { say("mdhtml.nodoc", "Copy HTML: no document open"); return }
        if (doc.scope != "text.html.markdown") { say("mdhtml.notmd", "Copy HTML works on .md files"); return }
        val out = mdHtmlFor(doc).out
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
                    val r = applyRefusal(uri, reqV, snap, doc.content.toString(), "renamed", we?.versions?.get(uri))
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
        // THE PROJECT'S OWN SNIPPETS GO FIRST: expandAll has taken an `extra` list and checked it before the built-in
        // pack since it was written, and until now no call site passed one - the seam was dead. A project's pack lives
        // at .keyport/snippets.json beside the folder the document is in.
        val extra = projectSnippets(doc)
        val res = runCatching { SnippetEngine.expandAll(text, idx, Snippets.languageForFile(doc.name), SnippetEngine.contextFor(doc.uri?.path ?: doc.name, text, idx, if (ed.cursor.isSelected) ed.cursor.left..ed.cursor.right else null, indentUnit = IndentStyle.unit), extra = extra) }.getOrNull() ?: return false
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
            applyProblems(doc, ds?.map { toDiag(it) } ?: emptyList())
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

    private fun gitRun(title: String, refresh: Boolean = false, onFailure: (Throwable) -> Unit = {}, f: () -> String) {
        toast("$title...")
        Thread {
            try {
                // A LOCAL FOLDER NEEDS NO SERVER ROUND TRIP: gitDir() is already the folder, so the canon only runs
                // when there is no local folder and the server's cwd still has to be established.
                if (gitDir().isEmpty()) remoteFs.canon(".").also { remoteFs.cwd = it }
                val out = f().ifBlank { "(no output)" }
                // A command that changes which files exist re-lists the tree, on success only: a refused pull changed
                // nothing, and re-listing after it would move the tree under a user whose command failed.
                if (refresh) refreshTree()
                runOnUiThread { showText("git $title.txt", out) }
            } catch (e: Throwable) {
                runCatching { onFailure(e) }
                // A failure opens the same kind of document a success does. A toast is two seconds long, cannot be
                // scrolled or copied, and in a keyboard flow it is gone before it is read - so the one thing the user
                // needs when a command fails (git's own sentence about why) was the one thing the screen never held.
                // THREE OUTCOMES, THREE DOCUMENTS. A failure is git's own refusal; an unknown is this app admitting it
                // could not read the result, which is a different sentence and must not be titled like a success - a
                // document that says "git checkout x" over a command nobody knows the end of is the frame this whole
                // series is about.
                val git = e as? GitFailure
                val unknown = e as? GitUnknown
                val body = when {
                    git != null -> "git ${git.args} exited ${git.code}\n\n${git.words}"
                    unknown != null -> "git ${unknown.args}: whether this ran is not known - ${unknown.why}.\n\n" +
                        "Nothing here says it failed, and nothing says it worked.\n\n" + unknown.out
                    else -> e.message ?: e.toString()
                }
                // git's own first line goes into the log, because the document body is an editor buffer and nothing but a
                // human reads it: the row that covers this case has to be able to see that git spoke, not only that a tab
                // opened. One line, newlines folded, so a log reader can grep it.
                val said = git?.words?.lineSequence()?.firstOrNull { it.isNotBlank() }?.trim()?.replace('\n', ' ') ?: ""
                val kind = if (git != null) "git" else if (unknown != null) "unknown" else "other"
                if (perfLog) android.util.Log.i("KeyPort", "git.failure title=$title kind=$kind" + (if (git != null) " args=${git.args} code=${git.code} words=$said" else "") + (if (unknown != null) " why=${unknown.why}" else ""))
                runOnUiThread { showText("git $title " + (if (unknown != null) "(unknown)" else "(failed)") + ".txt", body.ifBlank { "(no output)" }) }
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
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
        }.start()
    }


    /**
     * Point this folder's origin at a URL, saying where and what before it is written.
     *
     * ONE REMOTE, NAMED origin, because that is what a repository created here needs and what every other command in the
     * panel already reads. The prompt carries the folder and the fact that it will point there; a folder that already has
     * an origin is shown the URL it has now (redacted, because a clone can carry a password in it) and the same prompt
     * changes it instead of adding a second one.
     *
     * THREE THINGS ARE REFUSED BEFORE ANYTHING IS WRITTEN, each with its own sentence: a URL that is not a URL, an origin
     * that already points there, and an empty answer. Everything else is git's to refuse, in git's words.
     */
    private fun remoteSetRun() {
        val dir = gitDir()
        if (dir.isEmpty()) { toast("Open a folder first"); return }
        Thread {
            try {
                val current = gitNow().remotes(dir).firstOrNull { it.first == ORIGIN }
                runOnUiThread {
                    val prompt = if (current == null) "Remote URL for origin in $dir - this folder will point there"
                        else "New URL for origin in $dir - it points at ${GitToken.redact(current.second)} now"
                    promptInput(prompt) { ans ->
                        val url = ans.trim()
                        when {
                            url.isEmpty() -> toast("Cancelled")
                            !GitRemote.looksLikeGitUrl(url) -> toast("That is not a git URL or a path")
                            current != null && current.second == url -> toast("origin already points there")
                            else -> Thread {
                                try {
                                    if (current == null) gitNow().addRemote(dir, ORIGIN, url) else gitNow().setRemoteUrl(dir, ORIGIN, url)
                                    runOnUiThread { gitTick++; toast("origin -> ${GitToken.redact(url)}") }
                                } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
                            }.start()
                        }
                    }
                }
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
        }.start()
    }

    /** Forget this folder's origin, in two presses: the URL is shown and has to be confirmed. */
    private fun remoteRemoveRun() {
        val dir = gitDir()
        if (dir.isEmpty()) { toast("Open a folder first"); return }
        Thread {
            try {
                val current = gitNow().remotes(dir).firstOrNull { it.first == ORIGIN }
                if (current == null) { runOnUiThread { toast("This folder has no origin remote") }; return@Thread }
                runOnUiThread {
                    promptInput("Type yes to remove origin (${GitToken.redact(current.second)}) from $dir") { ans ->
                        if (!ans.trim().equals("yes", ignoreCase = true)) { toast("Cancelled"); return@promptInput }
                        Thread {
                            try { gitNow().removeRemote(dir, ORIGIN); runOnUiThread { gitTick++; toast("origin removed") } }
                            catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
                        }.start()
                    }
                }
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
        }.start()
    }

    /**
     * Save, replace, or remove the token for this folder's host, then say whether it works.
     *
     * THE HOST IS THE FOLDER'S OWN UPSTREAM, not something the user types: a token is for a host, and the host is
     * already in the remote. A folder with no upstream gets no prompt, because there is nothing to authenticate to.
     *
     * THE FIELD IS NOT MASKED, and that is the app's limitation rather than a choice: there is no masked input path
     * anywhere in it. What the token does not do is leave the device - it is encrypted under a Keystore key and handed
     * to one child process at a time - and the input line is cleared as soon as it is read.
     */
    private fun gitTokenRun() {
        val dir = gitDir()
        if (dir.isEmpty()) { toast("Open a folder first"); return }
        Thread {
            try {
                val url = gitNow().remoteUrl(dir)
                val host = if (url == null) "" else GitToken.hostOf(url)
                if (host.isEmpty()) {
                    runOnUiThread { toast("This folder has no upstream to authenticate to") }
                    return@Thread
                }
                if (gitTokens.has(host)) {
                    runOnUiThread {
                        promptInput("A token is saved for $host. Type remove to delete it, or paste a new one to replace it", mask = true) { ans ->
                            query = ""
                            clearClipboardIf(ans.trim())
                            val a = ans.trim()
                            when {
                                a.isEmpty() -> toast("Cancelled")
                                a.equals("remove", ignoreCase = true) -> { gitTokens.remove(host); toast("Token removed for $host") }
                                else -> saveAndCheckToken(host, a, dir)
                            }
                        }
                    }
                } else {
                    runOnUiThread {
                        promptInput("Paste the token for $host - it is stored encrypted on this device and never shown again", mask = true) { ans ->
                            query = ""
                            clearClipboardIf(ans.trim())
                            val a = ans.trim()
                            if (a.isEmpty()) toast("Cancelled") else saveAndCheckToken(host, a, dir)
                        }
                    }
                }
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
        }.start()
    }

    /**
     * Take a pasted token out of the clipboard, but only when the clipboard still holds exactly that.
     *
     * A token pasted from a password manager stays in the clipboard afterwards, where the next app that reads it gets a
     * credential the user thought they had put away. It is cleared ONLY on a match, so this cannot wipe something the
     * user copied for a different reason between the paste and the save. Below Android 10 there is no clearPrimaryClip,
     * so the clipboard is set to an empty clip instead - the text is gone either way.
     */
    private fun clearClipboardIf(text: String) {
        if (text.isEmpty()) return
        runCatching {
            val cm = getSystemService(android.content.ClipboardManager::class.java) ?: return
            val current = cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(this)?.toString()
            if (current != text) return
            if (android.os.Build.VERSION.SDK_INT >= 28) cm.clearPrimaryClip()
            else cm.setPrimaryClip(android.content.ClipData.newPlainText("", ""))
        }
    }

    /**
     * Store [token] for [host] and ask the remote whether it works.
     *
     * A SAVED TOKEN THAT IS WRONG IS WORSE THAN NO TOKEN, because the user believes they fixed it. The answer is one of
     * three sentences and never git's output: a wrong token, an expired one and one without permission are the same
     * authentication failure to git, and a phone with no signal is not a refusal.
     */
    private fun saveAndCheckToken(host: String, token: String, dir: String) {
        gitTokens.save(host, token)
        Thread {
            val url = runCatching { gitNow().remoteUrl(dir) }.getOrNull()
            val check = if (url == null) RemoteCheck.Unknown else
                try { withGitCredentials(dir) { gitNow().checkRemote(url) } } catch (t: Throwable) { RemoteCheck.Unknown }
            runOnUiThread { toast(GitToken.checkSentence(check)) }
        }.start()
    }

    /**
     * Copy a repository into the open folder, saying where it will land before it lands.
     *
     * The prompt names the folder that will be created ("a folder named after it is created here") because the name is
     * not known until the URL is typed, and the toast afterwards names it exactly. A clone that is refused - the
     * directory exists, the URL is wrong, there are no credentials - comes back as git's own words through
     * GitPanelError, and a clone that was stopped says what it cannot rule out: a partial directory may be left behind.
     */
    private fun cloneRepoRun() {
        val dir = gitDir()
        if (dir.isEmpty()) { toast("Open a folder first"); return }
        // THE DESTINATION IS IN THE QUESTION, not in the toast afterwards: the folder that will be created is inside the
        // folder the panel is already on, and the prompt names that folder so the user knows where the work will land
        // before anything is written.
        promptInput("Clone into $dir - a folder named after the URL is created there. URL:") { url ->
            val u = url.trim()
            if (u.isEmpty()) { toast("Cancelled"); return@promptInput }
            val name = GitRemote.cloneDirName(u)
            if (name.isEmpty()) { toast("That URL has no repository name in it"); return@promptInput }
            Thread {
                try {
                    withGitCredentials(dir) { gitNow().clone(u, dir) }
                    runOnUiThread { gitTick++; refreshTree(); toast("Cloned into $dir/$name") }
                } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
            }.start()
        }
    }

    /**
     * Make the open folder a repository, saying what that writes before it writes it.
     *
     * `git init` puts a `.git` directory inside the user's project. That is the whole change, it is their project, and it
     * is a directory that was not there before - so the panel names the folder and the directory before the tap that does
     * it, instead of reporting it afterwards in a document. Everything else here acts on a repository that already
     * exists; this is the one action that creates one, and it is the only one that has to ask first for that reason.
     *
     * THREE THINGS ARE DECIDED HERE, not by git's failure:
     *  - ALREADY A REPOSITORY: nothing happens and the panel says so. Re-initialising is legal, and it is not what a
     *    user who typed "init" into a repository meant.
     *  - GIT THAT CANNOT RUN: the command says which of the three states applies (absent, in Termux where this app cannot
     *    reach it, or installed) instead of opening a prompt for an action that cannot finish. The sentence is the one
     *    the panel already uses, so a device without git is not told something new here.
     *  - A FOLDER THAT CANNOT BE WRITTEN: git says it, in git's words, through GitPanelError. Testing writability first
     *    would be this app's guess about a filesystem; the command that fails is the one that knows.
     */
    private fun initRepoRun() {
        val dir = gitDir()
        if (dir.isEmpty()) { toast("Open a folder first"); return }
        Thread {
            try {
                val already = gitNow().isRepo(dir)
                val noGit = if (!isLocalFolder()) false else {
                    val installed = LocalGit.Check.fresh(gitCheck, System.currentTimeMillis())
                        ?: LocalGit.installed(localShell()).also { gitCheck = LocalGit.Check(it, System.currentTimeMillis()) }
                    !installed
                }
                val why = when {
                    !noGit -> ""
                    termuxInstalled() -> LocalGit.MISSING_TERMUX
                    else -> LocalGit.MISSING
                }
                runOnUiThread {
                    if (already) toast("$dir is already a repository")
                    else if (noGit) toast(why)
                    else promptInput("Type yes to create a .git folder in $dir") { ans ->
                        if (!ans.trim().equals("yes", ignoreCase = true)) { toast("Cancelled"); return@promptInput }
                        Thread {
                            try {
                                gitNow().init(dir)
                                // THE PANEL RE-READS, so the row that made it a repository is replaced by the changes in
                                // it without the user pressing Refresh.
                                runOnUiThread { gitTick++; refreshTree(); toast("Repository created: $dir/.git") }
                            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
                        }.start()
                    }
                }
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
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
                // READ FROM THE INDEX, NOT FROM THE WORD: git's sentence is what the document shows, but whether a
                // conflict exists is a fact about the tree, and `stash apply` that half-applied one leaves unmerged
                // entries behind it. Classifying by the word means a reworded git says "refused" over a tree that needs
                // resolving, and the user goes looking for a conflict they were told is not there.
                val result = when {
                    ok -> "applied"
                    gitNow().hasConflicts(root) -> "conflict"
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
                if (result == "undone") refreshTree()   // the commit's files came back into the working tree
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
                        if (b.remote) gitRun("checkout ${b.name}", refresh = true) { gitNow().checkoutTrack(gitDir(), b.name) }
                        else gitRun("checkout ${b.name}", refresh = true) { gitNow().checkout(gitDir(), b.name) }
                    }
                }
                runOnUiThread { if (rows.isEmpty()) say("git.nobranches", "No branches (not a git repo?)") else showList(rows, "Switch branch (Enter checks out)") }
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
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
                    refreshTree()   // a discard or a removal changes which files exist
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
            } catch (e: Throwable) { runOnUiThread { toast(GitPanelError.sentence(e)) } }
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
                // A FAILED INTENT-TO-ADD IS NOT "NO HUNK AT THIS LINE". `git add -N` is what gives a new file a diff at
                // all; when it is refused, the hunk list comes back empty and the pane said the line had no unstaged
                // hunk - a sentence about the user's line, over a command that never ran. Its refusal is kept and said
                // instead, in git's own words.
                var intentSaid: String? = null
                fun withHunks(): Pair<List<GitHunk>, Boolean> {
                    val first = gitNow().unstagedHunks(root, rel)
                    if (first.isNotEmpty() || !isNew) return first to false
                    intentSaid = try { gitNow().addIntent(root, rel); null } catch (t: Throwable) { GitPanelError.sentence(t) }
                    if (intentSaid != null) return emptyList<GitHunk>() to false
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
                        if (i == null) { undoIntent(added); intentSaid ?: "no unstaged hunk at line $line" } else {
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
                        if (i == null) { undoIntent(added); intentSaid ?: "no unstaged hunk at line $line" } else {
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
                                } catch (t: Throwable) { GitPanelError.sentence(t) }
                                val sel = paletteSel
                                runOnUiThread { loadGit(sel); sayIfFailed(said) }
                            }.start()
                        },
                        alt = { openHunkDiff(c.path, c.isStaged) },
                    )
                }
                runOnUiThread { palRows = rows; paletteSel = keepSel.coerceIn(0, (rows.size - 1).coerceAtLeast(0)); palInfo = "branch $br, ${ch.size} changes" + abText + "  (Enter stages/unstages the file, Ctrl+Enter stages one hunk)" + (if (skipped.isEmpty()) "" else "  -  git printed ${skipped.size} line(s) that are not file entries: ${skipped.first()}") }            } catch (e: Throwable) { runOnUiThread { palInfo = GitPanelError.sentence(e) } }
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
                // GREP'S STATUS COMES BACK WITH THE HITS: exit 1 is "no lines selected" and exit 2 is "could not run",
                // and exec drops both, so a search that never ran used to read as a search that found nothing.
                // WHAT RAN, AND WHERE. palInfo carries "Searching <dir> ..." only until the answer replaces it, and nothing
                // else recorded the directory or the pattern - so a run could not tell a search of the wrong tree from a
                // search of the right one that found nothing, and F09-SERVER-GREP's run 52544519606 was undecidable for
                // exactly that reason. One line, before the search, naming the three things that decide it.
                android.util.Log.i("KeyPort", "grep dir=${remoteFs.cwd} mode=$mode pattern=${q.take(80)}")
                val listing = RemoteGrep.parse(remoteFs.exec(RemoteGrep.command(shq(remoteFs.cwd), "'$esc'", mode, caseSens)))
                val rows = listing.hits.map { h ->
                    PRow("${h.path.removePrefix(remoteFs.cwd).trimStart('/')}:${h.line}  ${h.text.trim().take(70)}") { openRemote(h.path, h.line) }
                }
                runOnUiThread {
                    if (searchedQuery == q) {
                        palRows = rows
                        paletteSel = 0
                        palInfo = (if (!listing.ok) listing.refusal
                                   else (if (rows.isEmpty()) "No results" else "${rows.size} results") +
                                       (if (listing.note.isEmpty()) "" else "  -  ${listing.note}")) + note
                    }
                }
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
                            selectPreset: Boolean = false, mask: Boolean = false, action: (String) -> Unit) {
        inputMask = mask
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

    private fun searchOpts() = SearchOpts(useRegex, caseSens)
    private fun flagsLabel() = (if (caseSens) " [Aa]" else " [aa]") + (if (useRegex) " [.*]" else "") + "  Alt+C case, Alt+R regex"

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
            val files = ws.files
            // A FILE THE SEARCH COULD NOT READ IS NOT A FILE WITHOUT A MATCH. It is counted, and the count is printed
            // beside the result: "No results in 40 files" over 12 files that were never opened is the same silence the
            // panel had over a git it could not run.
            var unreadable = 0
            var capped = false
            for (e in files) {
                if (hits.size >= 60) { capped = true; break }
                try {
                    val text = contentResolver.openInputStream(e.uri)?.use { readLimited(it, ProjectReplace.MAX_FILE_BYTES) }
                    if (text == null) { unreadable++; continue }
                    if (text.take(2000).any { it == 0.toByte() }) continue   // a binary file has no lines to match
                    for ((ln, prev) in ProjectReplace.matchLines(String(text), re, 60 - hits.size)) {
                        hits.add(PRow("${e.path}:$ln  $prev") { openAt(e.uri, ln) })
                    }
                } catch (_: Exception) {
                    unreadable++
                }
            }
            runOnUiThread {
                if (searchedQuery == q) {
                    palRows = hits
                    paletteSel = 0
                    palInfo = PaletteHint.search(hits.size, files.size, unreadable, capped, flagsLabel())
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
                    for (e in workspace?.files ?: emptyList()) {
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
    private fun setClipboard(t: String) {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        cm.setPrimaryClip(android.content.ClipData.newPlainText("KeyPort", t))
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
    private fun pasteIntoEditor(text: String) {
        if (text.isEmpty()) return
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
        // THE LINK DECISION IS NOT HERE ANY MORE. It is in KpEditor.pasteText, because Sora has six paste entry points
        // and this branch is only one of them: wiring it here made the feature work on Ctrl+V and do nothing on the
        // long-press menu, which is the gesture a phone actually uses. Every path above reaches the override.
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
        showList(l.map { s -> PRow(recentName(s)) { openUri(Uri.parse(s)) } }, "Recent files")
    }

    private fun showRecentFolders() {
        val l = prefs.getString("recent_folders", null)?.split("\n")?.filter { it.isNotBlank() } ?: emptyList()
        if (l.isEmpty()) { say("recent.nofolders", "No recent folders"); return }
        showList(l.map { s -> PRow(recentName(s)) { openFolder(Uri.parse(s), remember = true) } }, "Recent folders")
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
