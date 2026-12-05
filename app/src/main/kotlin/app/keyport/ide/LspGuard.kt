package app.keyport.ide

import java.io.InputStream
import java.io.PipedInputStream
import java.io.PipedOutputStream
import java.util.concurrent.atomic.AtomicInteger

/**
 * Drops publishDiagnostics messages that belong to an older state of a document before the client sees them, so a
 * late reply cannot overwrite newer diagnostics. Messages without a version, for unknown documents, or of any other
 * kind pass through byte-identical in content. Wrap the real transport:
 *   LspClient({ StaleGuardTransport(LspServers.socket(...)) { uri -> bridge.version(uri) } }, root)
 *
 * [currentVersion] should be [LspEditorBridge.version], which keeps counting across a close and reopen, so a message
 * from the document that was open before the reopen is older than the current version.
 *
 * A corrupt frame does not end the stream. It is counted, reported through [onError] and skipped by scanning to the
 * next `Content-Length` header, so later messages still arrive. Only EOF or a fatal I/O failure stops the reader, and
 * that is recorded in [failure] instead of looking like a clean disconnect.
 */
class StaleGuardTransport(private val inner: LspTransport, private val currentVersion: (uri: String) -> Int?) : LspTransport {
    private val pipeOut = PipedOutputStream()
    override val input: InputStream = PipedInputStream(pipeOut, 1 shl 16)
    override val output get() = inner.output
    private val dropped = AtomicInteger()
    private val corrupt = AtomicInteger()
    private val errors = AtomicInteger()
    @Volatile private var closing = false

    /** How many stale diagnostics messages were discarded. */
    val droppedStale: Int get() = dropped.get()

    /** How many corrupt frames were skipped. The stream stays open and later messages are still delivered. */
    val corruptFrames: Int get() = corrupt.get()

    /** Why the last frame was skipped, or null if none was. */
    @Volatile var lastFrameError: String? = null
        private set

    /** Called on the reader thread for a skipped frame or when the reader stops; keep it short. */
    @Volatile var onError: ((String) -> Unit)? = null

    /** Non-null when the reader stopped because of a failure, not because the server closed the stream or [close] was called. */
    @Volatile var failure: Throwable? = null
        private set

    init {
        Thread({
            try {
                while (true) {
                    val body = LspFraming.readResilient(inner.input) { why ->
                        corrupt.incrementAndGet()
                        report(why)
                    } ?: break
                    if (isStale(body)) { dropped.incrementAndGet(); continue }
                    LspFraming.write(pipeOut, body)
                }
            } catch (t: Throwable) {
                if (!closing) { failure = t; report("reader stopped: $t") }
            } finally { try { pipeOut.close() } catch (_: Throwable) {} }
        }, "lsp-stale-guard").also { it.isDaemon = true }.start()
    }

    /** One stderr line for the first few problems (a log the user can read), plus the [onError] hook. */
    private fun report(why: String) {
        lastFrameError = why
        if (errors.incrementAndGet() <= 5) System.err.println("[lsp-stale-guard] $why")
        try { onError?.invoke(why) } catch (_: Throwable) {}
    }

    @Suppress("UNCHECKED_CAST")
    private fun isStale(body: String): Boolean {
        if (!body.contains("publishDiagnostics")) return false
        // Throwable, not Exception: LspJson.parse is recursive, so a deeply nested frame must not kill the reader.
        val m = try { LspJson.parse(body) as? Map<String, Any?> } catch (_: Throwable) { null } ?: return false
        if (m["method"] != "textDocument/publishDiagnostics") return false
        val p = m["params"] as? Map<String, Any?> ?: return false
        val v = (p["version"] as? Number)?.toInt() ?: return false
        val cur = currentVersion(p["uri"] as? String ?: return false) ?: return false
        return v < cur
    }

    override fun close() {
        closing = true
        inner.close()
    }
}

/**
 * Discards the result of a request if the document changed (or closed) while it was in flight.
 *
 * [versionOf] should be [LspEditorBridge.version]: it keeps counting across a close and reopen, so a reopened
 * document never looks unchanged (a document that restarted at version 1 would, and a reply for the old one would be
 * applied to the new one).
 */
