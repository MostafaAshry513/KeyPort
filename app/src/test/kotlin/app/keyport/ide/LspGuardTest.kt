package app.keyport.ide

import java.io.PipedInputStream
import java.io.PipedOutputStream
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** RED-first tests for stale-version protection. Run main(). */
fun main() {
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(5, TimeUnit.SECONDS); return o!!.getOrThrow() }
    fun transport(input: java.io.InputStream) = object : LspTransport {
        override val input = input
        override val output = java.io.ByteArrayOutputStream()
        override fun close() {}
    }

    // 1. transport filter drops stale publishDiagnostics, passes everything else
    val toClient = PipedOutputStream(); val fromServer = PipedInputStream(toClient, 1 shl 16)
    val versions = mapOf("file:///a.py" to 3)
    val guarded = StaleGuardTransport(transport(fromServer)) { versions[it] }
    fun pub(uri: String, ver: Int?) = LspJson.write(buildMap<String, Any?> {
        put("jsonrpc", "2.0"); put("method", "textDocument/publishDiagnostics")
        put("params", buildMap<String, Any?> { put("uri", uri); put("diagnostics", emptyList<Any>()); if (ver != null) put("version", ver) })
    })
    val msgs = listOf(pub("file:///a.py", 2), pub("file:///a.py", 3), pub("file:///a.py", null), pub("file:///other.py", 1),
        LspJson.write(mapOf("jsonrpc" to "2.0", "id" to 7, "result" to null)))
    msgs.forEach { LspFraming.write(toClient, it) }
    toClient.close()
    val got = ArrayList<String>()
    while (true) { val m = LspFraming.read(guarded.input) ?: break; got.add(m) }
    check("stale dropped, 4 of 5 delivered", got == msgs.drop(1))
    check("dropped counter", guarded.droppedStale == 1)

    // 2. request guard: result discarded if version moved during the call
    val ver = java.util.concurrent.atomic.AtomicInteger(1)
    val g = LspGuard { ver.get() }
    check("fresh result kept", run { g.fresh("u", emptyList<Int>()) { listOf(1) } } == listOf(1))
    check("stale result replaced by default", run { g.fresh("u", emptyList<Int>()) { ver.incrementAndGet(); listOf(1) } }.isEmpty())
    check("null for unknown doc", run { LspGuard { null }.fresh("u", "d") { "x" } } == "d")

    // 3. ABA: close + reopen must not put the document back at a version it already used, or a reply for the OLD
    //    document is accepted as fresh for the new one. (Dev D's probe; Aba.kt scenario 1-3.)
    val abauri = "file:///aba.py"
    val bridge = LspEditorBridge({ _, _, _, _ -> }, { _, _, _ -> }, { _ -> })
    bridge.open(abauri, "python", "x = 1")
    val vBefore = bridge.version(abauri)
    bridge.close(abauri); bridge.open(abauri, "python", "x = 1")
    check("reopen continues the version instead of restarting at 1", bridge.version(abauri) == vBefore!! + 1)
    val abaGuard = LspGuard { bridge.version(it) }
    val abaResult = run { abaGuard.fresh(abauri, emptyList<Int>()) { bridge.close(abauri); bridge.open(abauri, "python", "x = 1"); listOf(99) } }
    check("ABA: reply for a reopened document is stale", abaResult.isEmpty())
    check("version null while the document is closed", run {
        bridge.close(abauri); val v = bridge.version(abauri); bridge.open(abauri, "python", "x = 1"); v == null
    })

    // 4. a corrupt header block must not silently end the stream for every later message
    val to2 = PipedOutputStream(); val from2 = PipedInputStream(to2, 1 shl 16)
    val guarded2 = StaleGuardTransport(transport(from2)) { null }
    to2.write("GARBAGE-NOT-A-HEADER\r\n\r\n".toByteArray()); to2.flush()
    LspFraming.write(to2, LspJson.write(mapOf("jsonrpc" to "2.0", "id" to 1, "result" to null)))
    to2.close()
    val got2 = ArrayList<String>()
    while (true) { val m = LspFraming.read(guarded2.input) ?: break; got2.add(m) }
    check("frame after a corrupt header block is still delivered", got2.size == 1)
    check("corrupt frame counted", guarded2.corruptFrames == 1)
    check("corrupt frame reported", guarded2.lastFrameError != null)
    check("clean EOF is not a failure", guarded2.failure == null)

    // 5. diagnostics from before a reopen are older than the current version, so they are dropped
    val to3 = PipedOutputStream(); val from3 = PipedInputStream(to3, 1 shl 16)
    val u3 = "file:///aba-diag.py"
    val br3 = LspEditorBridge({ _, _, _, _ -> }, { _, _, _ -> }, { _ -> })
    br3.open(u3, "python", "x = 1")
    repeat(2) { br3.edit(u3, TextChange(0, 0, 0, 0, " ")) }   // old instance reaches version 3
    val oldVersion = br3.version(u3)!!
    br3.close(u3); br3.open(u3, "python", "x = 1")            // reopened: continues at 4
    val guarded3 = StaleGuardTransport(transport(from3)) { br3.version(it) }
    LspFraming.write(to3, pub(u3, oldVersion))                 // from the closed instance
    LspFraming.write(to3, pub(u3, br3.version(u3)))            // from the current one
    to3.close()
    val got3 = ArrayList<String>()
    while (true) { val m = LspFraming.read(guarded3.input) ?: break; got3.add(m) }
    check("old instance's diagnostics dropped, current instance's kept", got3 == listOf(pub(u3, br3.version(u3))))

    // 6. formatting: a failed formatter is not reported as "no edits", a moved document is not a failure
    val fakeUri = "file:///fmt.py"
    val fb = LspEditorBridge({ _, _, _, _ -> }, { _, _, _ -> }, { _ -> })
    fb.open(fakeUri, "python", "x=1")
    val noClient = LspClient({ throw IllegalStateException("no transport in this test") })
    val failing = LspFeatures(LspRpc { method, _, _ -> if (method == "textDocument/formatting") throw RuntimeException("formatter exploded") else null })
    val r1 = run { LspEditorActions(noClient, failing, fb).format(fakeUri) }
    check("formatter failure is Failed, not empty edits", r1 is FormatResult.Failed && r1.message.contains("formatter exploded"))
    val clean = LspFeatures(LspRpc { _, _, _ -> emptyList<Any>() })
    val r2 = run { LspEditorActions(noClient, clean, fb).format(fakeUri) }
    check("no changes is Edits(empty)", r2 is FormatResult.Edits && r2.edits.isEmpty())
    val moving = LspFeatures(LspRpc { method, _, _ ->
        if (method == "textDocument/formatting") fb.edit(fakeUri, TextChange(0, 0, 0, 0, " "))   // user types mid-request
        emptyList<Any>()
    })
    val r3 = run { LspEditorActions(noClient, moving, fb).format(fakeUri) }
    check("document moved mid-request is Stale", r3 is FormatResult.Stale)
    var seenOptions: Map<*, *>? = null
    val opts = LspFeatures(LspRpc { method, params, _ ->
        if (method == "textDocument/formatting") seenOptions = (params as Map<*, *>)["options"] as Map<*, *>
        emptyList<Any>()
    })
    run { LspEditorActions(noClient, opts, fb).format(fakeUri, tabSize = 8, insertSpaces = false) }
    check("tab settings are passed through", seenOptions == mapOf("tabSize" to 8, "insertSpaces" to false))

    // 7. a closed document invalidates a workspace edit instead of looking current
    val other = "file:///other.py"
    val we = WorkspaceEdit(mapOf(other to emptyList()), mapOf(other to 7))
    check("closed document is stale", we.isStale { null })
    check("same version is not stale", !we.isStale { 7 })
    check("other version is stale", we.isStale { 8 })

    println(if (fails == 0) "ALL PASSED" else "$fails FAILED"); System.exit(if (fails == 0) 0 else 1)
}
