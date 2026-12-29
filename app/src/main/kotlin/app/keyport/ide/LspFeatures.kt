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
data class WorkspaceEdit(val changes: Map<String, List<LspTextEdit>>)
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
/**
 * One fix the server offered: the words the user reads and the edit that carries it.
 *
 * TOP LEVEL, NOT IN THE COMPANION. A class declared inside a companion is not reachable as `LspFeatures.KpAction` from
 * another file - measured on the compiler, not assumed: `class Nested` in a public companion does not resolve through the
 * outer name, while a function declared beside it does. The call site names this type directly, so it lives at file scope
 * where both the class and the Activity can see it.
 */
class KpAction(val title: String, val edit: WorkspaceEdit)

class LspFeatures(private val rpc: LspRpc, private val timeoutMs: Long = 5_000) {

    // THE DEADLINE IS PER REQUEST, NOT PER CONNECTION: rpc.request hands the timeout to this request's own pending entry
    // and LspClient waits latch.await(timeoutMs + 500) before it gives up, so a slow server cannot hold a caller past the
    // deadline it named. A caller that can draw without the answer says so by passing a shorter one.
    private suspend fun call(method: String, params: Any?, ms: Long = timeoutMs): Any? = suspendCoroutine { c ->
        Thread({
            val answer = try { rpc.request(method, params, ms) } catch (e: Throwable) {
                // A THROW IS ONE OF THREE OUTCOMES, NOT TWO. This catch turned a timeout, a transport failure and a
                // server that never answered into the same null as an honest empty answer, so "rename is not supported
                // here" and "there is nothing to rename" reached the user as the same nothing. The throw is named; the
                // return is unchanged.
                android.util.Log.w("KeyPortLsp", "$method failed: " + e.javaClass.simpleName + " " + (e.message?.take(120) ?: ""))
                null
            }
            // AND A REFUSAL IS A WELL-FORMED ANSWER. A JSON-RPC error is a Map with "error" and no result, which every
            // caller below reads as "nothing found" - the fold that made an unsupported request look like an empty one.
            (answer as? Map<*, *>)?.get("error")?.let { err ->
                val code = (err as? Map<*, *>)?.get("code")
                val msg = ((err as? Map<*, *>)?.get("message") as? String)?.take(120) ?: err.toString().take(120)
                android.util.Log.w("KeyPortLsp", "$method refused by server: code=$code message=$msg")
            }
            c.resume(answer)
        }, "lsp-feature").also { it.isDaemon = true }.start()
    }

    private fun pos(uri: String, l: Int, c: Int) = mapOf("textDocument" to mapOf("uri" to uri), "position" to mapOf("line" to l, "character" to c))

    suspend fun definition(uri: String, line: Int, col: Int) = locations(call("textDocument/definition", pos(uri, line, col)))

    /**
     * textDocument/definition under a deadline the caller chooses, for a command that can draw its answer without it.
     *
     * Find References draws the sites the server returned; the definition only decides which of them is drawn first. So it
     * asks with a deadline short enough that a stalled server costs a reorder and not a list: a timeout comes back as no
     * locations (call() turns the throw into null), and the caller degrades to file, line and column and says so.
     */
    suspend fun definitionWithin(uri: String, line: Int, col: Int, ms: Long) =
        locations(call("textDocument/definition", pos(uri, line, col), ms))

    /**
     * textDocument/typeDefinition: the type of the expression at the position, as a location. Measured on the server the
     * APK installs (python-lsp-server 1.15.0, jedi 0.19.2): with 'g = Greeter()' the position on g answers the class
     * Greeter's own range in the same file, 'm = make()' answers Greeter too because jedi follows the call's return, a
     * blank line and a comment answer nothing at all, and a position on an int literal answers the typeshed stub of
     * builtins. The app never asked, so the class of an instance was reachable only through Find References and then
     * reading the file.
     */
    suspend fun typeDefinition(uri: String, line: Int, col: Int) = locations(call("textDocument/typeDefinition", pos(uri, line, col)))

    suspend fun references(uri: String, line: Int, col: Int, includeDeclaration: Boolean = true): List<LspLocation> =
        locations(call("textDocument/references", pos(uri, line, col) + mapOf("context" to mapOf("includeDeclaration" to includeDeclaration))))

    /** Null if the server refused/failed. Apply with [applyEdits] per uri. */
    suspend fun rename(uri: String, line: Int, col: Int, newName: String): WorkspaceEdit? =
        parseWorkspaceEdit(call("textDocument/rename", pos(uri, line, col) + mapOf("newName" to newName)))

