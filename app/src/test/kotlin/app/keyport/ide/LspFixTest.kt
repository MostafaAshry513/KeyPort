package app.keyport.ide

import java.io.PipedInputStream
import java.io.PipedOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.coroutines.*

private var fails = 0
private fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
private fun p(l: Int, c: Int) = LspPosition(l, c)
private fun rg(a: Int, b: Int, c: Int, d: Int) = LspRange(p(a, b), p(c, d))
private fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(5, TimeUnit.SECONDS); return o!!.getOrThrow() }
private fun rangeMap(a: Int, b: Int, c: Int, d: Int) = mapOf("start" to mapOf("line" to a, "character" to b), "end" to mapOf("line" to c, "character" to d))

fun main() {
    val u = "file:///a.py"
    // 1 versions end to end
    val we = LspFeatures.parseWorkspaceEdit(mapOf("documentChanges" to listOf(mapOf("textDocument" to mapOf("uri" to u, "version" to 3), "edits" to listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z"))))))!!
    check("1 documentChanges version carried", we.versions[u] == 3)
    check("1 stale when doc moved on", we.isStale { 4 } && !we.isStale { 3 })
    check("1 stale when the edited doc is closed", we.isStale { null })
    var ver = 1
    val rpc = LspRpc { m, _, _ ->
        ver++ // the user types while the server works
        when (m) {
            "textDocument/rename" -> mapOf("changes" to mapOf(u to listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z"))))
            "textDocument/formatting" -> listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z"))
            else -> null
        }
    }
    val f = LspFeatures(rpc, 5000) { ver }
    check("1 rename in flight while typing -> null", run { f.rename(u, 0, 0, "n") } == null)
    val fr = run { f.formatChecked(u) }
    check("1 format in flight while typing -> failure", fr.isFailure && fr.exceptionOrNull() is StaleEditException)
    val f2 = LspFeatures(LspRpc { _, _, _ -> listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z")) }, 5000) { 7 }
    check("1 format with unchanged doc still works", run { f2.formatChecked(u) }.getOrNull()?.size == 1)
    check("1 default (no versionOf) unchanged behaviour", run { LspFeatures(rpc).rename(u, 0, 0, "n") } != null)

    // 2 crash path: deep frame must not kill the reader
    val c2s = PipedOutputStream(); val serverIn = PipedInputStream(c2s, 1 shl 20)
    val s2c = PipedOutputStream(); val clientIn = PipedInputStream(s2c, 1 shl 22)
    Thread {
        val body = LspFraming.read(serverIn)
        LspFraming.write(s2c, LspJson.write(mapOf("jsonrpc" to "2.0", "id" to 1, "result" to mapOf("capabilities" to mapOf("textDocumentSync" to 2)))))
        LspFraming.read(serverIn)
        LspFraming.write(s2c, "{\"jsonrpc\":\"2.0\",\"method\":\"x\",\"params\":" + "[".repeat(200000) + "]".repeat(200000) + "}")
        LspFraming.write(s2c, """{"jsonrpc":"2.0","method":"textDocument/publishDiagnostics","params":{"uri":"file:///a.py","diagnostics":[]}}""")
    }.also { it.isDaemon = true }.start()
    val client = LspClient({ object : LspTransport { override val input = clientIn; override val output = c2s; override fun close() {} } })
    val got = CountDownLatch(1)
    client.onDiagnostics = { _, _ -> got.countDown() }
    check("2 start", client.start())
    check("2 reader survives a 200000-deep frame", got.await(10, TimeUnit.SECONDS))
    var res = "none"
    val t = Thread(null, { try { LspJson.parse("[".repeat(100000) + "]".repeat(100000)) } catch (e: Throwable) { res = e.javaClass.simpleName } }, "x", 512 * 1024); t.start(); t.join()
    check("2 depth cap -> IllegalArgumentException", res == "IllegalArgumentException")
    check("2 depth 200 still parses", LspJson.parse("[".repeat(200) + "]".repeat(200)) is List<*>)

    // 3 line breaks
    check("3 CRLF past EOL", LspClient.applyChange("ab\r\ncd", TextChange(0, 99, 0, 99, "X")) == "abX\r\ncd")
    check("3 CRLF second line", LspClient.applyChange("ab\r\ncd", TextChange(1, 1, 1, 2, "X")) == "ab\r\ncX")
    check("3 lone CR lines", LspClient.applyChange("ab\rcd", TextChange(1, 0, 1, 1, "X")) == "ab\rXd")
    check("3 mixed endings", LspClient.applyChange("a\nb\r\nc\rd", TextChange(3, 0, 3, 1, "X")) == "a\nb\r\nc\rX")
    check("3 LF unchanged", LspClient.applyChange("ab\ncd", TextChange(0, 1, 1, 1, "-")) == "a-d")
    check("3 range across CRLF", LspClient.applyChange("ab\r\ncd", TextChange(0, 2, 1, 0, "")) == "abcd")

    // 4 snippets
    val cases = mapOf("foo(\${1:\${2:x}})" to "foo(x)", "foo(\${1:\${2|a,b|}})" to "foo(a)", "foo(\${1:a}, \$2)\$0" to "foo(a, )",
        "print(\${1})\$0" to "print()", "\${0}x" to "x", "a\\\$5" to "a\$5", "\${1:a\\}b}" to "a}b", "\$TM_FILENAME" to "")
    for ((i, e) in cases) check("4 stripSnippet($i)", LspFeatures.stripSnippet(i) == e)

    // 5 changes + documentChanges
    val both = LspFeatures.parseWorkspaceEdit(mapOf(
        "changes" to mapOf(u to listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z"))),
        "documentChanges" to listOf(mapOf("textDocument" to mapOf("uri" to u, "version" to 3), "edits" to listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z"))))))!!
    check("5 documentChanges preferred, not doubled", both.changes[u]!!.size == 1 && LspFeatures.applyEdits("x", both.changes[u]!!) == "Z")
    val rc = LspFeatures.parseWorkspaceEdit(mapOf("documentChanges" to listOf(mapOf("kind" to "rename", "oldUri" to "file:///a.py", "newUri" to "file:///b.py"))))!!
    check("5 resource op flagged unsupported", rc.unsupported.size == 1 && rc.unsupported[0].contains("rename") && rc.changes.isEmpty())
    val mixed = LspFeatures.parseWorkspaceEdit(mapOf("documentChanges" to listOf(
        mapOf("kind" to "create", "uri" to "file:///n.py"),
        mapOf("textDocument" to mapOf("uri" to u, "version" to null), "edits" to listOf(mapOf("range" to rangeMap(0, 0, 0, 1), "newText" to "Z"))))))!!
    check("5 text edits kept next to a resource op", mixed.changes[u]!!.size == 1 && mixed.unsupported.size == 1 && mixed.versions[u] == null)
    check("5 plain WorkspaceEdit has no flags", WorkspaceEdit(mapOf(u to emptyList())).unsupported.isEmpty())
    check("5 renamePlan refuses unsupported", LspFeatures.renamePlan(rc, u).unsupported.size == 1)

    // 6 same-position order
    check("6 inserts keep array order", LspFeatures.applyEdits("x", listOf(LspTextEdit(rg(0, 0, 0, 0), "A"), LspTextEdit(rg(0, 0, 0, 0), "B"))) == "ABx")
    check("6 insert then replace same start", LspFeatures.applyEdits("ab", listOf(LspTextEdit(rg(0, 1, 0, 1), "1"), LspTextEdit(rg(0, 1, 0, 2), "Z"))) == "a1Z")
    check("6 three inserts", LspFeatures.applyEdits("", listOf("A", "B", "C").map { LspTextEdit(rg(0, 0, 0, 0), it) }) == "ABC")
    check("6 out of order different positions", LspFeatures.applyEdits("abc", listOf(LspTextEdit(rg(0, 2, 0, 3), "Z"), LspTextEdit(rg(0, 0, 0, 1), "Y"))) == "YbZ")
    check("6 CRLF doc edits", LspFeatures.applyEdits("a\r\nb\r\n", listOf(LspTextEdit(rg(1, 0, 1, 1), "X"))) == "a\r\nX\r\n")

    // 7 popup
    val it1 = CompletionItem("foobar", 6, null, null, "foobar", false, null, null, null, null)
    check("7 popup replace end clamped", LspFeatures.popup(listOf(it1), "fo", 0, 5).first().replace.end.character == 2)
    check("7 popup normal range", LspFeatures.popup(listOf(it1), "  fo", 0, 4).first().replace == rg(0, 2, 0, 4))
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED")
    System.exit(if (fails == 0) 0 else 1)
}
