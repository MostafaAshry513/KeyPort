package app.keyport.ide

/** RED-first test for LspEditorBridge. Run main(); non-zero exit on failure. */
fun main() {
    var fails = 0
    fun check(n: String, ok: Boolean) { println((if (ok) "PASS " else "FAIL ") + n); if (!ok) fails++ }
    val sent = ArrayList<String>()
    val b = LspEditorBridge(
        openDoc = { uri, _, v, _ -> sent.add("open $uri $v") },
        changeDoc = { uri, v, ch -> sent.add("change $uri $v ${ch.size}") },
        closeDoc = { uri -> sent.add("close $uri") },
    )
    val u = "file:///a.py"
    b.open(u, "python", "abc\ndef")
    b.edit(u, TextChange(0, 3, 0, 3, "d"))
    b.edit(u, TextChange(1, 0, 1, 0, "x"))
    check("versions increase", sent == listOf("open $u 1", "change $u 2 1", "change $u 3 1"))
    check("text mirrored", b.text(u) == "abcd\nxdef")
    // diagnostics -> per line, sorted by severity
    val got = HashMap<Int, List<Diagnostic>>()
    b.onLineDiagnostics = { _, m -> got.clear(); got.putAll(m) }
    fun d(l: Int, sev: Int, msg: String) = Diagnostic(LspRange(LspPosition(l, 0), LspPosition(l, 2)), sev, msg, null, null)
    b.handleDiagnostics(u, listOf(d(1, 2, "w"), d(1, 1, "e"), d(0, 3, "i")))
    check("diag grouped", got.keys == setOf(0, 1) && got[1]!!.map { it.message } == listOf("e", "w"))
    check("worst severity", b.worstSeverity(u, 1) == 1 && b.worstSeverity(u, 5) == 0)
    // popup from items with current text
    val items = listOf(CompletionItem("abcdef", 3, null, null, "abcdef", false, null, null, null, null), CompletionItem("zz", 3, null, null, "zz", false, null, null, null, null))
    val pop = b.popup(u, items, 0, 4)
    check("popup uses mirrored line", pop.map { it.label } == listOf("abcdef") && pop[0].replace.start.character == 0)
    // edit trigger decision
    check("trigger on dot", LspEditorBridge.shouldTrigger("os.", 3))
    check("trigger on ident", LspEditorBridge.shouldTrigger("pri", 3))
    check("no trigger on space", !LspEditorBridge.shouldTrigger("a ", 2))
    b.close(u)
    check("close", sent.last() == "close $u" && b.text(u) == null)
    println(if (fails == 0) "ALL PASSED" else "$fails FAILED"); System.exit(if (fails == 0) 0 else 1)
}
