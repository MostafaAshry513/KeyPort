package app.keyport.ide

import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine

/** Sends one JSON-RPC request and returns `result` (blocking; throws on error/timeout). */
fun interface LspRpc {
    fun request(method: String, params: Any?, timeoutMs: Long): Any?
}

fun LspClient.asRpc(): LspRpc = LspRpc { m, p, t -> this.requestBlockingInternal(m, p, t) }

data class LspLocation(val uri: String, val range: LspRange)
data class LspTextEdit(val range: LspRange, val newText: String)
/** uri -> edits. Apply with [LspFeatures.applyEdits]. */
data class WorkspaceEdit(
    val changes: Map<String, List<LspTextEdit>>,
    /** uri -> document version the server computed the edits for (from documentChanges), null/absent if unversioned. */
    val versions: Map<String, Int?> = emptyMap(),
    /** Resource operations this client cannot perform (file create/rename/delete), described for the user. Non-empty: refuse the edit. */
    val unsupported: List<String> = emptyList(),
) {
    /**
     * True if any edited document is no longer at the version the edits were built for, or is no longer open
     * ([versionOf] returns null for a closed document, which must invalidate the edit rather than look current).
     */
    fun isStale(versionOf: (String) -> Int?): Boolean =
        versions.any { (uri, v) -> v != null && versionOf(uri) != v }
}

/** The document changed while a rename/format request was in flight; its edits must not be applied. */
class StaleEditException(message: String = "Document changed while the server was working") : Exception(message)
data class DocSymbol(val name: String, val kind: Int, val detail: String?, val range: LspRange, val selection: LspRange, val children: List<DocSymbol>) {
    val kindName: String get() = symbolKindName(kind)
}
data class SignatureParam(val label: String, val documentation: String?)
data class SignatureInfo(val label: String, val documentation: String?, val params: List<SignatureParam>)
data class SignatureHelp(val signatures: List<SignatureInfo>, val activeSignature: Int, val activeParameter: Int)

/** Popup rows ready to render: filtered by typed prefix, ranked, snippet markers removed. */
data class PopupItem(val label: String, val kindName: String, val detail: String?, val doc: String?, val replace: LspRange, val insert: String, val source: CompletionItem)

/**
 * Higher-level features over any [LspRpc]. All suspend functions run the request on a helper thread, never throw
 * (empty/null on error), and use [timeoutMs]. Positions are zero-based, UTF-16 columns.
 */
