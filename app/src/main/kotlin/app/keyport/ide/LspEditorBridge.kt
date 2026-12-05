package app.keyport.ide

import java.util.concurrent.ConcurrentHashMap

/**
 * Glue between an editor and the LSP client. Pure JVM. Owns per-document version + text mirror, groups diagnostics per line,
 * and builds completion popups from the mirrored text. The editor side only needs three calls:
 *
 *   bridge.open(uri, "python", text)            // when a tab opens
 *   bridge.edit(uri, TextChange(...))           // from Sora's content-change callback (one call per edit, in order)
 *   bridge.close(uri)                           // when the tab closes
 *   val rows = bridge.popup(uri, lsp.completion(uri, line, col), line, col)   // in requestAutoComplete
 *   bridge.onLineDiagnostics = { uri, byLine -> ... }   // paint squiggles / gutter marks (called on the reader thread)
 *
 * Wire to a real client with [LspEditorBridge.forClient].
 */
class LspEditorBridge(
    private val openDoc: (uri: String, languageId: String, version: Int, text: String) -> Unit,
    private val changeDoc: (uri: String, version: Int, changes: List<TextChange>) -> Unit,
    private val closeDoc: (uri: String) -> Unit,
) {
    /** uri + diagnostics grouped by zero-based start line, most severe first. */
    @Volatile var onLineDiagnostics: ((uri: String, byLine: Map<Int, List<Diagnostic>>) -> Unit)? = null

    private class Doc(var version: Int, var text: String)
    private val docs = ConcurrentHashMap<String, Doc>()
    /** Last version used per URI. Deliberately NOT cleared by [close]: a reopened document continues from here. */
    private val lastVersion = HashMap<String, Int>()
    private val lock = Any()
    private val diags = ConcurrentHashMap<String, Map<Int, List<Diagnostic>>>()

    fun open(uri: String, languageId: String, text: String) {
        // Continue the counter across close and reopen. A document that restarts at 1 is indistinguishable from the
        // one before it, so a reply for the old document would look fresh for the new one (ABA).
        val version = synchronized(lock) {
            val v = (lastVersion[uri] ?: 0) + 1
            lastVersion[uri] = v
            docs[uri] = Doc(v, text)
            v
        }
        openDoc(uri, languageId, version, text)
    }

    fun edit(uri: String, change: TextChange) {
        val version = synchronized(lock) {
            val d = docs[uri] ?: return
            d.text = LspClient.applyChange(d.text, change)
            d.version++
            lastVersion[uri] = d.version
            d.version
        }
        changeDoc(uri, version, listOf(change))
    }

    fun close(uri: String) {
        synchronized(lock) { if (docs.remove(uri) == null) return }
        diags.remove(uri); closeDoc(uri)
    }

    /**
     * Current document version, or null if not open. Increases for every open, edit and reopen of [uri] and never
     * restarts at 1, so it is safe to compare two readings to decide whether a reply still belongs to this document.
     */
    fun version(uri: String): Int? = synchronized(lock) { docs[uri]?.version }

    /** Current mirrored text, or null if not open. */
    fun text(uri: String): String? = synchronized(lock) { docs[uri]?.text }

    /** Feed this from LspClient.onDiagnostics. */
    fun handleDiagnostics(uri: String, list: List<Diagnostic>) {
        val by = list.groupBy { it.range.start.line }.mapValues { (_, v) -> v.sortedBy { if (it.severity == 0) 9 else it.severity } }
        diags[uri] = by
        onLineDiagnostics?.invoke(uri, by)
    }

    /** 1 error, 2 warning, 3 info, 4 hint, 0 if the line is clean. */
    fun worstSeverity(uri: String, line: Int): Int = diags[uri]?.get(line)?.firstOrNull()?.severity ?: 0

    /** Popup rows for [items] at [line]/[col], using the mirrored line text. */
    fun popup(uri: String, items: List<CompletionItem>, line: Int, col: Int, max: Int = 50): List<PopupItem> {
        val lineText = (text(uri) ?: "").split('\n').getOrElse(line) { "" }
        return LspFeatures.popup(items, lineText, line, col, max)
    }

    companion object {
        /** Whether typing should auto-open completion: after '.', or while inside an identifier. */
        fun shouldTrigger(lineText: String, col: Int): Boolean {
            if (col <= 0 || col > lineText.length) return false
            val c = lineText[col - 1]
            return c == '.' || c.isLetterOrDigit() || c == '_'
        }

        /** Builds a bridge on a real client and hooks its diagnostics. */
        fun forClient(client: LspClient): LspEditorBridge {
            val b = LspEditorBridge(client::didOpen, client::didChange, client::didClose)
            client.onDiagnostics = { uri, l -> b.handleDiagnostics(uri, l) }
            return b
        }
    }
}
