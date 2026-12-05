package app.keyport.ide

import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Plain-JVM tests, no junit. Run: MdPreviewTest.main
 *
 * The change exists for two properties, so those two are checked twice: once against
 * [SyncPreviewLoader], which is exactly what showPreview did before (parse and flatten on the
 * calling thread, last writer wins), where they must FAIL, and once against the real
 * [MdPreview.Loader], where they must pass. The failing half is asserted, not just observed, so the
 * suite stays green while still proving the checks would catch a regression to the old shape.
 */
object MdPreviewTest {
    private var pass = 0
    private var fail = 0
    private fun check(name: String, cond: Boolean, info: () -> String = { "" }) {
        if (cond) pass++ else { fail++; println("FAIL: $name ${info()}") }
    }

    /** showPreview as it was: `preview = Markdown.parse(text)` on the thread that asked. */
    private class SyncPreviewLoader : MdPreviewLoader {
        var parseThread: Thread? = null
        override fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay {
            val model = MdDisplay(MdFlatten.display(Markdown.parse(text)))
            parseThread = Thread.currentThread()
            onReady(model)
            return model
        }
        override fun cancel() {}
    }

    private fun doc(bytes: Int, marker: String = "Section"): String {
        val sb = StringBuilder()
        var i = 0
        while (sb.length < bytes) {
            sb.append("## $marker $i\n\nprose with **bold** and `code` and a [link](https://e.com/$i)\n\n- one\n- two\n\n")
            i++
        }
        return sb.toString()
    }

    /** Runs the posted runnable inline: the "UI thread" is then whichever thread posts. */
    private fun inline(): (Runnable) -> Unit = { it.run() }

    private fun await(l: CountDownLatch, ms: Long = 5000): Boolean = l.await(ms, TimeUnit.MILLISECONDS)
    private fun shutdown(e: ExecutorService) { e.shutdownNow() }

