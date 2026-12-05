package app.keyport.ide

import java.io.InputStream
import java.io.PipedInputStream
import java.io.PipedOutputStream

data class LspCommand(val title: String, val command: String, val arguments: List<Any?>)

/**
 * One code action. [edit] is ready to apply; if null and [command] is set, call [LspCodeActions.resolveEdit]
 * (the server computes the edit when the command runs). [version] is the document version it was computed for.
 */
data class CodeAction(
    val title: String,
    /** e.g. "quickfix", "refactor.extract", "source.organizeImports", or null. */
    val kind: String?,
    val isPreferred: Boolean,
    val edit: WorkspaceEdit?,
    val command: LspCommand?,
    val version: Int?,
) {
    val isQuickFix: Boolean get() = kind?.startsWith("quickfix") == true
}

/**
 * Outcome of a code-action request. [None] and [Failed] are kept apart on purpose: an empty menu ("nothing to offer
 * here") and a broken server ("we could not ask") must not look the same to the user.
 */
sealed class CodeActionResult {
    /** The server answered with these actions. */
    data class Actions(val actions: List<CodeAction>) : CodeActionResult()

    /** The server answered and there is nothing to offer at this position (also when the document closed or changed while we asked). */
    object None : CodeActionResult()

    /** Timeout, dead server or a JSON-RPC error. [message] is for a log line or a toast. */
    data class Failed(val message: String) : CodeActionResult()
}

/**
 * Answers the server's `workspace/applyEdit` requests locally (reply applied=true), passing [onApplyEdit] the edit
 * instead of letting the client ignore it. pylsp-rope delivers all its refactors/quick fixes this way.
 * Compose with other wrappers: ApplyEditTransport(StaleGuardTransport(socket) {..}) { codeActions.applyEditHandler(it) }.
 */
class ApplyEditTransport(private val inner: LspTransport, private val onApplyEdit: (WorkspaceEdit) -> Boolean) : LspTransport {
    private val pipeOut = PipedOutputStream()
    override val input: InputStream = PipedInputStream(pipeOut, 1 shl 16)
    override val output get() = inner.output

    init {
        Thread({
            try {
                while (true) {
                    val body = LspFraming.read(inner.input) ?: break
                    if (!handle(body)) LspFraming.write(pipeOut, body)
                }
            } catch (_: Exception) {
            } finally { try { pipeOut.close() } catch (_: Exception) {} }
        }, "lsp-applyedit").also { it.isDaemon = true }.start()
    }

    @Suppress("UNCHECKED_CAST")
    private fun handle(body: String): Boolean {
        if (!body.contains("applyEdit")) return false // not "workspace/applyEdit": some servers escape the slash as \\/
        val m = try { LspJson.parse(body) as? Map<String, Any?> } catch (_: Exception) { null } ?: return false
        if (m["method"] != "workspace/applyEdit" || m["id"] == null) return false
        val edit = LspFeatures.parseWorkspaceEdit((m["params"] as? Map<String, Any?>)?.get("edit"))
        val ok = edit != null && try { onApplyEdit(edit) } catch (_: Throwable) { false }
        try { LspFraming.write(inner.output, LspJson.write(mapOf("jsonrpc" to "2.0", "id" to m["id"], "result" to mapOf("applied" to ok)))) } catch (_: Exception) {}
        return true
    }

    override fun close() { inner.close() }
}

/**
 * textDocument/codeAction, stale-safe. Apply the returned edit with [LspFeatures.applyEdits] per uri.
 *
 * Flow for `lsp.quickFix`: `when (val r = svc.actions(uri, range, onlyKinds = listOf("quickfix"))) { Actions -> menu;
 * None -> nothing to offer; Failed -> toast(r.message) }`, then `val edit = svc.resolveEdit(uri, chosen)` and apply
 * `edit.changes`. A null edit means nothing to apply (or the document changed meanwhile: ask again).
 *
 * @param diagnosticsFor current diagnostics of a document (pass `client::diagnosticsFor`), sent as request context.
 * @param registerCollector test hook, receives the collector that gets edits during a command (default no-op).
 */
