package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.PipedInputStream
import java.io.PipedOutputStream
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** RED-first: code actions, command resolution via workspace/applyEdit, stale safety. */
fun main() {
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun <T> run(b: suspend () -> T): T { val l = CountDownLatch(1); var o: Result<T>? = null; b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() }); l.await(5, TimeUnit.SECONDS); return o!!.getOrThrow() }
    val u = "file:///a.py"
    val br = LspEditorBridge({ _, _, _, _ -> }, { _, _, _ -> }, { })
    br.open(u, "python", "import os\nx = 1\n")
    var editDuring = false
    var lastParams: Any? = null
    var onApply: ((WorkspaceEdit) -> Unit)? = null
    val rpc = LspRpc { m, p, _ ->
        if (editDuring) br.edit(u, TextChange(1, 0, 1, 0, " "))
        when (m) {
            "textDocument/codeAction" -> { lastParams = p; listOf(
                mapOf("title" to "Remove unused import", "kind" to "quickfix", "isPreferred" to true,
                    "edit" to mapOf("changes" to mapOf(u to listOf(mapOf("range" to mapOf("start" to mapOf("line" to 0, "character" to 0), "end" to mapOf("line" to 1, "character" to 0)), "newText" to ""))))),
                mapOf("title" to "Extract variable", "kind" to "refactor.extract", "command" to mapOf("title" to "Extract variable", "command" to "pylsp_rope.refactor.extract.variable", "arguments" to listOf(1))),
                mapOf("title" to "Legacy cmd", "command" to "legacy.cmd", "arguments" to listOf<Any>()),
            ) }
            "workspace/executeCommand" -> { onApply?.invoke(WorkspaceEdit(mapOf(u to listOf(LspTextEdit(LspRange(LspPosition(1, 0), LspPosition(1, 1)), "y"))))); null }
            else -> null
        }
    }
    val diag = Diagnostic(LspRange(LspPosition(0, 0), LspPosition(0, 9)), 2, "'os' imported but unused", "pyflakes", null)
    val svc = LspCodeActions(rpc, br, { listOf(diag) }) { onApply = it }
    val range = LspRange(LspPosition(0, 0), LspPosition(0, 9))
    val actsRes = run { svc.actions(u, range) }
    check("a server answer comes back as Actions", actsRes is CodeActionResult.Actions)
    val acts = (actsRes as CodeActionResult.Actions).actions
    check("3 actions parsed", acts.size == 3)
    check("fields", acts[0].title == "Remove unused import" && acts[0].kind == "quickfix" && acts[0].isPreferred && acts[0].edit != null)
    check("command-only parsed", acts[1].edit == null && acts[1].command?.command == "pylsp_rope.refactor.extract.variable" && acts[2].command?.command == "legacy.cmd" && acts[2].kind == null)
    check("context diagnostics sent", (lastParams as Map<*, *>)["context"].toString().contains("imported but unused"))
    check("quickfix filter", (run { svc.actions(u, range, onlyKinds = listOf("quickfix")) } as CodeActionResult.Actions).actions.map { it.title } == listOf("Remove unused import"))
    check("preferred first", (run { svc.actions(u, range) } as CodeActionResult.Actions).actions[0].isPreferred)
    // apply: direct edit
    val e1 = run { svc.resolveEdit(u, acts[0]) }
    check("apply direct edit", e1 != null && LspFeatures.applyEdits("import os\nx = 1\n", e1.changes[u]!!) == "x = 1\n")
    // apply: command -> server sends workspace/applyEdit during executeCommand
    val e2 = run { svc.resolveEdit(u, acts[1]) }
    check("apply command via applyEdit", e2 != null && LspFeatures.applyEdits("import os\nx = 1\n", e2.changes[u]!!) == "import os\ny = 1\n")
    // stale
    editDuring = true
    check("stale actions -> None", run { svc.actions(u, range) } == CodeActionResult.None)
    check("stale resolve -> null", run { svc.resolveEdit(u, acts[1]) } == null)
    editDuring = false

    // an action carrying an edit AND a command: both effects, not just no-throw (LSP: edit first, then the command)
    var bothCommand: String? = null
    var bothCollector: ((WorkspaceEdit) -> Unit)? = null
    val bothRpc = LspRpc { m, p, _ ->
        when (m) {
            "textDocument/codeAction" -> listOf(mapOf(
                "title" to "Both", "kind" to "quickfix",
                "edit" to mapOf("changes" to mapOf(u to listOf(mapOf(
                    "range" to mapOf("start" to mapOf("line" to 0, "character" to 0), "end" to mapOf("line" to 0, "character" to 1)),
                    "newText" to "Z")))),
                "command" to mapOf("title" to "Both", "command" to "both.cmd", "arguments" to listOf<Any>()),
            ))
            "workspace/executeCommand" -> {
                bothCommand = (p as Map<*, *>)["command"] as String
                bothCollector?.invoke(WorkspaceEdit(mapOf(u to listOf(LspTextEdit(LspRange(LspPosition(1, 0), LspPosition(1, 1)), "y")))))
                null
            }
            else -> null
        }
    }
    val bothSvc = LspCodeActions(bothRpc, br, { listOf(diag) }) { bothCollector = it }
    val bothAct = (run { bothSvc.actions(u, range) } as CodeActionResult.Actions).actions.first()
    val bothEdit = run { bothSvc.resolveEdit(u, bothAct) }
    val bothText = bothEdit?.changes?.get(u)?.let { LspFeatures.applyEdits("import os\nx = 1\n", it) }
    println("edit+command result: " + bothText?.replace("\n", "\\n") + " commandRan=" + bothCommand)
    check("edit+command: the command ran", bothCommand == "both.cmd")
    check("edit+command: both edits land (the action's and the one the command produced)",
        bothText != null && bothText.startsWith("Z") && bothText.contains("y = 1"))

    // the three outcomes must stay distinguishable
    val emptyRes = run { LspCodeActions(LspRpc { _, _, _ -> emptyList<Any>() }, br, { listOf(diag) }).actions(u, range) }
    check("empty list from the server -> None, not Failed", emptyRes == CodeActionResult.None)
    val failRes = run { LspCodeActions(LspRpc { _, _, _ -> throw RuntimeException("server exploded") }, br, { listOf(diag) }).actions(u, range) }
    check("rpc error -> Failed carrying the message", failRes is CodeActionResult.Failed && failRes.message.contains("server exploded"))
    val filteredOut = run { svc.actions(u, range, onlyKinds = listOf("source.organizeImports")) }
    check("nothing left after the kind filter -> None", filteredOut == CodeActionResult.None)

    // transport: intercepts workspace/applyEdit server request, answers applied:true, hides it from the client
    val toClient = PipedOutputStream(); val fromServer = PipedInputStream(toClient, 1 shl 16)
    val out = ByteArrayOutputStream()
    var applied: WorkspaceEdit? = null
    val inner = object : LspTransport { override val input = fromServer; override val output = out; override fun close() {} }
    val t = ApplyEditTransport(inner) { applied = it; true }
    LspFraming.write(toClient, """{"jsonrpc":"2.0","id":9,"method":"workspace/applyEdit","params":{"edit":{"changes":{"file:///a.py":[{"range":{"start":{"line":0,"character":0},"end":{"line":0,"character":1}},"newText":"Z"}]}}}}""")
    LspFraming.write(toClient, """{"jsonrpc":"2.0","method":"window/logMessage","params":{}}""")
    toClient.close()
    val seen = ArrayList<String>()
    while (true) { val m = LspFraming.read(t.input) ?: break; seen.add(m) }
    // regression: pylsp escapes slashes ("workspace\\/applyEdit") in its JSON output
    run {
        val o2 = PipedOutputStream(); val i2 = PipedInputStream(o2, 1 shl 16); val out2 = ByteArrayOutputStream(); var got2: WorkspaceEdit? = null
        val t2 = ApplyEditTransport(object : LspTransport { override val input = i2; override val output = out2; override fun close() {} }) { got2 = it; true }
        LspFraming.write(o2, "{\"jsonrpc\": \"2.0\", \"id\": \"abc-1\", \"method\": \"workspace\\/applyEdit\", \"params\": {\"edit\": {\"changes\": {\"file:\\/\\/\\/a.py\": [{\"range\": {\"start\": {\"line\": 0, \"character\": 0}, \"end\": {\"line\": 0, \"character\": 0}}, \"newText\": \"Q\"}]}}}}")
        o2.close()
        val seen2 = ArrayList<String>(); while (true) { val m = LspFraming.read(t2.input) ?: break; seen2.add(m) }
        check("escaped-slash applyEdit (real pylsp wire format) captured, string id answered", seen2.isEmpty() && got2?.changes?.get("file:///a.py")?.size == 1 && String(out2.toByteArray()).contains("\"id\":\"abc-1\""))
    }
    check("applyEdit hidden from client", seen.size == 1 && seen[0].contains("logMessage"))
    check("applyEdit captured", applied?.changes?.get("file:///a.py")?.firstOrNull()?.newText == "Z")
    val resp = String(out.toByteArray())
    check("applyEdit answered applied:true id 9", resp.contains("\"id\":9") && resp.contains("\"applied\":true"))
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED"); System.exit(if (fails == 0) 0 else 1)
}
