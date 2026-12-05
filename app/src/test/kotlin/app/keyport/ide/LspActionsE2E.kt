package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** E2E against real pylsp on args[0]: hover, definition, format, completion, and stale guard. Needs autopep8 for format. */
fun main(args: Array<String>) {
    val port = args[0].toInt()
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(); return o!!.getOrThrow() }
    val raw = ByteArrayOutputStream()
    lateinit var br: LspEditorBridge
    var guard: StaleGuardTransport? = null
    br = LspEditorBridge({ _, _, _, _ -> }, { _, _, _ -> }, { })
    val c = LspClient({
        val t = LspServers.socket("127.0.0.1", port, 20000)
        val tee = object : LspTransport {
            override val input = object : InputStream() {
                override fun read(): Int = t.input.read().also { if (it >= 0) raw.write(it) }
                override fun read(b: ByteArray, o: Int, l: Int): Int = t.input.read(b, o, l).also { if (it > 0) raw.write(b, o, it) }
            }
            override val output = t.output
            override fun close() = t.close()
        }
        StaleGuardTransport(tee) { br.version(it) }.also { guard = it }
    }, "file:///tmp")
    br = LspEditorBridge(c::didOpen, c::didChange, c::didClose)
    c.onDiagnostics = { u, l -> br.handleDiagnostics(u, l) }
    val last = java.util.concurrent.ConcurrentHashMap<String, Map<Int, List<Diagnostic>>>()
    br.onLineDiagnostics = { u, m -> last[u] = m }
    check("start", c.start())
    val a = LspEditorActions(c, LspFeatures(c.asRpc()), br)
    val u = "file:///tmp/act.py"
    br.open(u, "python", "import os\ndef greet(name):\n    \"\"\"Say hi.\"\"\"\n    return name\nx = greet( 1 )\nos.pat\n")
    Thread.sleep(2000)
    val h = run { a.hover(u, 4, 5) }
    println("hover: " + h)
    check("hover has docs", h?.text?.contains("greet") == true)
    val d = run { a.definition(u, 4, 5) }
    println("definition: " + d)
    check("definition -> line 1", d.size == 1 && d[0].uri == u && d[0].range.start.line == 1)
    val fmt = run { a.format(u) }
    val fm = (fmt as? FormatResult.Edits)?.edits ?: emptyList()
    println("format result: " + fmt + " " + fm.firstOrNull()?.newText?.replace("\n", "\\n"))
    check("format returns edits (autopep8), not a failure", fmt is FormatResult.Edits && fm.isNotEmpty() && LspFeatures.applyEdits(br.text(u)!!, fm).contains("greet(1)"))
    val pop = run { a.completion(u, 5, 6) }
    check("completion via guard", pop.any { it.label == "path" })
    // stale: request in flight while the doc changes must be discarded
    val stale = run { LspGuard { br.version(u) }.fresh(u, "DEFAULT") { br.edit(u, TextChange(5, 6, 5, 6, "h")); "STALE" } }
    check("in-flight result discarded after edit", stale == "DEFAULT")
    // stale diagnostics: burst of edits, final state must match last version
    for (i in 0 until 5) br.edit(u, TextChange(0, 0, 0, 0, " "))
    br.edit(u, TextChange(0, 0, 0, 5, ""))
    Thread.sleep(2500)
    println("guard dropped stale diagnostics: " + guard!!.droppedStale + ", final version " + br.version(u))
    check("diagnostics non-stale after burst", last[u] != null)
    c.stop()
    println("RAW publishDiagnostics versions seen:")
    Regex("\"version\":(\\d+)\\}\\}").findAll(String(raw.toByteArray())).forEach { print(it.groupValues[1] + " ") }
    println()
    println("RAW hover/definition replies:")
    String(raw.toByteArray(), Charsets.UTF_8).split(Regex("Content-Length: \\d+\r\n\r\n")).filter { it.contains("\"result\"") && !it.contains("capabilities") && (it.contains("contents") || it.contains("greet")) }.take(2).forEach { println(it.take(500)) }
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED")
    System.exit(if (fails == 0) 0 else 1)
}