class LspGuard(private val versionOf: (uri: String) -> Int?) {
    /** The version of [uri] right now, or null if the document is not open. */
    fun version(uri: String): Int? = versionOf(uri)

    /** True if [uri] is still at [version] (a value taken from [version] before the request). */
    fun isCurrent(uri: String, version: Int?): Boolean = version != null && versionOf(uri) == version

    suspend fun <T> fresh(uri: String, default: T, block: suspend () -> T): T {
        val before = versionOf(uri) ?: return default
        val r = block()
        return if (versionOf(uri) == before) r else default
    }
}

/** Outcome of a formatting request: edits, or which of the two very different "nothing to apply" cases happened. */
sealed class FormatResult {
    /** Edits to apply; empty when the formatter had nothing to change. */
    data class Edits(val edits: List<LspTextEdit>) : FormatResult()

    /** The document changed or closed while the request was in flight: throw the result away. */
    object Stale : FormatResult()

    /** No formatter plugin installed, timeout, or a server error. [message] is for a log line or a toast. */
    data class Failed(val message: String) : FormatResult()
}

/**
 * Editor-facing actions, all stale-safe: hover, go-to-definition, formatting and completion.
 * Build with [LspEditorActions.create] or pass your own pieces.
 */
class LspEditorActions(
    private val client: LspClient,
    private val features: LspFeatures,
    private val bridge: LspEditorBridge,
) {
    private val guard = LspGuard { bridge.version(it) }

    suspend fun completion(uri: String, line: Int, col: Int): List<PopupItem> =
        guard.fresh(uri, emptyList()) { bridge.popup(uri, client.completion(uri, line, col), line, col) }

    suspend fun hover(uri: String, line: Int, col: Int): Hover? = guard.fresh(uri, null) { client.hover(uri, line, col) }

    suspend fun definition(uri: String, line: Int, col: Int): List<LspLocation> =
        guard.fresh(uri, emptyList()) { features.definition(uri, line, col) }

    /**
     * Format edits for the current document, or why there are none. [FormatResult.Stale] means the document changed
     * while the request was in flight (discard it); [FormatResult.Failed] means the server or the formatter failed
     * and the user should see [FormatResult.Failed.message]. A failure is never reported as "no edits".
     */
    suspend fun format(uri: String, tabSize: Int = 4, insertSpaces: Boolean = true): FormatResult {
        val before = guard.version(uri) ?: return FormatResult.Stale
        val res = features.formatChecked(uri, tabSize, insertSpaces)
        if (!guard.isCurrent(uri, before)) return FormatResult.Stale
        return res.fold({ FormatResult.Edits(it) }, { FormatResult.Failed(it.message ?: it.toString()) })
    }

    /** Parameter hints at the cursor (call the editor on '(' and ','). Null if none or the doc changed meanwhile. */
    suspend fun signatureHelp(uri: String, line: Int, col: Int): SignatureHelp? =
        guard.fresh(uri, null) { features.signatureHelp(uri, line, col) }

    /** Outline tree for [uri]; empty if the doc changed meanwhile. Use [flattenOutline] for a list view. */
    suspend fun documentSymbols(uri: String): List<DocSymbol> = guard.fresh(uri, emptyList()) { features.documentSymbols(uri) }

    /** One row of a flat outline: nesting [depth] (0 = top level) and its symbol. */
    data class OutlineRow(val depth: Int, val symbol: DocSymbol)

    companion object {
        /** Depth-first, document order, ready for a LazyColumn outline. */
        fun flattenOutline(symbols: List<DocSymbol>, depth: Int = 0): List<OutlineRow> =
            symbols.flatMap { listOf(OutlineRow(depth, it)) + flattenOutline(it.children, depth + 1) }

        /** Opens a transport guarded against stale diagnostics. Create the bridge first, then the client with this factory. */
        fun guardedTransport(bridge: LspEditorBridge, open: () -> LspTransport): () -> LspTransport =
            { StaleGuardTransport(open()) { bridge.version(it) } }
    }
}