class LspCodeActions(
    private val rpc: LspRpc,
    private val bridge: LspEditorBridge,
    private val diagnosticsFor: (String) -> List<Diagnostic>,
    private val timeoutMs: Long = 5_000,
    private val registerCollector: (((WorkspaceEdit) -> Unit)?) -> Unit = {},
) {
    private val guard = LspGuard { bridge.version(it) }
    @Volatile private var collector: ((WorkspaceEdit) -> Unit)? = null

    /** Give this to [ApplyEditTransport]. Returns true if an edit was being awaited. */
    val applyEditHandler: (WorkspaceEdit) -> Boolean = { e -> val c = collector; c?.invoke(e); c != null }

    private fun setCollector(c: ((WorkspaceEdit) -> Unit)?) { collector = c; registerCollector(c) }

    private suspend fun callOrFail(method: String, params: Any?): Result<Any?> = kotlin.coroutines.suspendCoroutine { c ->
        Thread({ c.resumeWith(Result.success(runCatching { rpc.request(method, params, timeoutMs) })) }, "lsp-codeaction").also { it.isDaemon = true }.start()
    }

    /**
     * Actions for [range], preferred first. [CodeActionResult.Actions] when the server answered with something to
     * offer, [CodeActionResult.None] when it answered with nothing (or nothing matched [onlyKinds]), and
     * [CodeActionResult.Failed] on a timeout, a dead server or a JSON-RPC error - never an empty list standing in for
     * a failure.
     */
    suspend fun actions(uri: String, range: LspRange, onlyKinds: List<String>? = null): CodeActionResult {
        val version = bridge.version(uri) ?: return CodeActionResult.None
        val diags = diagnosticsFor(uri).filter { it.range.start.line <= range.end.line && it.range.end.line >= range.start.line }
        val ctx = LinkedHashMap<String, Any?>()
        ctx["diagnostics"] = diags.map {
            mapOf("range" to rng(it.range), "message" to it.message, "severity" to it.severity, "source" to it.source, "code" to it.code)
        }
        if (onlyKinds != null) ctx["only"] = onlyKinds
        return guard.fresh<CodeActionResult>(uri, CodeActionResult.None) {
            val res = callOrFail("textDocument/codeAction", mapOf("textDocument" to mapOf("uri" to uri), "range" to rng(range), "context" to ctx))
            val body = res.getOrElse { return@fresh CodeActionResult.Failed(it.message ?: it.toString()) }
            val list = parse(body, version)
            val filtered = if (onlyKinds == null) list
            else list.filter { a -> a.kind != null && onlyKinds.any { k -> a.kind.startsWith(k) } }
            val sorted = filtered.sortedBy { if (it.isPreferred) 0 else 1 }
            if (sorted.isEmpty()) CodeActionResult.None else CodeActionResult.Actions(sorted)
        }
    }

    /**
     * The edit to apply for [action], running its command when it has one. Null if there is nothing to apply or the
     * document changed since [action] was computed.
     *
     * An action may carry an edit and a command: the edit is the primary result and the command runs as well (LSP:
     * apply the edit, then execute the command). An edit the command produces through `workspace/applyEdit` is merged
     * into the returned one, so a single apply gives the whole result instead of half of it. Both were computed
     * against [CodeAction.version]; edits from the two sources are appended per uri.
     */
    suspend fun resolveEdit(uri: String, action: CodeAction): WorkspaceEdit? {
        if (action.version != null && bridge.version(uri) != action.version) return null
        val cmd = action.command
        if (action.edit == null && cmd == null) return null
        return guard.fresh<WorkspaceEdit?>(uri, null) {
            val fromCommand = if (cmd != null) runCommand(cmd) else null
            merge(action.edit, fromCommand)
        }
    }

    /** Runs [cmd] and returns whatever the server applied through `workspace/applyEdit` while it ran (null if none). */
    private suspend fun runCommand(cmd: LspCommand): WorkspaceEdit? {
        var got: WorkspaceEdit? = null
        setCollector { got = it }
        try { callOrFail("workspace/executeCommand", mapOf("command" to cmd.command, "arguments" to cmd.arguments)) } finally { setCollector(null) }
        return got
    }

    private fun merge(first: WorkspaceEdit?, extra: WorkspaceEdit?): WorkspaceEdit? {
        if (first == null) return extra
        if (extra == null) return first
        val changes = LinkedHashMap(first.changes)
        extra.changes.forEach { (u, edits) -> changes[u] = (changes[u] ?: emptyList()) + edits }
        val versions = LinkedHashMap(first.versions)
        extra.versions.forEach { (u, v) -> if (!versions.containsKey(u)) versions[u] = v }
        return WorkspaceEdit(changes, versions, first.unsupported + extra.unsupported)
    }

    private fun rng(r: LspRange) = mapOf(
        "start" to mapOf("line" to r.start.line, "character" to r.start.character),
        "end" to mapOf("line" to r.end.line, "character" to r.end.character),
    )

    companion object {
        fun parse(res: Any?, version: Int?): List<CodeAction> = (res as? List<*>)?.mapNotNull {
            val m = it as? Map<*, *> ?: return@mapNotNull null
            val title = m["title"] as? String ?: return@mapNotNull null
            val c = m["command"]
            val cmd = when (c) {
                is Map<*, *> -> LspCommand(c["title"] as? String ?: title, c["command"] as? String ?: return@mapNotNull null, (c["arguments"] as? List<*>) ?: emptyList<Any?>())
                is String -> LspCommand(title, c, (m["arguments"] as? List<*>) ?: emptyList<Any?>()) // bare Command
                else -> null
            }
            CodeAction(title, m["kind"] as? String, m["isPreferred"] == true, LspFeatures.parseWorkspaceEdit(m["edit"]), cmd, version)
        } ?: emptyList()
    }
}
