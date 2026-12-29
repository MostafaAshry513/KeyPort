package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.coroutines.suspendCoroutine

// ---------------------------------------------------------------- result types

/** Zero-based position. [character] counts UTF-16 code units (same as Kotlin String indices and LSP default). */
data class LspPosition(val line: Int, val character: Int)

data class LspRange(val start: LspPosition, val end: LspPosition)

/** One edit of a document. Range is the replaced region (start == end for pure insert); [text] replaces it. */
data class TextChange(val startLine: Int, val startCol: Int, val endLine: Int, val endCol: Int, val text: String)

data class CompletionItem(
    val label: String,
    /** LSP CompletionItemKind number (1 Text, 2 Method, 3 Function, 4 Constructor, 5 Field, 6 Variable, 7 Class, ...). */
    val kind: Int,
    val detail: String?,
    /** Plain or markdown documentation text. */
    val documentation: String?,
    /** What to insert if [textEdit] is null (falls back to [label]). */
    val insertText: String,
    /** True if insertText uses snippet syntax ($1, ${1:x}); strip or expand it before inserting. */
    val isSnippet: Boolean,
    /** Preferred edit: replace [LspRange] with newText. Null means insert at the cursor/word start. */
    val textEdit: Pair<LspRange, String>?,
    /** InsertReplaceEdit only: end column of the replace range (the identifier tail), same line as the edit. */
    val replaceEndCol: Int? = null,
    val sortText: String?,
    val filterText: String?,
) {
    val kindName: String get() = LspKinds.completion(kind)
}

data class Hover(
    /** Hover text (markdown or plain, as sent by the server). */
    val text: String,
    val range: LspRange?,
    /**
     * WHAT SHAPE THE SERVER ANSWERED IN, because "nothing to say" has more than one shape and only one of them is a
     * null. Measured on pylsp 1.15.0: a position with no symbol answers {"contents": ""} - an empty string, not null -
     * and a BLANK line answers a real docstring belonging to a symbol that is not under the caret. A client that tests
     * only for null therefore has no way to tell those apart, and this field is what lets the log say which one it got:
     * "markdown" or "plaintext" for a MarkupContent, "string" for a bare string, "list" for the marked-string array,
     * "empty" for contents that were present and blank, "none" for contents that were absent.
     */
    val shape: String,
)

data class Diagnostic(
    val range: LspRange,
    /** 1 Error, 2 Warning, 3 Information, 4 Hint (0 if the server omitted it). */
    val severity: Int,
    val message: String,
    val source: String?,
    val code: String?,
)

object LspKinds {
    private val names = listOf(
        "", "Text", "Method", "Function", "Constructor", "Field", "Variable", "Class", "Interface", "Module",
        "Property", "Unit", "Value", "Enum", "Keyword", "Snippet", "Color", "File", "Reference", "Folder",
        "EnumMember", "Constant", "Struct", "Event", "Operator", "TypeParameter",
    )
    fun completion(kind: Int): String = names.getOrElse(kind) { "Text" }
}

class LspException(message: String, val code: Int = 0) : Exception(message)

// ---------------------------------------------------------------- framing

/** Content-Length framing of JSON-RPC messages (LSP base protocol). */
object LspFraming {
    fun write(out: java.io.OutputStream, json: String) {
        val body = json.toByteArray(Charsets.UTF_8)
        synchronized(out) {
            out.write("Content-Length: ${body.size}\r\n\r\n".toByteArray(Charsets.US_ASCII))
            out.write(body)
            out.flush()
        }
    }

    /** Reads one message body, or null on EOF. */
    fun read(input: InputStream): String? {
        var length = -1
        while (true) {
            val line = readLine(input) ?: return null
            if (line.isEmpty()) break
            val idx = line.indexOf(':')
            if (idx > 0 && line.substring(0, idx).trim().equals("Content-Length", true)) {
                length = line.substring(idx + 1).trim().toIntOrNull() ?: -1
            }
        }
        if (length < 0 || length > 32 * 1024 * 1024) return null
        val buf = ByteArray(length)
        var got = 0
        while (got < length) {
            val n = input.read(buf, got, length - got)
            if (n < 0) return null
            got += n
        }
        return String(buf, Charsets.UTF_8)
    }

    private fun readLine(input: InputStream): String? {
        val b = ByteArrayOutputStream()
        while (true) {
            val c = input.read()
            if (c < 0) return if (b.size() == 0) null else b.toString("US-ASCII")
            if (c == '\n'.code) return b.toString("US-ASCII").trimEnd('\r')
            b.write(c)
        }
    }
}