class LspFeatures(
    private val rpc: LspRpc,
    private val timeoutMs: Long = 5_000,
    /** Current document version (bridge.version). When set, rename/format results are discarded if the document moved on during the request. */
    private val versionOf: ((String) -> Int?)? = null,
) {

    private suspend fun call(method: String, params: Any?): Any? = suspendCoroutine { c ->
        Thread({ c.resume(try { rpc.request(method, params, timeoutMs) } catch (_: Throwable) { null }) }, "lsp-feature").also { it.isDaemon = true }.start()
    }

    private fun pos(uri: String, l: Int, c: Int) = mapOf("textDocument" to mapOf("uri" to uri), "position" to mapOf("line" to l, "character" to c))

    suspend fun definition(uri: String, line: Int, col: Int) = locations(call("textDocument/definition", pos(uri, line, col)))

    suspend fun references(uri: String, line: Int, col: Int, includeDeclaration: Boolean = true): List<LspLocation> =
        locations(call("textDocument/references", pos(uri, line, col) + mapOf("context" to mapOf("includeDeclaration" to includeDeclaration))))

    /** Null if the server refused/failed. Apply with [applyEdits] per uri. */
    suspend fun rename(uri: String, line: Int, col: Int, newName: String): WorkspaceEdit? {
        val before = versionOf?.invoke(uri)
        val we = parseWorkspaceEdit(call("textDocument/rename", pos(uri, line, col) + mapOf("newName" to newName))) ?: return null
        if (versionOf != null && (versionOf.invoke(uri) != before || we.isStale(versionOf))) return null
        return we
    }

    /** Outline tree (flat SymbolInformation results are returned as top-level nodes). */
    suspend fun documentSymbols(uri: String): List<DocSymbol> = parseSymbols(call("textDocument/documentSymbol", mapOf("textDocument" to mapOf("uri" to uri))))

    suspend fun signatureHelp(uri: String, line: Int, col: Int): SignatureHelp? = parseSignature(call("textDocument/signatureHelp", pos(uri, line, col)))

        /** Whole-document format edits (pylsp returns them only if black/autopep8/yapf/ruff plugin is installed; else empty). A server failure/timeout is Result.failure, kept apart from "no formatter" (empty list). */
    suspend fun formatChecked(uri: String, tabSize: Int = 4, insertSpaces: Boolean = true): Result<List<LspTextEdit>> = suspendCoroutine { c ->
        val before = versionOf?.invoke(uri)
        Thread({
            c.resume(runCatching {
                val e = edits(rpc.request("textDocument/formatting", mapOf("textDocument" to mapOf("uri" to uri), "options" to mapOf("tabSize" to tabSize, "insertSpaces" to insertSpaces)), timeoutMs))
                if (versionOf != null && versionOf.invoke(uri) != before) throw StaleEditException()
                e
            })
        }, "lsp-format").also { it.isDaemon = true }.start()
    }

    companion object {
        /**
         * Applies non-overlapping edits to [text]. Edits at the same position keep array order (LSP spec): inserts "A","B"
         * at 0:0 give "AB...". Applied last-to-first so earlier offsets stay valid.
         */
        fun applyEdits(text: String, edits: List<LspTextEdit>): String {
            var t = text
            val order = edits.withIndex().sortedWith(
                compareByDescending<IndexedValue<LspTextEdit>> { it.value.range.start.line }
                    .thenByDescending { it.value.range.start.character }
                    .thenByDescending { it.index })
            for ((_, e) in order) {
                t = LspClient.applyChange(t, TextChange(e.range.start.line, e.range.start.character, e.range.end.line, e.range.end.character, e.newText))
            }
            return t
        }

        /**
         * Builds the popup list. [lineText] is the current line, [line]/[col] the cursor. The typed prefix is the identifier
         * chars before the cursor. Items are filtered by prefix (case-insensitive subsequence), prefix matches first, then sortText/label.
         */
        fun popup(items: List<CompletionItem>, lineText: String, line: Int, col: Int, max: Int = 50): List<PopupItem> {
            var s = minOf(col, lineText.length)
            while (s > 0 && (lineText[s - 1].isLetterOrDigit() || lineText[s - 1] == '_')) s--
            val prefix = lineText.substring(s, minOf(col, lineText.length))
            val def = LspRange(LspPosition(line, s), LspPosition(line, minOf(col, lineText.length)))
            fun score(i: CompletionItem): Int {
                val f = i.filterText ?: i.label
                return when {
                    prefix.isEmpty() -> 2
                    f.startsWith(prefix) -> 0
                    f.startsWith(prefix, ignoreCase = true) -> 1
                    isSubseq(prefix, f) -> 3
                    else -> -1
                }
            }
            return items.map { it to score(it) }.filter { it.second >= 0 }
                .sortedWith(compareBy({ it.second }, { it.first.sortText ?: it.first.label }, { it.first.label }))
                .take(max)
                .map { (i, _) ->
                    val te = i.textEdit
                    val raw = te?.second ?: i.insertText
                    PopupItem(i.label, i.kindName, i.detail, i.documentation, te?.first ?: def, if (i.isSnippet) stripSnippet(raw) else raw, i)
                }
        }

        private fun isSubseq(p: String, s: String): Boolean {
            var j = 0
            for (c in s) if (j < p.length && c.equals(p[j], true)) j++
            return j == p.length
        }

        /** `foo(${1:a}, $2)$0` -> `foo(a, )`. Expands through [SnippetEngine] (placeholders, choices, escapes, variables). */
        fun stripSnippet(s: String): String = try { SnippetEngine.expand(s).text } catch (_: Throwable) { s }

        /** Rename safety: edits for files other than [uri] would land a partial rename; refuse and name them. */
        class RenamePlan(val current: List<LspTextEdit>?, val otherFiles: List<String>, val unsupported: List<String> = emptyList())
        fun renamePlan(we: WorkspaceEdit?, uri: String) =
            RenamePlan(we?.changes?.get(uri), we?.changes?.keys?.filter { it != uri }?.sorted() ?: emptyList(), we?.unsupported ?: emptyList())

        private fun pos(o: Any?): LspPosition? { val m = o as? Map<*, *> ?: return null; return LspPosition((m["line"] as? Number)?.toInt() ?: 0, (m["character"] as? Number)?.toInt() ?: 0) }
        private fun range(o: Any?): LspRange? { val m = o as? Map<*, *> ?: return null; return LspRange(pos(m["start"]) ?: return null, pos(m["end"]) ?: return null) }

        fun locations(res: Any?): List<LspLocation> {
            val list = when (res) { is List<*> -> res; is Map<*, *> -> listOf(res); else -> return emptyList() }
            return list.mapNotNull {
                val m = it as? Map<*, *> ?: return@mapNotNull null
                // Location or LocationLink
                val uri = (m["uri"] ?: m["targetUri"]) as? String ?: return@mapNotNull null
                LspLocation(uri, range(m["range"] ?: m["targetSelectionRange"] ?: m["targetRange"]) ?: return@mapNotNull null)
            }
        }

        fun edits(res: Any?): List<LspTextEdit> = (res as? List<*>)?.mapNotNull {
            val m = it as? Map<*, *> ?: return@mapNotNull null
            LspTextEdit(range(m["range"]) ?: return@mapNotNull null, m["newText"] as? String ?: return@mapNotNull null)
        } ?: emptyList()

        /** Prefers documentChanges over changes (spec); never merges them. Resource operations are listed in [WorkspaceEdit.unsupported]. */
        fun parseWorkspaceEdit(res: Any?): WorkspaceEdit? {
            val m = res as? Map<*, *> ?: return null
            val out = LinkedHashMap<String, List<LspTextEdit>>()
            val versions = LinkedHashMap<String, Int?>()
            val unsupported = ArrayList<String>()
            val dcs = m["documentChanges"] as? List<*>
            if (dcs != null) {
                dcs.forEach {
                    val dc = it as? Map<*, *> ?: return@forEach
                    val kind = dc["kind"] as? String
                    if (kind != null) {
                        unsupported.add(when (kind) {
                            "rename" -> "rename ${dc["oldUri"]} -> ${dc["newUri"]}"
                            else -> "$kind ${dc["uri"]}"
                        })
                        return@forEach
                    }
                    val td = dc["textDocument"] as? Map<*, *> ?: return@forEach
                    val uri = td["uri"] as? String ?: return@forEach
                    out[uri] = (out[uri] ?: emptyList()) + edits(dc["edits"])
                    versions[uri] = (td["version"] as? Number)?.toInt()
                }
            } else {
                (m["changes"] as? Map<*, *>)?.forEach { (k, v) -> out[k.toString()] = edits(v) }
            }
            return WorkspaceEdit(out, versions, unsupported)
        }

        fun parseSymbols(res: Any?): List<DocSymbol> = (res as? List<*>)?.mapNotNull { sym(it) } ?: emptyList()

        private fun sym(o: Any?): DocSymbol? {
            val m = o as? Map<*, *> ?: return null
            val name = m["name"] as? String ?: return null
            val kind = (m["kind"] as? Number)?.toInt() ?: 0
            val loc = m["location"] as? Map<*, *>
            val r = range(m["range"] ?: loc?.get("range")) ?: return null
            return DocSymbol(name, kind, m["detail"] as? String, r, range(m["selectionRange"]) ?: r,
                (m["children"] as? List<*>)?.mapNotNull { sym(it) } ?: emptyList())
        }

        private fun doc(o: Any?): String? = when (o) { is String -> o; is Map<*, *> -> o["value"] as? String; else -> null }

        fun parseSignature(res: Any?): SignatureHelp? {
            val m = res as? Map<*, *> ?: return null
            val sigs = (m["signatures"] as? List<*>)?.mapNotNull {
                val s = it as? Map<*, *> ?: return@mapNotNull null
                val label = s["label"] as? String ?: return@mapNotNull null
                val params = (s["parameters"] as? List<*>)?.mapNotNull { p ->
                    val pm = p as? Map<*, *> ?: return@mapNotNull null
                    val pl = when (val l = pm["label"]) {
                        is String -> l
                        is List<*> -> {
                            if (l.size != 2) return@mapNotNull null
                            val a = (l[0] as? Number)?.toInt() ?: return@mapNotNull null
                            val b = (l[1] as? Number)?.toInt() ?: return@mapNotNull null
                            // Offsets come from the server; a buggy one must not crash the popup.
                            if (a < 0 || b > label.length || a > b) return@mapNotNull null
                            label.substring(a, b)
                        }
                        else -> return@mapNotNull null
                    }
                    SignatureParam(pl, doc(pm["documentation"]))
                } ?: emptyList()
                SignatureInfo(label, doc(s["documentation"]), params)
            } ?: return null
            if (sigs.isEmpty()) return null
            return SignatureHelp(sigs, (m["activeSignature"] as? Number)?.toInt() ?: 0, (m["activeParameter"] as? Number)?.toInt() ?: 0)
        }
    }
}

private val symbolNames = listOf("", "File", "Module", "Namespace", "Package", "Class", "Method", "Property", "Field", "Constructor", "Enum",
    "Interface", "Function", "Variable", "Constant", "String", "Number", "Boolean", "Array", "Object", "Key", "Null", "EnumMember", "Struct",
    "Event", "Operator", "TypeParameter")

/** LSP SymbolKind number -> name. */
fun symbolKindName(kind: Int): String = symbolNames.getOrElse(kind) { "Unknown" }
