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
        if (run() > 0) System.exit(1)
    }

    /**
     * Runs every check and returns how many failed. [main] turns that into an exit code, and the junit wrapper
     * calls this directly so the build runs these checks without a process exit taking the test worker down.
     */
    fun run(): Int {
        pass = 0; fail = 0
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
            val pending = shown.items.singleOrNull() as? MdItem.Pending
            check("firstPreviewNotBlank: it shows the top of the document",
                pending?.lines?.firstOrNull() == "# Title line", { "rows=${shown.items}" })
        }

        // ------------------------------------------------ a re-preview keeps what is on screen
        run {
            val neverRuns = Executor { }
            val previous = MdDisplay(listOf(MdItem.Para(listOf(MdPiece("already on screen")))))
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
                check("asyncModelMatchesSync[$i]", got?.items == expected) { "\n  got:      ${got?.items}\n  expected: $expected" }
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
            val pending = shown.items.singleOrNull() as? MdItem.Pending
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
            // through the block parser, the path the preview uses, not parseInline
            fun texts(s: String) = MdFlatten.display(Markdown.parse(s)).filterIsInstance<MdItem.Para>()
                .flatMap { it.pieces }.map { it.text }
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

        // ------------------------------------------------ the model is flat, so the pane can be lazy
        run {
            val items = MdFlatten.display(Markdown.parse("before\n\n> - outer\n>   - inner\n>\n> tail\n\nafter\n"))
            val depths = items.map { it.depth }
            check("flatModelHasNoNesting: quote content sits at depth 1", depths.contains(1), { "$items" })
            check("flatModelHasNoNesting: nested list sits deeper", depths.contains(2), { "depths=$depths" })
            check("flatModelHasNoNesting: quoted items are marked as quoted", items.any { it.quote })
            check("flatModelHasNoNesting: nothing outside the quote is marked", items.any { !it.quote } || items.isEmpty())
        }

        // ------------------------------------------------ code blocks are sliced, not one tall item
        run {
            val code = (1..500).joinToString("\n") { "line $it" }
            val items = MdFlatten.display(Markdown.parse("```kotlin\n$code\n```\n"))
            val chunks = items.filterIsInstance<MdItem.Code>()
            check("codeIsChunked: 500 lines become ceil(500/40) items", chunks.size == 13, { "chunks=${chunks.size}" })
            check("codeIsChunked: no item holds more than the chunk size",
                chunks.all { it.code.split('\n').size <= MdFlatten.CODE_CHUNK_LINES },
                { "${chunks.map { it.code.split('\n').size }}" })
            check("codeIsChunked: only the first opens and only the last closes",
                chunks.first().opensBlock && !chunks.first().closesBlock &&
                    chunks.last().closesBlock && !chunks.last().opensBlock &&
                    chunks.drop(1).dropLast(1).all { !it.opensBlock && !it.closesBlock })
            check("codeIsChunked: the slices reproduce the block exactly",
                chunks.joinToString("\n") { it.code } == code)
        }

        // ------------------------------------------------ a table is one item per drawn row
        run {
            val items = MdFlatten.display(Markdown.parse("| a | b |\n|---|---|\n| 1 | 2 |\n| 3 | 4 |\n"))
            val rows = items.filterIsInstance<MdItem.TableRow>()
            check("tableIsOneItemPerRow: header plus two rows", rows.size == 3, { "rows=${rows.size}" })
            check("tableIsOneItemPerRow: the first is the header", rows.firstOrNull()?.header == true)
        }

        // ------------------------------------------------ flattening loses no text, in order
        run {
            val docs = listOf(
                "# h\n\npara **b** `c`\n\n> q1\n> q2\n\n- a\n- b\n  - c\n\n1. one\n2. two\n",
                "| a | b |\n|---|---|\n| 1 | 2 |\n\n---\n\n```py\nx=1\ny=2\n```\n",
                doc(12_000),
            )
            for ((i, text) in docs.withIndex()) {
                val expected = oracleText(Markdown.parse(text))
                val got = MdFlatten.display(Markdown.parse(text)).joinToString("") { itemText(it) }
                check("flatTextMatchesDocument[$i]", got.replace(" ", "") == expected.replace(" ", ""),
                    { "\n  got:      ${got.take(300)}\n  expected: ${expected.take(300)}" })
            }
        }

        // ------------------------------------------------ the model of a big document stays small
        run {
            val big = doc(330_000)
            val blocks = Markdown.parse(big)
            System.gc(); Thread.sleep(120)
            val before = Runtime.getRuntime().let { it.totalMemory() - it.freeMemory() }
            val items = MdFlatten.display(blocks)
            System.gc(); Thread.sleep(120)
            val after = Runtime.getRuntime().let { it.totalMemory() - it.freeMemory() }
            val mb = (after - before) / (1024 * 1024)
            check("bigModelIsSmall: 330 KB document is a few thousand items", items.size in 1..40_000, { "items=${items.size}" })
            check("bigModelIsSmall: the model is tens of MB at most, not hundreds", mb < 40, { "${mb} MB" })
            println("  model of 330 KB: ${items.size} items, ${mb} MB")
        }

        // ------------------------------------------------ the head path paints before the rest is read
        run {
            val direct = Executor { it.run() }
            val events = ArrayList<String>()
            val loader = MdPreview.Loader(executor = direct, mainPost = { it.run() })
            val shown = loader.loadHead(doc(4000), null,
                onHead = { events.add("head:${it.items.size}") },
                onReady = { events.add("ready:${it.items.size}") })
            check("head path shows a stand-in straight away", shown.placeholder)
            check("head path delivers the head before the whole document",
                events.size == 2 && events[0].startsWith("head:") && events[1].startsWith("ready:"), { "$events" })
            val headItems = events.getOrNull(0)?.removePrefix("head:")?.toIntOrNull() ?: -1
            val readyItems = events.getOrNull(1)?.removePrefix("ready:")?.toIntOrNull() ?: -1
            check("head path paints something", headItems > 0, { "$events" })
            check("head path paints less than the whole document", headItems < readyItems, { "$events" })
        }
        run {
            // the finished model has to be exactly what a whole-document render would have produced
            val direct = Executor { it.run() }
            var ready: MdDisplay? = null
            MdPreview.Loader(executor = direct, mainPost = { it.run() })
                .loadHead(doc(120), null, onHead = { }, onReady = { ready = it })
            val whole = MdDisplay(MdFlatten.display(Markdown.parse(doc(120))))
            check("head path ends on the whole document", ready?.items == whole.items) {
                "\n  got ${ready?.items?.size} items, expected ${whole.items.size}"
            }
        }
        run {
            // a head from a superseded load must never reach the pane
            val queued = ArrayList<Runnable>()
            val loader = MdPreview.Loader(executor = Executor { it.run() }, mainPost = { queued.add(it) })
            var heads = 0
            loader.loadHead(doc(200), null, onHead = { heads++ }, onReady = { })
            loader.loadHead(doc(200, "Other"), null, onHead = { heads++ }, onReady = { })
            queued.forEach { it.run() }
            check("a superseded head is dropped", heads == 1, { "$heads heads delivered" })
        }
        println("MdPreviewTest: $pass passed, $fail failed")
        return fail
    }


    /** Independent recursive walk of the parsed model, used as the oracle for the flat model. */
    private fun oracleText(blocks: List<MdBlock>): String {
        val sb = StringBuilder()
        fun spans(l: List<MdSpan>) {
            for (s in l) when (s) {
                is MdSpan.Text -> sb.append(s.text)
                is MdSpan.Code -> sb.append(s.text)
                is MdSpan.Bold -> spans(s.children)
                is MdSpan.Italic -> spans(s.children)
                is MdSpan.Strike -> spans(s.children)
                is MdSpan.Link -> spans(s.children)
                is MdSpan.Image -> sb.append("[image: ${s.alt}]")
                is MdSpan.LineBreak -> sb.append(if (s.hard) "\n" else " ")
            }
        }
        fun walk(bs: List<MdBlock>) {
            for (b in bs) when (b) {
                is MdBlock.Heading -> spans(b.spans)
                is MdBlock.Paragraph -> spans(b.spans)
                is MdBlock.CodeBlock -> sb.append(b.code)
                is MdBlock.BlockQuote -> walk(b.blocks)
                is MdBlock.ListBlock -> for (i in b.items) walk(i.blocks)
                is MdBlock.Table -> { for (h in b.header) spans(h); for (r in b.rows) for (c in r) spans(c) }
                is MdBlock.ThematicBreak -> {}
            }
        }
        walk(blocks)
        return sb.toString()
    }

    private fun firstText(d: MdDisplay): String {
        for (it in d.items) {
            val t = itemText(it)
            if (t.isNotEmpty()) return t
        }
        return ""
    }

    private fun itemText(it: MdItem): String = when (it) {
        is MdItem.Heading -> flat(it.pieces)
        is MdItem.Para -> flat(it.pieces)
        is MdItem.Code -> it.code
        is MdItem.Bullet -> flat(it.pieces)
        is MdItem.TableRow -> it.cells.joinToString("") { c -> flat(c) }
        is MdItem.Pending -> it.lines.firstOrNull() ?: ""
        is MdItem.Rule -> ""
    }

    private fun flat(pieces: List<MdPiece>): String = pieces.joinToString("") { it.text }
}