// ---------------------------------------------------------------- client

/**
 * Minimal but real LSP client (JSON-RPC 2.0, Content-Length framing).
 *
 * Threading: [start] and [stop] block, call them off the main thread. didOpen/didChange/didClose are
 * non-blocking (write to the socket; call from any thread, they are serialized). [completion] and [hover]
 * are suspend functions that never block the caller's thread; they return an empty/null result on server
 * errors or timeouts instead of throwing.
 * Diagnostics arrive on the reader thread through [onDiagnostics]; switch to the UI thread yourself.
 *
 * Typical use:
 * ```
 * val lsp = LspClient(LspServers.localSocketServer { port -> pylsp.serve(port) }, rootUri = "file:///data/.../proj")
 * lsp.onDiagnostics = { uri, list, version -> ... }
 * Thread { if (lsp.start()) lsp.didOpen(uri, "python", 1, text) }.start()
 * // on each edit:  lsp.didChange(uri, version, listOf(TextChange(l0, c0, l1, c1, "x")))
 * // on completion: val items = lsp.completion(uri, line, col)
 * ```
 *
 * WHAT THIS CLIENT DOES NOT ASK FOR, AND WHY. A comparison of the protocol against this file will find these three
 * absent; each is a decision, and a decision recorded only in somebody's notes is indistinguishable from an oversight
 * to the next person who reads the protocol and starts filling gaps.
 *
 * codeLens: REFUSED. Both halves already exist as commands with keys - a reference count is the references list - and
 * the cost is a line of screen per one-tap action that already has a key, on a 6-inch display.
 *
 * documentLink: REFUSED, and it would fight the editor. A tap inside text places the caret, so a document link makes
 * one gesture mean two things with no way to know which until it happens.
 *
 * semanticTokens: NOT NOW, and the only one of the three that could matter later. Server tokens are more accurate than
 * a grammar, but it is a full token stream decoded on every edit, on the typing path. THE CONDITION TO REVISIT IS A
 * DEVICE MEASUREMENT showing that highlighting is what makes typing feel slow - not a general sense that accuracy is
 * good. Until that number exists this is a preference, and it stays out.
 *
 * @param transportFactory creates the connection to the server; called once by [start]
 *        (see [LspServers.socket], [LspServers.process], [LspServers.localSocketServer]).
 * @param rootUri workspace root as a file:// URI (null if none).
 * @param requestTimeoutMs per-request timeout for completion/hover.
 */