    /**
     * The two required checks, as name -> passed.
     *
     * [gate] is held by the first document's parse, so the first render really is still in flight when
     * the second preview is asked for; without it both renders would be legitimately current when they
     * finish and the check would prove nothing.
     */
    private fun requiredChecks(
        caller: Thread,
        loader: MdPreviewLoader,
        parseThread: (() -> Thread?)? = null,
        gate: CountDownLatch? = null,
    ): Map<String, Boolean> {
        val results = LinkedHashMap<String, Boolean>()

        // 1. the parse must not run on the thread that asked for the preview
        var deliveredThread: Thread? = null
        val done = CountDownLatch(1)
        loader.load(doc(4000), null) { deliveredThread = Thread.currentThread(); done.countDown() }
        await(done)
        val parsed = parseThread?.invoke()
        results["parseNotOnCallingThread"] = parsed != null && parsed !== caller && deliveredThread !== parsed

        // 2. a render that a newer preview superseded must be dropped
        val applied = Collections.synchronizedList(ArrayList<String>())
        loader.load(doc(2000, "Alpha"), null) { applied.add(firstText(it)) }
        Thread.sleep(if (gate != null) 120 else 60)
        loader.load(doc(2000, "Beta"), null) { applied.add(firstText(it)) }
        val deadline = System.currentTimeMillis() + 5000
        while (applied.isEmpty() && System.currentTimeMillis() < deadline) Thread.sleep(10)
        Thread.sleep(250)   // a superseded result must not arrive late either
        results["supersededRenderDiscarded"] = applied.size == 1 && applied[0].contains("Beta")
        return results
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val caller = Thread.currentThread()

        // ------------------------------------------------ red: the shape this replaces must fail both
        run {
            val sync = SyncPreviewLoader()
            val old = requiredChecks(caller, sync, { sync.parseThread })
            check("red: today's shape parses on the calling thread (so the check has teeth)",
                old["parseNotOnCallingThread"] == false, { "$old" })
            check("red: today's shape applies a superseded render (so the check has teeth)",
                old["supersededRenderDiscarded"] == false, { "$old" })
        }

        // ------------------------------------------------ green: the loader must pass both
        run {
            val exec = Executors.newFixedThreadPool(2)
            val ui = Executors.newSingleThreadExecutor()
            val gate = CountDownLatch(1)
            var parseThread: Thread? = null
            val loader = MdPreview.Loader(
                executor = exec,
                parse = { s ->
                    parseThread = Thread.currentThread()
                    // only the superseded pair touches the gate; the parse check's document must not open it
                    if (s.contains("Alpha")) gate.await(5, TimeUnit.SECONDS)
                    else if (s.contains("Beta")) gate.countDown()
                    Markdown.parse(s)
                },
                mainPost = { r -> ui.execute(r) },
            )
            val now = requiredChecks(caller, loader, { parseThread }, gate)
            check("parseNotOnCallingThread: parse off the calling thread, delivered on the hop",
                now["parseNotOnCallingThread"] == true, { "$now" })
            check("supersededRenderDiscarded: only the newer render applied",
                now["supersededRenderDiscarded"] == true, { "$now" })
            shutdown(exec); shutdown(ui)
        }

        // ------------------------------------------------ the first preview is not blank
        run {
            val neverRuns = Executor { }
            var delivered = 0
            val loader = MdPreview.Loader(executor = neverRuns, mainPost = inline())
            val shown = loader.load("# Title line\n\nsecond line\nthird", null) { delivered++ }
            check("firstPreviewNotBlank: a model is returned before any parse runs", delivered == 0)
            check("firstPreviewNotBlank: it is marked as the stand-in", shown.placeholder)
            val pending = shown.rows.singleOrNull() as? MdRow.Pending
            check("firstPreviewNotBlank: it shows the top of the document",
                pending?.lines?.firstOrNull() == "# Title line", { "rows=${shown.rows}" })
        }

        // ------------------------------------------------ a re-preview keeps what is on screen
        run {
            val neverRuns = Executor { }
            val previous = MdDisplay(listOf(MdRow.Para(listOf(MdPiece("already on screen")))))
            val shown = MdPreview.Loader(executor = neverRuns, mainPost = inline()).load(doc(3000), previous) { }
            check("rePreviewKeepsPane: the previous model stays on screen", shown === previous, { "shown=$shown" })
        }

        // ------------------------------------------------ closing the pane drops the in-flight render
        run {
            val exec = Executors.newSingleThreadExecutor()
            val gate = CountDownLatch(1)
            var delivered = 0
            val loader = MdPreview.Loader(executor = exec,
                parse = { s -> gate.await(5, TimeUnit.SECONDS); Markdown.parse(s) }, mainPost = inline())
            loader.load(doc(2000), null) { delivered++ }
            loader.cancel()
            gate.countDown()
            Thread.sleep(400)
            check("cancelDropsInFlight: nothing delivered after cancel", delivered == 0, { "delivered=$delivered" })
            shutdown(exec)
        }

        // ------------------------------------------------ the async model equals the sync one
        run {
            val exec = Executors.newSingleThreadExecutor()
            val loader = MdPreview.Loader(executor = exec, mainPost = inline())
            val docs = listOf(
                "# h1\n\npara **b** *i* `c` [l](u)\n",
                "> quote\n> more\n\n- [x] done\n- [ ] todo\n\n1. one\n2. two\n",
                "| a | b |\n|:--|--:|\n| 1 | 2 |\n\n---\n\n```py\nx=1\n```\n",
                doc(8000),
            )
            for ((i, text) in docs.withIndex()) {
                val expected = MdFlatten.display(Markdown.parse(text))
                var got: MdDisplay? = null
                val done = CountDownLatch(1)
                loader.load(text, null) { got = it; done.countDown() }
                await(done)
                check("asyncModelMatchesSync[$i]", got?.rows == expected) { "\n  got:      ${got?.rows}\n  expected: $expected" }
            }
            shutdown(exec)
        }

        // ------------------------------------------------ a big file does not block the tap
        run {
            val neverRuns = Executor { }
            val loader = MdPreview.Loader(executor = neverRuns, mainPost = inline())
            val big = doc(200_000)
            val t0 = System.nanoTime()
            val shown = loader.load(big, null) { }
            val ms = (System.nanoTime() - t0) / 1_000_000
            check("bigFileTapIsCheap: load() returns in under 20 ms for a 200 KB document", ms < 20, { "took ${ms}ms" })
            val pending = shown.rows.singleOrNull() as? MdRow.Pending
            check("bigFileTapIsCheap: the stand-in is bounded",
                pending != null && pending.lines.size <= MdDisplay.PENDING_LINES &&
                    pending.lines.sumOf { it.length } <= MdDisplay.PENDING_CHARS,
                { "lines=${pending?.lines?.size}" })
        }

        // ------------------------------------------------ a parser that throws
        run {
            val exec = Executors.newSingleThreadExecutor()
            val loader = MdPreview.Loader(executor = exec, parse = { throw IllegalStateException("boom") }, mainPost = inline())
            var got: MdDisplay? = null
            val done = CountDownLatch(1)
            loader.load("# x", null) { got = it; done.countDown() }
            check("parseThrowIsSurfaced: the pane gets a message instead of staying on the stand-in", await(done))
            check("parseThrowIsSurfaced: it is not the placeholder",
                got != null && !got!!.placeholder && firstText(got!!).contains("boom"), { "got=$got" })
            shutdown(exec)
        }

        // ------------------------------------------------ the form a caller writes wires the hop
        // `MdPreview.Loader { runOnUiThread(it) }` must bind the UI hop, not the parser. This block is
        // also the compile-time guard: it does not compile if the hop stops being the last parameter.
        run {
            val ui = Executors.newSingleThreadExecutor()
            var deliveredThread: Thread? = null
            val done = CountDownLatch(1)
            val loader = MdPreview.Loader { r -> ui.execute(r) }
            loader.load("# x", null) { deliveredThread = Thread.currentThread(); done.countDown() }
            check("trailingLambdaIsTheHop: the result arrives", await(done))
            check("trailingLambdaIsTheHop: it arrives on the thread that lambda posts to",
                deliveredThread != null && deliveredThread !== Thread.currentThread(), { "delivered=$deliveredThread" })
            shutdown(ui)
        }

        // ------------------------------------------------ line breaks keep CommonMark meaning
        run {
            fun texts(s: String) = MdFlatten.pieces(Markdown.parseInline(s)).map { it.text }
            check("softBreakIsASpace: a single newline renders as a space", texts("a\nb") == listOf("a", " ", "b"),
                { "${texts("a\nb")}" })
            check("hardBreakTwoSpaces: two trailing spaces still break the line", texts("a  \nb") == listOf("a", "\n", "b"),
                { "${texts("a  \nb")}" })
            check("hardBreakBackslash: a trailing backslash still breaks the line", texts("a\\\nb") == listOf("a", "\n", "b"),
                { "${texts("a\\\nb")}" })
            check("blankLineStartsAParagraph: two paragraphs, not one",
                Markdown.parse("a\n\nb").size == 2, { "${Markdown.parse("a\n\nb")}" })
            check("singleNewlineStaysOneParagraph: still one paragraph",
                Markdown.parse("a\nb").size == 1, { "${Markdown.parse("a\nb")}" })
        }

        println("MdPreviewTest: $pass passed, $fail failed")
        if (fail > 0) System.exit(1)
    }

    private fun firstText(d: MdDisplay): String = fromRows(d.rows) ?: ""

    private fun fromRows(rows: List<MdRow>): String? {
        for (r in rows) {
            when (r) {
                is MdRow.Heading -> { val t = flat(r.pieces); if (t != null) return t }
                is MdRow.Para -> { val t = flat(r.pieces); if (t != null) return t }
                is MdRow.Code -> return r.code
                is MdRow.Quote -> { val t = fromRows(r.rows); if (t != null) return t }
                is MdRow.Bullets -> for (item in r.items) { val t = fromRows(item.rows); if (t != null) return t }
                is MdRow.Table -> { val t = flat(r.header.firstOrNull() ?: emptyList()); if (t != null) return t }
                is MdRow.Pending -> return r.lines.firstOrNull()
                is MdRow.Rule -> {}
            }
        }
        return null
    }

    private fun flat(pieces: List<MdPiece>): String? = pieces.joinToString("") { it.text }.ifEmpty { null }
}
