package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.concurrent.CountDownLatch
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** Real pylsp on args[0]. Server replies are delayed 400 ms so the doc is edited between request and response. */
fun main(args: Array<String>) {
    val port = args[0].toInt()
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(); return o!!.getOrThrow() }
    val raw = ByteArrayOutputStream()
    val delay = java.util.concurrent.atomic.AtomicLong(0)
    lateinit var br: LspEditorBridge
    val c = LspClient({
        val t = LspServers.socket("127.0.0.1", port, 20000)
        val delayed = object : LspTransport {
            override val input = object : InputStream() {
                override fun read(): Int = t.input.read().also { if (it >= 0) raw.write(it) }
                override fun read(b: ByteArray, o: Int, l: Int): Int {
                    val n = t.input.read(b, o, l)
                    if (n > 0) { raw.write(b, o, n); if (delay.get() > 0 && String(b, o, n).contains("\"id\"")) Thread.sleep(delay.get()) }
                    return n
                }
            }
            override val output = t.output
            override fun close() = t.close()
        }
        StaleGuardTransport(delayed) { br.version(it) }
    }, "file:///tmp")
    br = LspEditorBridge(c::didOpen, c::didChange, c::didClose)
    c.onDiagnostics = { u, l -> br.handleDiagnostics(u, l) }
    check("start", c.start())
    val a = LspEditorActions(c, LspFeatures(c.asRpc()), br)
    val u = "file:///tmp/sig.py"
    val src = "import os\n\ndef add(a, b=2):\n    \"\"\"Add.\"\"\"\n    return a + b\n\n\nclass K:\n    def m(self):\n        pass\n\n\nx = add(1, )\nos.pat\n"
    br.open(u, "python", src)
    Thread.sleep(2000)
    val sh = run { a.signatureHelp(u, 12, 11) }
    println("signatureHelp: $sh")
    check("signature label", sh?.signatures?.firstOrNull()?.label?.contains("add(a, b") == true)
    check("active parameter = 1 (after comma)", sh?.activeParameter == 1)
    val sy = run { a.documentSymbols(u) }
    println("outline: " + LspEditorActions.flattenOutline(sy).map { "  ".repeat(it.depth) + it.symbol.kindName + " " + it.symbol.name })
    check("symbols add, K (with m), x", sy.map { it.name }.containsAll(listOf("add", "K", "x")) && sy.first { it.name == "K" }.children.map { it.name }.let { it.isEmpty() || it == listOf("m") })
    // race: slow reply + edit in between, completion
    delay.set(400)
    val before = br.version(u)
    var res: List<PopupItem>? = null
    val t = Thread { res = run { a.completion(u, 13, 6) } }
    t.start(); Thread.sleep(100)
    br.edit(u, TextChange(13, 6, 13, 6, "h"))
    t.join(10000)
    println("completion race: version ${before} -> ${br.version(u)}, popup size=${res?.size}")
    check("completion discarded when edited mid-flight", res != null && res!!.isEmpty())
    delay.set(0)
    val again = run { a.completion(u, 13, 7) }
    check("completion after the edit is fresh and correct", again.any { it.label == "path" })
    var sres: SignatureHelp? = SignatureHelp(emptyList(), 0, 0)
    delay.set(400)
    val t2 = Thread { sres = run { a.signatureHelp(u, 12, 11) } }
    t2.start(); Thread.sleep(100); br.edit(u, TextChange(12, 11, 12, 11, "2")); t2.join(10000)
    check("signatureHelp discarded when edited mid-flight", sres == null)
    delay.set(0)
    c.stop()
    println("RAW signatureHelp reply:")
    Regex("\\{\"jsonrpc\":\"2.0\",\"id\":\\d+,\"result\":\\{\"signatures\".*?\\}\\}(?=Content-Length|$)", RegexOption.DOT_MATCHES_ALL).findAll(String(raw.toByteArray(), Charsets.UTF_8)).take(1).forEach { println(it.value.take(900)) }
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED")
    System.exit(if (fails == 0) 0 else 1)
}
