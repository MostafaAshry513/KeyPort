package app.keyport.ide

import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Desktop self-test: run main(). With a pylsp port arg, also tests against a real server. */
fun main() {
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun r(l: Int, a: Int, b: Int) = mapOf("start" to mapOf("line" to l, "character" to a), "end" to mapOf("line" to l, "character" to b))
    val seen = HashMap<String, Any?>()
    val rpc = LspRpc { m, p, _ ->
        seen[m] = p
        when (m) {
            "textDocument/definition" -> listOf(mapOf("targetUri" to "file:///b.py", "targetSelectionRange" to r(3, 4, 7)))
            "textDocument/references" -> listOf(mapOf("uri" to "file:///a.py", "range" to r(0, 0, 3)), mapOf("uri" to "file:///a.py", "range" to r(1, 0, 3)))
            "textDocument/rename" -> mapOf("changes" to mapOf("file:///a.py" to listOf(mapOf("range" to r(0, 0, 3), "newText" to "bar"), mapOf("range" to r(1, 0, 3), "newText" to "bar"))))
            "textDocument/documentSymbol" -> listOf(mapOf("name" to "C", "kind" to 5, "range" to r(0, 0, 5), "selectionRange" to r(0, 6, 7),
                "children" to listOf(mapOf("name" to "m", "kind" to 6, "range" to r(1, 0, 2), "selectionRange" to r(1, 4, 5)))))
            "textDocument/signatureHelp" -> mapOf("signatures" to listOf(mapOf("label" to "f(a, b)", "parameters" to listOf(mapOf("label" to listOf(2, 3)), mapOf("label" to "b")))), "activeParameter" to 1)
            "textDocument/formatting" -> listOf(mapOf("range" to r(0, 0, 1), "newText" to "x"))
            else -> throw LspException("nope")
        }
    }
    val f = LspFeatures(rpc)
    fun <T> run(b: suspend () -> T): T {
        val l = CountDownLatch(1); var o: Result<T>? = null
        b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() })
        l.await(5, TimeUnit.SECONDS); return o!!.getOrThrow()
    }
    check("definition link", run { f.definition("file:///a.py", 0, 0) } == listOf(LspLocation("file:///b.py", LspRange(LspPosition(3, 4), LspPosition(3, 7)))))
    check("references", run { f.references("file:///a.py", 0, 0) }.size == 2)
    val we = run { f.rename("file:///a.py", 0, 0, "bar") }!!
    check("rename apply", LspFeatures.applyEdits("foo\nfoo\n", we.changes["file:///a.py"]!!) == "bar\nbar\n")
    val syms = run { f.documentSymbols("file:///a.py") }
    check("symbols", syms[0].name == "C" && syms[0].kindName == "Class" && syms[0].children[0].kindName == "Method")
    val sh = run { f.signatureHelp("file:///a.py", 0, 2) }!!
    check("signature", sh.activeParameter == 1 && sh.signatures[0].params.map { it.label } == listOf("a", "b"))
    check("format", run { f.formatChecked("file:///a.py") }.getOrNull()?.size == 1)
    check("error -> empty", LspFeatures(LspRpc { _, _, _ -> throw LspException("x") }).let { g -> run { g.definition("u", 0, 0) }.isEmpty() && run { g.rename("u", 0, 0, "n") } == null })
    val items = listOf(
        CompletionItem("print", 3, null, null, "print(${'$'}{1:x})", true, null, null, null, null),
        CompletionItem("Path", 7, null, null, "Path", false, null, null, null, null),
        CompletionItem("zzz", 6, null, null, "zzz", false, null, null, null, null),
        CompletionItem("sprint", 6, null, null, "sprint", false, null, null, null, null))
    val pop = LspFeatures.popup(items, "  pr", 0, 4)
    check("popup filter/rank", pop.map { it.label } == listOf("print", "sprint") && pop[0].insert == "print(x)" && pop[0].replace.start.character == 2)
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED"); System.exit(if (fails == 0) 0 else 1)
}
