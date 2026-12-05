package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** E2E against a real pylsp already listening on args[0] (port). Needs pyflakes + pylsp-rope. Prints raw payloads. */
fun main(args: Array<String>) {
    val port = args[0].toInt()
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    val raw = ByteArrayOutputStream()
    val c = LspClient({
        val t = LspServers.socket("127.0.0.1", port, 20000)
        object : LspTransport {
            override val input = object : InputStream() {
                override fun read(): Int = t.input.read().also { if (it >= 0) raw.write(it) }
                override fun read(b: ByteArray, o: Int, l: Int): Int = t.input.read(b, o, l).also { if (it > 0) raw.write(b, o, it) }
            }
            override val output = t.output
            override fun close() = t.close()
        }
    }, "file:///tmp")
    val br = LspEditorBridge.forClient(c)
    val got = java.util.concurrent.ConcurrentHashMap<String, Map<Int, List<Diagnostic>>>()
    val latches = java.util.concurrent.ConcurrentHashMap<String, CountDownLatch>()
    br.onLineDiagnostics = { u, m -> got[u] = m; latches[u]?.countDown() }
    check("start", c.start())
    val bad = "file:///tmp/e2e_bad.py"; val ok = "file:///tmp/e2e_ok.py"
    latches[bad] = CountDownLatch(1); latches[ok] = CountDownLatch(1)
    br.open(bad, "python", "import os\nx = undefined_name\n")
    br.open(ok, "python", "import os\nprint(os.sep)\n")
    check("bad: diagnostics arrived", latches[bad]!!.await(10, TimeUnit.SECONDS))
    check("ok: publish arrived", latches[ok]!!.await(10, TimeUnit.SECONDS))
    val badMsgs = got[bad]?.values?.flatten()?.map { it.message } ?: emptyList()
    println("bad per-line: " + got[bad])
    println("ok per-line: " + got[ok])
    check("bad: error on line 1 (undefined name)", got[bad]?.get(1)?.any { it.message.contains("undefined name") && it.source == "pyflakes" } == true)
    check("bad: unused import on line 0", got[bad]?.get(0)?.any { it.message.contains("imported but unused") } == true)
    check("ok: no diagnostics", got[ok]?.isEmpty() == true)
    check("worstSeverity bad line1 > 0", br.worstSeverity(bad, 1) > 0)
    // fix the error through an edit: diagnostics must clear for line 1
    latches[bad] = CountDownLatch(1)
    br.edit(bad, TextChange(1, 4, 1, 18, "1"))
    check("bad: republished after edit", latches[bad]!!.await(10, TimeUnit.SECONDS))
    check("bad: line 1 cleared after fix", got[bad]?.get(1) == null)
    // rename: single whole-file edit
    val f = LspFeatures(c.asRpc())
    val rn = "file:///tmp/e2e_rename.py"
    val src = "def foo(a):\n    return a\nx = foo(1)\n"
    br.open(rn, "python", src)
    Thread.sleep(1500)
    fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(); return o!!.getOrThrow() }
    val we = run { f.rename(rn, 0, 5, "bar") }
    println("rename edits: " + we?.changes)
    val edits = we?.changes?.get(rn)
    check("rename: exactly one edit", edits?.size == 1)
    check("rename: whole-file range", edits?.get(0)?.range?.start == LspPosition(0, 0) && edits[0].range.end.line >= 3)
    check("rename: result text", edits != null && LspFeatures.applyEdits(src, edits) == "def bar(a):\n    return a\nx = bar(1)\n")
    c.stop()
    println("RAW publishDiagnostics payloads:")
    String(raw.toByteArray(), Charsets.UTF_8).split(Regex("Content-Length: \\d+\r\n\r\n")).filter { it.contains("publishDiagnostics") }.forEach { println(it) }
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED")
    System.exit(if (fails == 0) 0 else 1)
}