    /**
     * textDocument/codeAction: the fixes the server offers for the problems on the caret's line. [diagnostics] is what the
     * app is showing there, so the server is asked about the problems on screen rather than about a list of its own.
     *
     * Only actions that carry an edit are returned. A CodeAction may instead carry a command, which this app cannot
     * execute (there is no workspace/executeCommand), and a row of titles where choosing one does nothing would be a list
     * of promises the app cannot keep.
     */
    suspend fun codeActions(uri: String, line: Int, col: Int, diagnostics: List<Map<String, Any?>>): List<KpAction> {
        val range = mapOf("start" to mapOf("line" to line, "character" to 0),
                          "end" to mapOf("line" to line, "character" to col))
        val params = mapOf("textDocument" to mapOf("uri" to uri), "range" to range,
                           "context" to mapOf("diagnostics" to diagnostics))
        val res = call("textDocument/codeAction", params) as? List<*> ?: return emptyList()
        return res.mapNotNull { item ->
            val m = item as? Map<*, *> ?: return@mapNotNull null
            val title = m["title"] as? String ?: return@mapNotNull null
            val edit = parseWorkspaceEdit(m["edit"]) ?: return@mapNotNull null
            KpAction(title, edit)
        }
    }

    /** One problem as the request's context: the fields the server states, and nothing invented. */
    fun diagnosticMap(d: Diagnostic): Map<String, Any?> = mapOf(
        "range" to mapOf(
            "start" to mapOf("line" to d.range.start.line, "character" to d.range.start.character),
            "end" to mapOf("line" to d.range.end.line, "character" to d.range.end.character)),
        "severity" to d.severity,
        "message" to d.message,
        "source" to d.source,
        "code" to d.code)

    /** Outline tree (flat SymbolInformation results are returned as top-level nodes). */
    suspend fun documentSymbols(uri: String): List<DocSymbol> = parseSymbols(call("textDocument/documentSymbol", mapOf("textDocument" to mapOf("uri" to uri))))

    /**
     * The other occurrences of the identifier at [line]/[col] in the same document, as the server reports them.
     *
     * pylsp answers this one (documentHighlightProvider: true, measured on python-lsp-server 1.15.0 with the jedi
     * backend the APK installs) and the app never asked: the only way to see where else a name is used was Shift+F12,
     * which opens a list and moves the caret away. An empty list is a name the server had nothing to say about, which
     * is also what a server that does not implement it returns - so the caller treats empty as "no highlight".
     */
    suspend fun documentHighlights(uri: String, line: Int, col: Int): List<LspRange> {
        val res = call("textDocument/documentHighlight", pos(uri, line, col)) as? List<*> ?: return emptyList()
        return res.mapNotNull { range((it as? Map<*, *>)?.get("range")) }
    }

    suspend fun signatureHelp(uri: String, line: Int, col: Int): SignatureHelp? = parseSignature(call("textDocument/signatureHelp", pos(uri, line, col)))

        /** Whole-document format edits (pylsp returns them only if a formatter plugin is installed; autopep8 is the one in the APK, and PYTHON_LSP_OPTIONS in MainActivity is what it is told - ignore list, not select). A server failure/timeout is Result.failure, kept apart from "no formatter" (empty list). */
    suspend fun formatChecked(uri: String, tabSize: Int = 4, insertSpaces: Boolean = true): Result<List<LspTextEdit>> = suspendCoroutine { c ->
        Thread({
            c.resume(runCatching {
                edits(rpc.request("textDocument/formatting", mapOf("textDocument" to mapOf("uri" to uri), "options" to mapOf("tabSize" to tabSize, "insertSpaces" to insertSpaces)), timeoutMs))
            })
        }, "lsp-format").also { it.isDaemon = true }.start()
    }