class LspClient(
    private val transportFactory: () -> LspTransport,
    private val rootUri: String? = null,
    private val clientName: String = "KeyPort",
    private val requestTimeoutMs: Long = 5_000,
    private val initializationOptions: Map<String, Any?>? = null,
) {
    /** Called on the reader thread whenever the server publishes diagnostics for [uri] (list may be empty = cleared). */
    @Volatile var onDiagnostics: ((uri: String, diagnostics: List<Diagnostic>, version: Int?) -> Unit)? = null

    /** Called (reader thread) when the connection to the server ends unexpectedly. */
    @Volatile var onDisconnected: (() -> Unit)? = null

    /** Why the last start() failed (the server's own message when it refused to initialize), for the user-facing toast. */
    @Volatile var lastError: String? = null

    /** True between a successful [start] and [stop]/disconnect. */
    @Volatile var isRunning: Boolean = false
        private set

    /** Raw server capabilities from the initialize response (empty until started). */
    @Volatile var serverCapabilities: Map<String, Any?> = emptyMap()
        private set

    private class DocState(var version: Int, var text: String, val languageId: String)

    private val docs = ConcurrentHashMap<String, DocState>()
    private val diagnostics = ConcurrentHashMap<String, List<Diagnostic>>()
    private val pending = ConcurrentHashMap<Int, (Result<Any?>) -> Unit>()
    private val nextId = AtomicInteger(1)
    private val timer: ScheduledExecutorService by lazy {
        Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "lsp-timeout").also { it.isDaemon = true } }
    }
    @Volatile private var transport: LspTransport? = null
    @Volatile private var syncKind = 2 // 0 none, 1 full, 2 incremental

    /** Latest diagnostics received for [uri] (empty if none). */
    fun diagnosticsFor(uri: String): List<Diagnostic> = diagnostics[uri] ?: emptyList()

    /** Connects, runs initialize/initialized. Blocking. Returns false if the server could not be reached or rejected init. */
    @Synchronized
    fun start(): Boolean {
        if (isRunning) return true
        return try {
            val t = transportFactory()
            transport = t
            Thread({ readLoop(t) }, "lsp-reader").also { it.isDaemon = true }.start()
            val res = requestBlocking(
                "initialize",
                (mapOf(
                    "processId" to null,
                    "clientInfo" to mapOf("name" to clientName),
                    "rootUri" to rootUri,
                    "workspaceFolders" to (rootUri?.let { listOf(mapOf("uri" to it, "name" to "workspace")) }),
                    "capabilities" to mapOf(
                        "general" to mapOf("positionEncodings" to listOf("utf-16")),
                        "textDocument" to mapOf(
                            "synchronization" to mapOf("didSave" to false, "willSave" to false),
                            "completion" to mapOf(
                                "completionItem" to mapOf(
                                    "snippetSupport" to false,
                                    "insertReplaceSupport" to true,
                                    "documentationFormat" to listOf("markdown", "plaintext"),
                                ),
                            ),
                            "hover" to mapOf("contentFormat" to listOf("markdown", "plaintext")),
                            "publishDiagnostics" to mapOf("relatedInformation" to false),
                        ),
                    ),
                ) + (initializationOptions?.let { mapOf("initializationOptions" to it) } ?: emptyMap())),
                15_000,
            )
            @Suppress("UNCHECKED_CAST")
            serverCapabilities = ((res as? Map<String, Any?>)?.get("capabilities") as? Map<String, Any?>) ?: emptyMap()
            syncKind = when (val s = serverCapabilities["textDocumentSync"]) {
                is Number -> s.toInt()
                is Map<*, *> -> (s["change"] as? Number)?.toInt() ?: 1
                else -> 1
            }
            notify("initialized", emptyMap<String, Any?>())
            isRunning = true
            true
        } catch (e: Throwable) {
            lastError = e.message
            closeTransport()
            false
        }
    }

    /** Sends shutdown/exit and closes the connection. Blocking but bounded (~2 s). */
    /**
     * True once stop() has been asked for. A disconnect that follows is a teardown the app asked for, not a server that
     * fell over: the reader thread can see EOF on a transport this call is closing, and a caller that hears
     * onDisconnected then would report a server going away at the moment it was being shut down on purpose.
     */
    @Volatile var stopping = false
        private set

    @Synchronized
    fun stop() {
        if (transport == null) return
        stopping = true
        try {
            if (isRunning) {
                try { requestBlocking("shutdown", null, 2_000) } catch (_: Throwable) {}
                try { notify("exit", null) } catch (_: Throwable) {}
            }
        } finally {
            isRunning = false
            closeTransport()
            docs.clear(); diagnostics.clear()
        }
    }

    /** Announces an opened document. [version] must increase with each change. */
    fun didOpen(uri: String, languageId: String, version: Int, text: String) {
        docs[uri] = DocState(version, text, languageId)
        notify(
            "textDocument/didOpen",
            mapOf("textDocument" to mapOf("uri" to uri, "languageId" to languageId, "version" to version, "text" to text)),
        )
    }

    /**
     * Incremental edit. [changes] are applied in order, each against the document as left by the previous one
     * (LSP semantics; Sora's per-edit callbacks map directly). The client mirrors the text, so if the server
     * only supports full sync it automatically sends the full text instead.
     */
    fun didChange(uri: String, version: Int, changes: List<TextChange>) {
        val d = docs[uri] ?: return
        d.version = version
        if (syncKind == 0) return
        // The text mirror is only needed to send the whole document (full sync). With incremental sync, rebuilding it on
        // every keystroke would copy the whole file (twice) per edit: skip it, it is replaced by didChangeFull when needed.
        var t = d.text
        if (syncKind != 2) { for (c in changes) t = applyChange(t, c); d.text = t }
        val payload: List<Map<String, Any?>> = if (syncKind == 2) {
            changes.map {
                mapOf(
                    "range" to mapOf(
                        "start" to mapOf("line" to it.startLine, "character" to it.startCol),
                        "end" to mapOf("line" to it.endLine, "character" to it.endCol),
                    ),
                    "text" to it.text,
                )
            }
        } else listOf(mapOf("text" to t))
        notify(
            "textDocument/didChange",
            mapOf("textDocument" to mapOf("uri" to uri, "version" to version), "contentChanges" to payload),
        )
    }

    /** Replaces the whole document (use after reload from disk or when incremental tracking is lost). */
    fun didChangeFull(uri: String, version: Int, text: String) {
        val d = docs[uri] ?: return
        d.text = text; d.version = version
        if (syncKind == 0) return
        notify(
            "textDocument/didChange",
            mapOf("textDocument" to mapOf("uri" to uri, "version" to version), "contentChanges" to listOf(mapOf("text" to text))),
        )
    }

    /** True when the server holds this uri: it was sent and not closed. The answer to "did it ever see this document". */
    fun isOpen(uri: String): Boolean = docs.containsKey(uri)

    fun didClose(uri: String) {
        if (docs.remove(uri) == null) return
        diagnostics.remove(uri)
        notify("textDocument/didClose", mapOf("textDocument" to mapOf("uri" to uri)))
    }

    /** Completion at zero-based [line]/[col]. Empty list on error/timeout/not running. */
    suspend fun completion(uri: String, line: Int, col: Int): List<CompletionItem> {
        if (!isRunning) return emptyList()
        val res = try { requestSuspend("textDocument/completion", positionParams(uri, line, col)) } catch (_: Throwable) { return emptyList() }
        return parseCompletion(res)
    }

    /** Hover text at [line]/[col], or null. */
    suspend fun hover(uri: String, line: Int, col: Int): Hover? {
        if (!isRunning) return null
        val res = try { requestSuspend("textDocument/hover", positionParams(uri, line, col)) } catch (_: Throwable) { return null }
        return parseHover(res)
    }

    /** Blocking variant of [completion] for non-coroutine callers (do not call on the main thread). */
    fun completionBlocking(uri: String, line: Int, col: Int): List<CompletionItem> {
        if (!isRunning) return emptyList()
        return try { parseCompletion(requestBlocking("textDocument/completion", positionParams(uri, line, col), requestTimeoutMs)) } catch (e: Throwable) { android.util.Log.w("KeyPortLsp", "completion failed at $line:$col: ${e.javaClass.simpleName} ${e.message?.take(120)}"); emptyList() }
    }

    // ------------------------------------------------------------ internals

    private fun positionParams(uri: String, line: Int, col: Int) = mapOf(
        "textDocument" to mapOf("uri" to uri),
        "position" to mapOf("line" to line, "character" to col),
    )

    private fun send(map: Map<String, Any?>) {
        val t = transport ?: throw LspException("Not connected")
        LspFraming.write(t.output, LspJson.write(map))
    }

    private fun notify(method: String, params: Any?) {
        try {
            send(mapOf("jsonrpc" to "2.0", "method" to method, "params" to params))
        } catch (e: Exception) {
            if (method != "exit") handleDisconnect()
        }
    }

    private fun sendRequest(method: String, params: Any?, timeoutMs: Long, cb: (Result<Any?>) -> Unit) {
        val id = nextId.getAndIncrement()
        val done = java.util.concurrent.atomic.AtomicBoolean(false)
        val once: (Result<Any?>) -> Unit = { r -> if (done.compareAndSet(false, true)) { pending.remove(id); cb(r) } }
        pending[id] = once
        try {
            timer.schedule({ once(Result.failure(LspException("Timeout: $method"))) }, timeoutMs, TimeUnit.MILLISECONDS)
            send(mapOf("jsonrpc" to "2.0", "id" to id, "method" to method, "params" to params))
        } catch (e: Throwable) {
            once(Result.failure(e))
        }
    }

    private suspend fun requestSuspend(method: String, params: Any?): Any? = suspendCoroutine { cont ->
        sendRequest(method, params, requestTimeoutMs) { r -> r.fold({ cont.resume(it) }, { cont.resumeWithException(it) }) }
    }

    internal fun requestBlockingInternal(method: String, params: Any?, timeoutMs: Long): Any? = requestBlocking(method, params, timeoutMs)

    private fun requestBlocking(method: String, params: Any?, timeoutMs: Long): Any? {
        val latch = java.util.concurrent.CountDownLatch(1)
        var result: Result<Any?> = Result.failure(LspException("Timeout: $method"))
        sendRequest(method, params, timeoutMs) { result = it; latch.countDown() }
        latch.await(timeoutMs + 500, TimeUnit.MILLISECONDS)
        return result.getOrThrow()
    }

    private fun readLoop(t: LspTransport) {
        try {
            while (true) {
                val body = LspFraming.read(t.input) ?: break
                try { dispatch(body) } catch (_: Exception) { /* ignore malformed message */ }
            }
        } catch (_: Exception) {
        }
        if (transport === t) handleDisconnect()
    }

    private fun handleDisconnect() {
        val wasRunning = isRunning
        isRunning = false
        closeTransport()
        val err = LspException("Disconnected")
        pending.values.toList().forEach { it(Result.failure(err)) }
        if (wasRunning && !stopping) onDisconnected?.invoke()
    }

    private fun closeTransport() {
        val t = transport
        transport = null
        try { t?.close() } catch (_: Exception) {}
    }

    @Suppress("UNCHECKED_CAST")
    private fun dispatch(body: String) {
        val msg = LspJson.parse(body) as? Map<String, Any?> ?: return
        val method = msg["method"] as? String
        val id = msg["id"]
        if (method == null) {
            // response
            val cb = pending[(id as? Number)?.toInt()] ?: return
            val err = msg["error"] as? Map<String, Any?>
            if (err != null) cb(Result.failure(LspException(err["message"]?.toString() ?: "LSP error", (err["code"] as? Number)?.toInt() ?: 0)))
            else cb(Result.success(msg["result"]))
            return
        }
        if (id != null) {
            // server -> client request: answer politely (null result; empty list for workspace/configuration)
            val result: Any? = if (method == "workspace/configuration") {
                val items = ((msg["params"] as? Map<String, Any?>)?.get("items") as? List<*>) ?: emptyList<Any?>()
                items.map { null }
            } else null
            try { send(mapOf("jsonrpc" to "2.0", "id" to id, "result" to result)) } catch (_: Exception) {}
            return
        }
        if (method == "textDocument/publishDiagnostics") {
            val p = msg["params"] as? Map<String, Any?> ?: return
            val uri = p["uri"] as? String ?: return
            val raw = p["diagnostics"] as? List<*>
            val list = raw?.mapNotNull { parseDiagnostic(it) } ?: emptyList()
            // A PUSH THAT LOSES MARKS LOOKS LIKE A FILE WITH FEWER PROBLEMS. parseDiagnostic drops a diagnostic it cannot
            // read, and mapNotNull hides it, so a push carrying five problems of which two do not parse left three marks
            // with nothing said - the same partial-list shape as completion, on the marks the user trusts to know what
            // is wrong. Counted for the push rather than per diagnostic.
            if (raw != null && list.size != raw.size) {
                android.util.Log.i("KeyPortLsp", "diagnostics partial: kept=${list.size} of ${raw.size} uri=$uri")
            }
            // THE VERSION THE SERVER SAYS IT ANSWERED ABOUT, passed through rather than dropped: it is the only way a
            // caller can tell a list about the current buffer from a list about the one before it.
            val version = (p["version"] as? Number)?.toInt()
            diagnostics[uri] = list
            onDiagnostics?.invoke(uri, list, version)
        }
    }

    companion object {
        /** Applies one [TextChange] to [text] (UTF-16 columns, '\n' line breaks). Positions past the end are clamped. */
        fun applyChange(text: String, c: TextChange): String {
            val s = offsetOf(text, c.startLine, c.startCol)
            val e = maxOf(s, offsetOf(text, c.endLine, c.endCol))
            return text.substring(0, s) + c.text + text.substring(e)
        }

        private fun offsetOf(text: String, line: Int, col: Int): Int {
            var off = 0
            var l = 0
            while (l < line) {
                val nl = text.indexOf('\n', off)
                if (nl < 0) return text.length
                off = nl + 1; l++
            }
            val lineEnd = text.indexOf('\n', off).let { if (it < 0) text.length else it }
            return minOf(off + maxOf(col, 0), lineEnd)
        }

        private fun pos(o: Any?): LspPosition? {
            val m = o as? Map<*, *> ?: return null
            return LspPosition((m["line"] as? Number)?.toInt() ?: 0, (m["character"] as? Number)?.toInt() ?: 0)
        }

        private fun range(o: Any?): LspRange? {
            val m = o as? Map<*, *> ?: return null
            return LspRange(pos(m["start"]) ?: return null, pos(m["end"]) ?: return null)
        }

        private fun docText(o: Any?): String? = when (o) {
            is String -> o
            is Map<*, *> -> o["value"] as? String
            else -> null
        }

        fun parseDiagnostic(o: Any?): Diagnostic? {
            val m = o as? Map<*, *> ?: return null
            return Diagnostic(
                range(m["range"]) ?: return null,
                (m["severity"] as? Number)?.toInt() ?: 0,
                m["message"]?.toString() ?: "",
                m["source"] as? String,
                m["code"]?.toString(),
            )
        }

        fun parseCompletion(res: Any?): List<CompletionItem> {
            // A SERVER THAT REFUSED THE REQUEST IS NOT A SERVER WITH NOTHING TO OFFER. A JSON-RPC error answer is a
            // well-formed Map carrying "error" and no "items", so it fell into the same empty list as an honest empty
            // answer - and the popup is empty either way. The refusal is named; the return is unchanged.
            (res as? Map<*, *>)?.get("error")?.let { err ->
                val code = (err as? Map<*, *>)?.get("code")
                val msg = ((err as? Map<*, *>)?.get("message") as? String)?.take(120) ?: err.toString().take(120)
                android.util.Log.w("KeyPortLsp", "completion refused by server: code=$code message=$msg")
            }
            val items = when (res) {
                is List<*> -> res
                is Map<*, *> -> res["items"] as? List<*>
                else -> null
            } ?: return emptyList()
            val kept = items.mapNotNull { parseItem(it) }
            // A SHORT LIST LOOKS EXACTLY LIKE A COMPLETE ONE. parseItem drops an item it cannot read - not a map, or no
            // label - and the list is built with mapNotNull, so a server answering ten items of which three are shaped
            // in a way this client does not understand returned seven with nothing said. The count is kept-of-total for
            // the request rather than per item: it covers every drop path, including ones added later, and it does not
            // flood a window with a line per item.
            if (kept.size != items.size) {
                android.util.Log.i("KeyPortLsp", "completion partial: kept=${kept.size} of ${items.size}")
            }
            return kept
        }

        private fun parseItem(o: Any?): CompletionItem? {
            val m = o as? Map<*, *> ?: return null
            val label = m["label"] as? String ?: return null
            val te = m["textEdit"] as? Map<*, *>
            val edit = te?.let {
                // InsertReplaceEdit: the insert range ends at the caret (fits the commit path); the
                // replace range covers the whole identifier and is kept separately for tail overtyping.
                val r = range(it["range"] ?: it["insert"] ?: it["replace"])
                val nt = it["newText"] as? String
                if (r != null && nt != null) r to nt else null
            }
            val rep = te?.get("replace")?.let { range(it) }
            return CompletionItem(
                label = label,
                kind = (m["kind"] as? Number)?.toInt() ?: 1,
                detail = m["detail"] as? String,
                documentation = docText(m["documentation"]),
                insertText = (m["insertText"] as? String) ?: edit?.second ?: label,
                isSnippet = (m["insertTextFormat"] as? Number)?.toInt() == 2,
                textEdit = edit,
                replaceEndCol = if (edit != null && rep != null && rep.end.line == edit.first.start.line) rep.end.character else null,
                sortText = m["sortText"] as? String,
                filterText = m["filterText"] as? String,
            )
        }

        fun parseHover(res: Any?): Hover? {
            val m = res as? Map<*, *> ?: return null
            val c = m["contents"]
            val text = when (c) {
                is List<*> -> c.mapNotNull { docText(it) }.joinToString("\n\n")
                else -> docText(c)
            }
            val plain = text?.let { stripCodeFences(it) }
            val shape = when (c) {
                null -> "none"
                is Map<*, *> -> (c["kind"] as? String) ?: "markup"
                is List<*> -> "list"
                else -> "string"
            }
            // A BLANK ANSWER IS STILL NO HOVER, which HoverFenceTest pins and which this does not change: an empty
            // contents and an absent one both come back as null, so the log says shape=none for either. Telling those
            // two apart would be a contract change to parseHover and belongs with the test that pins it, not here.
            if (plain.isNullOrBlank()) return null
            return Hover(plain, range(m["range"]), shape)
        }

        /** The panel shows plain text: drop the lines that are only a markdown ``` fence (with its language tag; an inline fence keeps its code) a server wraps signatures in, keep the code. */
        fun stripCodeFences(s: String): String =
            s.lineSequence().filterNot { FENCE_LINE.matches(it.trim()) }.joinToString("\n").trim()

        private val FENCE_LINE = Regex("^```[^`\\s]*$")
    }
}
