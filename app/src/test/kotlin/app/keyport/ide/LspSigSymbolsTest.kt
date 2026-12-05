package app.keyport.ide

import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** RED-first: stale-safe signatureHelp / documentSymbols / outline flattening. */
fun main() {
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(5, TimeUnit.SECONDS); return o!!.getOrThrow() }
    fun r(l: Int, a: Int, b: Int) = mapOf("start" to mapOf("line" to l, "character" to a), "end" to mapOf("line" to l, "character" to b))
    val u = "file:///a.py"
    var editDuring = false
    lateinit var br: LspEditorBridge
    br = LspEditorBridge({ _, _, _, _ -> }, { _, _, _ -> }, { })
    br.open(u, "python", "f(1, 2)\n")
    val rpc = LspRpc { m, _, _ ->
        if (editDuring) br.edit(u, TextChange(0, 0, 0, 0, " "))
        when (m) {
            "textDocument/signatureHelp" -> mapOf("signatures" to listOf(mapOf("label" to "f(a, b)", "parameters" to listOf(mapOf("label" to "a"), mapOf("label" to "b")))), "activeParameter" to 1)
            "textDocument/documentSymbol" -> listOf(mapOf("name" to "C", "kind" to 5, "range" to r(0, 0, 5), "selectionRange" to r(0, 6, 7),
                "children" to listOf(mapOf("name" to "m", "kind" to 6, "range" to r(1, 0, 2), "selectionRange" to r(1, 4, 5)))), mapOf("name" to "g", "kind" to 12, "range" to r(3, 0, 4), "selectionRange" to r(3, 4, 5)))
            else -> null
        }
    }
    val a = LspEditorActions(LspClient({ throw java.io.IOException() }), LspFeatures(rpc), br)
    check("signature fresh", run { a.signatureHelp(u, 0, 5) }?.activeParameter == 1)
    check("symbols fresh", run { a.documentSymbols(u) }.size == 2)
    val flat = LspEditorActions.flattenOutline(run { a.documentSymbols(u) })
    check("outline flatten depth/order", flat.map { it.depth to it.symbol.name } == listOf(0 to "C", 1 to "m", 0 to "g"))
    editDuring = true
    check("signature stale -> null", run { a.signatureHelp(u, 0, 5) } == null)
    check("symbols stale -> empty", run { a.documentSymbols(u) }.isEmpty())
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED"); System.exit(if (fails == 0) 0 else 1)
}
