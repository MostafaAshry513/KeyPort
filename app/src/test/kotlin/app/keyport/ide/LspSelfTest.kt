package app.keyport.ide

import java.io.PipedInputStream
import java.io.PipedOutputStream
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Desktop self-test with an in-memory fake server. No test framework needed: run main(). Exits non-zero on failure. */
@Suppress("UNCHECKED_CAST")
fun main() {
    var fails = 0
    fun check(name: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + name); if (!ok) fails++ }

    // JSON
    val j = LspJson.parse("""{"a":[1,2.5,"x\n\u00e9",true,null],"b":{"c":-3}}""") as Map<String, Any?>
    check("json parse", (j["a"] as List<Any?>)[2] == "x\né" && (j["b"] as Map<String, Any?>)["c"] == -3L)
    check("json roundtrip", LspJson.parse(LspJson.write(j)) == j)

    // applyChange
    check("applyChange insert", LspClient.applyChange("ab\ncd", TextChange(1, 1, 1, 1, "X")) == "ab\ncXd")
    check("applyChange multiline", LspClient.applyChange("ab\ncd\nef", TextChange(0, 1, 2, 1, "-")) == "a-f")

    // fake server
    val c2s = PipedOutputStream(); val serverIn = PipedInputStream(c2s, 1 shl 16)
    val s2c = PipedOutputStream(); val clientIn = PipedInputStream(s2c, 1 shl 16)
    val received = java.util.Collections.synchronizedList(ArrayList<Map<String, Any?>>())
    val serverThread = Thread {
        fun reply(id: Any?, result: Any?) = LspFraming.write(s2c, LspJson.write(mapOf("jsonrpc" to "2.0", "id" to id, "result" to result)))
        while (true) {
            val body = LspFraming.read(serverIn) ?: break
            val m = LspJson.parse(body) as Map<String, Any?>
            received.add(m)
            when (m["method"]) {
                "initialize" -> reply(m["id"], mapOf("capabilities" to mapOf("textDocumentSync" to mapOf("change" to 2))))
                "textDocument/didOpen" -> LspFraming.write(s2c, LspJson.write(mapOf("jsonrpc" to "2.0", "method" to "textDocument/publishDiagnostics",
                    "params" to mapOf("uri" to "file:///a.py", "diagnostics" to listOf(mapOf(
                        "range" to mapOf("start" to mapOf("line" to 0, "character" to 0), "end" to mapOf("line" to 0, "character" to 3)),
                        "severity" to 1, "message" to "bad", "source" to "fake"))))))
                "textDocument/completion" -> reply(m["id"], mapOf("isIncomplete" to false, "items" to listOf(
                    mapOf("label" to "print", "kind" to 3, "detail" to "builtin", "documentation" to mapOf("kind" to "markdown", "value" to "docs")),
                    mapOf("label" to "pow", "kind" to 3, "textEdit" to mapOf("newText" to "pow(", "range" to mapOf("start" to mapOf("line" to 0, "character" to 0), "end" to mapOf("line" to 0, "character" to 1)))))))
                "textDocument/hover" -> reply(m["id"], mapOf("contents" to listOf("a", mapOf("language" to "python", "value" to "b"))))
                "shutdown" -> reply(m["id"], null)
                "exit" -> break
            }
        }
    }.also { it.isDaemon = true; it.start() }

    val client = LspClient({ object : LspTransport { override val input = clientIn; override val output = c2s; override fun close() {} } }, "file:///")
    val diagLatch = CountDownLatch(1)
    var gotDiag: List<Diagnostic> = emptyList()
    client.onDiagnostics = { _, l -> gotDiag = l; diagLatch.countDown() }
    check("start", client.start())
    client.didOpen("file:///a.py", "python", 1, "pri\nx")
    check("diagnostics", diagLatch.await(3, TimeUnit.SECONDS) && gotDiag.size == 1 && gotDiag[0].severity == 1 && gotDiag[0].message == "bad")
    client.didChange("file:///a.py", 2, listOf(TextChange(0, 3, 0, 3, "nt")))

    fun <T> run(block: suspend () -> T): T {
        val latch = CountDownLatch(1); var out: Result<T>? = null
        block.startCoroutine(Continuation(EmptyCoroutineContext) { out = it; latch.countDown() })
        check("coroutine finished", latch.await(5, TimeUnit.SECONDS))
        return out!!.getOrThrow()
    }
    val items = run { client.completion("file:///a.py", 0, 5) }
    check("completion items", items.size == 2 && items[0].label == "print" && items[0].documentation == "docs" && items[0].kindName == "Function")
    check("completion textEdit", items[1].textEdit?.second == "pow(" && items[1].insertText == "pow(")
    val h = run { client.hover("file:///a.py", 0, 1) }
    check("hover", h?.text == "a\n\nb")
    client.didClose("file:///a.py")
    client.stop()
    serverThread.join(2000)
    val methods = received.map { it["method"] }
    check("message order", methods.take(3) == listOf("initialize", "initialized", "textDocument/didOpen") && "exit" in methods)
    val change = received.first { it["method"] == "textDocument/didChange" }["params"] as Map<String, Any?>
    val ch = (change["contentChanges"] as List<Map<String, Any?>>)[0]
    check("incremental didChange", ch.containsKey("range") && ch["text"] == "nt")
    check("stopped", !client.isRunning)
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED")
    System.exit(if (fails == 0) 0 else 1)
}
