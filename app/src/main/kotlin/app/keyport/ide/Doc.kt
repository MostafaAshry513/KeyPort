package app.keyport.ide

import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.github.rosemoe.sora.text.Content
import io.github.rosemoe.sora.text.ContentListener

/** One open file (tab). The Content object keeps its own undo history while the tab is in the background. */
/** Global edit counter: lets the activity know unsaved text changed since the last hot copy. */
@Volatile var edits: Int = 0

class Doc(uri: Uri?, name: String, text: String) {
    var uri by mutableStateOf(uri)
    var name by mutableStateOf(name)
    var dirty by mutableStateOf(false)
    val content = Content(text)

    /** Set after a first Ctrl+W on a dirty tab; a second Ctrl+W then discards. */
    var closeArmed = false

    /** The first tab on a fresh start: shows the Welcome screen instead of an empty file. */
    var isWelcome = false

    /** Provider modified time recorded when the file was read or last written (0 = unknown). */
    var diskMtime: Long = 0

    /**
     * SHA-256 of the bytes this tab last saw on disk (at open) or last wrote (at save), and their size. Null or 0
     * means unknown: a tab restored from a store written before this existed, a remote tab, or a read that failed.
     * The guard decides from these bytes, not from [diskMtime], because the provider's stamp is not a witness of our
     * own write - see ExternalChange.decide.
     */
    var contentHash: String? = null
    var contentSize: Int = 0
    /**
     * The FILE's length when this tab read it or last wrote it (0 = unknown). [contentHash] and [contentSize] are of the
     * bytes this tab HOLDS, which for a file over the cap is its first window - so for a truncated tab they cannot see an
     * edit past that window. This is the length of the whole file, from the provider's descriptor rather than from the
     * bytes read, and it is what lets the guard notice that the file grew or shrank outside the window it shows.
     */
    var fileLength: Long = 0

    /** Stable id of this tab's hot-exit copy. */
    var hotId: String = java.util.UUID.randomUUID().toString()

    /** Absolute path on the SSH server when this tab is a remote file. */
    var remote: String? = null
    /** HEAD text of this remote file split in lines (null = not loaded or not in a repo) and the load state. */
    @Volatile var gitBase: List<String>? = null
    /** Project root on the server that this tab's language server was started in (null = not looked up). */
    // The remote LSP root is NOT here: it is a fact about the folder, and it lives in RemoteRoots keyed by folder.
    @Volatile var gitBaseState = 0   // 0 = not tried, 1 = loading, 2 = done
    var isSettings = false
    /** Last caret (0-based), kept so a pane rebuild or tab switch restores it. One slot per pane, like the folds: a
     *  split editor shows one document in two views and each view owns its own caret, so a rebuilt pane comes back to
     *  its own position instead of the other pane's. */
    var caretLine = 0
    var caretCol = 0
    private var caretLinePrimary = 0
    private var caretColPrimary = 0
    private var caretLineSecondary = 0
    private var caretColSecondary = 0

    /** The caret of the pane that owns [primary], or of the focused pane when no pane is given. */
    fun caretFor(primary: Boolean?): Pair<Int, Int> = when (primary) {
        true -> caretLinePrimary to caretColPrimary
        false -> caretLineSecondary to caretColSecondary
        null -> caretLine to caretCol
    }

    /** Record a caret for [primary]'s pane and, when that pane is the focused one, as the document's current caret. */
    fun setCaret(primary: Boolean, line: Int, col: Int, focused: Boolean) {
        if (primary) { caretLinePrimary = line; caretColPrimary = col } else { caretLineSecondary = line; caretColSecondary = col }
        if (focused) { caretLine = line; caretCol = col }
    }
    var isKeys = false
    var isTasks = false
    var enc: EncodingInfo? = null
    var remoteMtime: Long = 0
    var overwriteArmed = false
    /**
     * True once an autosave refusal has been said on the status line for this episode. Autosave runs on a timer, so a
     * refusal that spoke on every cycle would rewrite the status line under the user and write a said record per
     * cycle, which is the record a row counts. One refusal, one line; a save that lands clears it.
     */
    var externalSaid = false
    var light = false
    var readOnly = false
    /** Set when the provider refused a write (shared content:// grant). Save and autosave skip it; Save As still works. */
    var noWrite = false
    var note: String? = null
    /** Persistent status-line text for a truncated tab, e.g. "read-only, first 2 of 13 MB". */
    var statusNote: String? = null
    /**
     * Set once this tab has announced why it takes no typing. The refusal is silent by construction - the editor is not
     * editable, so the framework drops the keystroke and says nothing - and a tab that announced on every key would be
     * worse than one that says nothing at all. Once per visit: a reopened file is a new Doc.
     */
    var refusalAnnounced = false
    /** 0-based breakpoint lines for pdb (R14). In memory only; not shifted by edits. */
    /** Saved fold ranges [s0,e0,s1,e1,...], kept so folds survive tab switches and pane rebuilds. */
    var foldsPrimary = IntArray(0)
    var foldsSecondary = IntArray(0)
    fun foldsFor(primary: Boolean) = if (primary) foldsPrimary else foldsSecondary
    fun setFolds(primary: Boolean, a: IntArray) { if (primary) foldsPrimary = a else foldsSecondary = a }
    val breakpoints = java.util.TreeSet<Int>()
    /** True once this Doc has asked the breakpoint store for its lines: one load per tab, however often it is activated. */
    var bpLoaded = false

    init {
        content.addContentListener(object : ContentListener {
            override fun beforeReplace(content: Content) {}
            override fun afterInsert(
                content: Content, startLine: Int, startColumn: Int,
                endLine: Int, endColumn: Int, insertedContent: CharSequence,
            ) { if (isWelcome) { isWelcome = false; this@Doc.name = "untitled.txt" }; dirty = true; closeArmed = false; edits++; onEdited?.invoke(this@Doc) }
            override fun afterDelete(
                content: Content, startLine: Int, startColumn: Int,
                endLine: Int, endColumn: Int, deletedContent: CharSequence,
            ) { if (isWelcome) { isWelcome = false; this@Doc.name = "untitled.txt" }; dirty = true; closeArmed = false; edits++; onEdited?.invoke(this@Doc) }
        })
    }

    companion object {
        /**
         * Called after any insert or delete, on the thread that made it, for every tab. The host arms its autosave
         * timer from here, so a Doc needs no knowledge of autosave and the editor needs no second listener. Null in
         * every context that has no timer to arm (the JVM tests build Docs without one), and one null check per
         * keystroke when it is set.
         */
        @Volatile var onEdited: ((Doc) -> Unit)? = null
    }

    val scope: String? get() = if (light || readOnly) null else Syntax.scopeFor(name)
}
