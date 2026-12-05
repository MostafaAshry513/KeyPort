package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * E2E for code actions against a real pylsp + pylsp-rope (rope, pyflakes installed).
 * Args: port, [python dir holding keyport_pylsp.py]. Starts the server itself so it can kill it for the crash test.
 * Covers: real quickfixes, the empty result, the command -> workspace/applyEdit path, a command that yields no edit,
 * a timed-out request and a crashed server.
 */
fun main(args: Array<String>) {
    val port = args[0].toInt()
    val pyDir = args.getOrElse(1) { "/tmp/KeyPort/app/src/main/python" }
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    fun <T> run(b: suspend () -> T): T {
        val l = CountDownLatch(1); var o: Result<T>? = null
        b.startCoroutine(Continuation(EmptyCoroutineContext) { o = it; l.countDown() })
        l.await(15, TimeUnit.SECONDS)
        return o!!.getOrThrow()
    }

    // rope only computes edits for a file that exists on disk inside the server's root
    val root = File("/tmp/ca_e2e_root").also { it.mkdirs() }
    val src = "import os\n\n\ndef add(a, b):\n    return a + b\n\n\nvalue = undefined_name\n"
    val file = File(root, "sample.py").also { it.writeText(src) }

    val server = ProcessBuilder("python3", "-c",
        "import sys; sys.path.insert(0, '$pyDir'); import keyport_pylsp; keyport_pylsp.serve($port)")
        .redirectErrorStream(true).start()
    Thread.sleep(3000)

    val raw = ByteArrayOutputStream()
    var br: LspEditorBridge? = null
    var svc: LspCodeActions? = null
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
        val sg = StaleGuardTransport(tee) { br?.version(it) }
        ApplyEditTransport(sg) { e -> svc?.applyEditHandler?.invoke(e) ?: false }
    }, "file:///tmp/ca_e2e_root")
    val bridge = LspEditorBridge(c::didOpen, c::didChange, c::didClose)
    br = bridge
    c.onDiagnostics = { u, l -> bridge.handleDiagnostics(u, l) }
    val actions = LspCodeActions(c.asRpc(), bridge, c::diagnosticsFor)
    svc = actions

    check("server started", c.start())
    val uri = "file:///tmp/ca_e2e_root/sample.py"
    bridge.open(uri, "python", src)
    Thread.sleep(3500)
    val diags = c.diagnosticsFor(uri)
    println("diagnostics: " + diags.map { "${it.range.start.line}:${it.range.start.character}-${it.range.end.character} ${it.message}" })
    check("undefined-name diagnostic arrived", diags.any { it.message.contains("undefined name") })
    val diag = diags.first { it.message.contains("undefined name") }

    // 1. real actions at a position that genuinely has quick fixes
    val actsRes = run { actions.actions(uri, diag.range) }
    check("real server answer comes back as Actions", actsRes is CodeActionResult.Actions)
    val acts = (actsRes as? CodeActionResult.Actions)?.actions ?: emptyList()
    println("actions at the undefined name: ${acts.size}")
    acts.forEach { println("  - '${it.title}' kind=${it.kind} preferred=${it.isPreferred} inlineEdit=${it.edit != null} command=${it.command?.command}") }
    check("real quickfixes returned for an undefined name", acts.isNotEmpty())
    check("at least one quickfix kind", acts.any { it.isQuickFix })
    check("pylsp+rope is command-only: no action carries an inline edit", acts.none { it.edit != null })
    check("every action has a command to run", acts.all { it.command != null })

    // 2. the client-side kind filter (pylsp ignores context.only)
    val qf = (run { actions.actions(uri, diag.range, onlyKinds = listOf("quickfix")) } as CodeActionResult.Actions).actions
    println("quickfix-only filter: ${qf.size} of ${acts.size}: " + qf.map { it.title })
    check("quickfix filter returns only quickfix kinds", qf.isNotEmpty() && qf.all { it.kind?.startsWith("quickfix") == true })

    // 3. positions with nothing to offer. pylsp+rope answers refactors for any range in a python file (a blank line
    //    still gives 11 actions), so the empty cases are: a kind filter that matches nothing, a non-python document,
    //    and a literal [] from the server.
    val noneQf = run { actions.actions(uri, LspRange(LspPosition(4, 4), LspPosition(4, 4)), onlyKinds = listOf("quickfix")) }
    println("quickfixes at a clean position: $noneQf")
    check("no quickfix at a clean position -> None (not an empty list, not a failure)", noneQf == CodeActionResult.None)
    val txtUri = "file:///tmp/ca_e2e_root/notes.txt"
    File(root, "notes.txt").writeText("hello\n")
    bridge.open(txtUri, "text", "hello\n")
    Thread.sleep(1200)
    val none = run { actions.actions(txtUri, LspRange(LspPosition(0, 0), LspPosition(0, 0))) }
    println("actions on a non-python document: $none (this server answers code actions for any document, so a real [] is unreachable)")
    check("non-python document: Actions, not a failure", none is CodeActionResult.Actions)
    val emptySvc = LspCodeActions(LspRpc { _, _, _ -> emptyList<Any>() }, bridge, { emptyList() })
    check("a literal [] from the server is None, not a failure", run { emptySvc.actions(uri, diag.range) } == CodeActionResult.None)

    // 4. command-only action: the edit arrives as workspace/applyEdit while executeCommand runs
    val gen = acts.firstOrNull { it.command?.command?.contains("quickfix.generate") == true } ?: acts.first { it.command != null }
    println("chosen action: '${gen.title}' -> ${gen.command?.command} args=${gen.command?.arguments}")
    val edit = run { actions.resolveEdit(uri, gen) }
    println("resolved edit: " + edit?.changes?.mapValues { (_, v) -> v.map { "${it.range.start.line}:${it.range.start.character}-${it.range.end.character} '${it.newText}'" } })
    check("command-only action resolved to an edit through workspace/applyEdit", edit != null && edit.changes.isNotEmpty())
    val before = bridge.text(uri)!!
    val after = edit?.changes?.get(uri)?.let { LspFeatures.applyEdits(before, it) }
    println("--- before ---\n$before--- after ---\n$after")
    check("edit applies to the buffer through the same applyEdits path", after != null && after != before)

    // 5. a command that produces no edit must leave the buffer alone (no half-application)
    val textAfter = bridge.text(uri)!!
    val bogus = CodeAction("No-op", null, false, null, LspCommand("No-op", "keyport.does.not.exist", emptyList()), bridge.version(uri))
    val noEdit = run { actions.resolveEdit(uri, bogus) }
    check("command with no resulting edit -> null and an untouched buffer", noEdit == null && bridge.text(uri) == textAfter)

    // 6. an action that carries both an edit and a command (spec: apply the edit, then run the command)
    var commandRan = false
    var bothCollector: ((WorkspaceEdit) -> Unit)? = null
    val bothRpc = LspRpc { m, _, _ ->
        if (m == "workspace/executeCommand") {
            commandRan = true
            bothCollector?.invoke(WorkspaceEdit(mapOf(uri to listOf(LspTextEdit(LspRange(LspPosition(0, 0), LspPosition(0, 0)), "##")))))
            null
        }
        else listOf(mapOf("title" to "Both", "kind" to "quickfix",
            "edit" to mapOf("changes" to mapOf(uri to listOf(mapOf("range" to mapOf("start" to mapOf("line" to 0, "character" to 0), "end" to mapOf("line" to 0, "character" to 0)), "newText" to "#")))),
            "command" to mapOf("title" to "Both", "command" to "both.cmd", "arguments" to listOf<Any>())))
    }
    val bothSvc = LspCodeActions(bothRpc, bridge, { emptyList() }) { bothCollector = it }
    val bothActs = (run { bothSvc.actions(uri, diag.range) } as CodeActionResult.Actions).actions
    val bothEdit = run { bothSvc.resolveEdit(uri, bothActs.first()) }
    println("action with edit+command: edit=${bothEdit != null} commandRan=$commandRan")
    check("action with an edit and a command applies the edit", bothEdit != null)
    check("action with an edit and a command also runs the command (spec)", commandRan)
    check("edit+command: the command's own edit is merged, not dropped", bothEdit?.changes?.get(uri)?.size == 2)

    // 7. timed-out request: empty list, and it returns instead of hanging
    val slow = LspCodeActions(LspRpc { _, _, _ -> Thread.sleep(700); throw RuntimeException("Timeout: textDocument/codeAction") }, bridge, { emptyList() })
    val t0 = System.currentTimeMillis()
    val slowActs = run { slow.actions(uri, diag.range) }
    val slowMs = System.currentTimeMillis() - t0
    println("timed-out codeAction returned in $slowMs ms -> $slowActs")
    check("timed-out request is Failed with the message, no hang",
        slowActs is CodeActionResult.Failed && slowActs.message.contains("Timeout") && slowMs < 5000)
    val slowEdit = run { slow.resolveEdit(uri, gen) }
    check("timed-out command returns null, no hang", slowEdit == null)

    // 8. crashed server
    val diskBefore = file.readText()
    server.destroyForcibly()
    Thread.sleep(800)
    val t1 = System.currentTimeMillis()
    val deadActs = run { actions.actions(uri, diag.range) }
    val deadMs = System.currentTimeMillis() - t1
    println("after the server was killed: codeAction returned in $deadMs ms -> $deadActs")
    check("crashed server is Failed (not None), no hang", deadActs is CodeActionResult.Failed && deadMs < 8000)
    val t2 = System.currentTimeMillis()
    val deadEdit = run { actions.resolveEdit(uri, gen) }
    val deadEditMs = System.currentTimeMillis() - t2
    check("crashed server: resolveEdit null, no hang", deadEdit == null && deadEditMs < 8000)
    println("crashed resolveEdit took $deadEditMs ms")

    // 9. what the server actually said
    val rawText = String(raw.toByteArray(), Charsets.UTF_8)
    val segs = rawText.split(Regex("Content-Length: \\d+\\r\\n(?:[^\\r\\n]+\\r\\n)*\\r\\n"))
    println("RAW codeAction response with the actions (server -> client):")
    segs.firstOrNull { it.contains("Extract method") }?.let { println(it.take(1400)) }
    println("RAW workspace/applyEdit from the server:")
    segs.firstOrNull { it.contains("applyEdit") && it.contains("\"method\"") }?.let { println(it.take(900)) }
    check("server did not rewrite the file on disk behind the client", file.readText() == diskBefore)

    c.stop()
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED")
    System.exit(if (fails == 0) 0 else 1)
}