    companion object {
        /** Applies non-overlapping edits (any order) to [text]. */
        fun applyEdits(text: String, edits: List<LspTextEdit>): String {
            var t = text
            for (e in edits.sortedWith(compareByDescending<LspTextEdit> { it.range.start.line }.thenByDescending { it.range.start.character })) {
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
            val def = LspRange(LspPosition(line, s), LspPosition(line, col))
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

        /** `foo(${1:a}, $2)$0` -> `foo(a, )`. Placeholders nest, so strip until the string stops changing (innermost out). */
        fun stripSnippet(s: String): String {
            // THE CLOSING BRACE IS ESCAPED, AND THAT IS NOT COSMETIC. A `}` that closes no quantifier is a literal on
            // OpenJDK and a syntax error on Android's ICU-backed java.util.regex, so these two patterns compiled, and would
            // have tested green on the host, and threw at plan time on the device - the same defect that took the whole
            // snippet path down in SnippetEngine. The escaped form means the same thing to both engines.
            val ph = Regex("\\$\\{\\d+:([^}]*)\\}")
            val ch = Regex("\\$\\{\\d+\\|([^,}|]*)[^}]*\\}")
            var t = s
            while (true) {
                val u = t.replace(ph, "$1").replace(ch, "$1")
                if (u == t) break
                t = u
            }
            return t.replace(Regex("\\$\\d+"), "").replace("\\$", "$")
        }

        /** Rename safety: edits for files other than [uri] would land a partial rename; refuse and name them. */
        class RenamePlan(val current: List<LspTextEdit>?, val otherFiles: List<String>)

        /**
         * The text a rename produces: every edit the plan carries for [uri], applied, or null when the plan
         * carries none for it. Every edit is applied and never part of the list: a plan that carried several edits
         * half-applied would leave the old name at some call sites. The decision lives here rather than in the
         * Activity so a unit test can see it: a truncated plan has to produce a different text.
         *
         * What this path does not decide, measured rather than assumed: pylsp answers textDocument/rename with ONE
         * TextEdit whose range is the whole document - 2026-12-07, python-lsp-server 1.15.0, three occurrences of the
         * name in one file, one edit back with the fully renamed text - so a plan for one file arrives as a single
         * edit and there is no "part of the list" for this server to leave behind. The control that assumed three
         * edits and applied one of them was identity for that reason and was deleted; a mutation has to change what
         * the row can see.
         */
        fun applyRename(text: String, we: WorkspaceEdit?, uri: String): String? {
            val edits = renamePlan(we, uri).current ?: return null
            if (edits.isEmpty()) return null
            return applyEdits(text, edits)
        }

        /** The text a format produces, or null when the server sent nothing to apply (nothing to format). */
        fun applyFormat(text: String, edits: List<LspTextEdit>?): String? =
            if (edits.isNullOrEmpty()) null else applyEdits(text, edits)

        fun renamePlan(we: WorkspaceEdit?, uri: String) =
            RenamePlan(we?.changes?.get(uri), we?.changes?.keys?.filter { it != uri }?.sorted() ?: emptyList())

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

        fun parseWorkspaceEdit(res: Any?): WorkspaceEdit? {
            val m = res as? Map<*, *> ?: return null
            val out = LinkedHashMap<String, List<LspTextEdit>>()
            (m["changes"] as? Map<*, *>)?.forEach { (k, v) -> out[k.toString()] = edits(v) }
            (m["documentChanges"] as? List<*>)?.forEach {
                val dc = it as? Map<*, *> ?: return@forEach
                val uri = (dc["textDocument"] as? Map<*, *>)?.get("uri") as? String ?: return@forEach
                out[uri] = (out[uri] ?: emptyList()) + edits(dc["edits"])
            }
            return WorkspaceEdit(out)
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

/**
 * HOW A FILE AN ANSWER POINTS AT IS NAMED: the shortest trailing part of its path that no other uri in the same answer
 * shares.
 *
 * THE BASENAME IS NOT A NAME. A project with two app.py files - or two util.py, or a dozen __init__.py, which is the
 * ordinary shape of a Python package tree - had both the log line and the sentence on screen say "app.py", and the two
 * answers were indistinguishable. The full path is the other extreme: "/sdcard/Documents/kpproj/pkg/app.py" in a status
 * line is mostly the part the reader already knows.
 *
 * The answer's own locations are the population, so the rule cannot depend on a project index or on the open document:
 * a name is unique within the thing being described, which is what makes the two rows comparable. When nothing shorter
 * is unique - the same uri twice, which a server does send - the whole path is returned rather than a lie about which
 * one it is.
 */
fun refLabel(uri: String, uris: Collection<String>): String {
    // THE SCHEME IS NOT PART OF THE PATH. "file:" is a segment once the uri is split, and a name built from it reads
    // "file:/sdcard/..." - so a segment ending in a colon is dropped with the empty ones.
    val own = uri.split('/').filter { it.isNotEmpty() && !it.endsWith(":") }
    // THE POPULATION IS DISTINCT FILES, NOT LOCATIONS. A server answers a definition with the same uri twice when it
    // points at two positions in one file, and counting those as two made a unique name look shared - so the ordinary
    // "builtins.pyi at two positions" answer would have been named by its whole path.
    val all = uris.distinct().map { u -> u.split('/').filter { s -> s.isNotEmpty() && !s.endsWith(":") } }
    var n = 1
    while (n < own.size) {
        val tail = own.takeLast(n)
        if (all.count { it.takeLast(n) == tail } == 1) break
        n++
    }
    return own.takeLast(n).joinToString("/")
}
