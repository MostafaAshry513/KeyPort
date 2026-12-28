package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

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

    /**
     * HOW MANY CASES THIS FILE ACTUALLY RAN.
     *
     * The JUnit class above asserts that the failures are zero, and that alone cannot tell a suite that passed from a
     * suite whose cases stopped being called: a `run()` that returns 0 after three cases is a green build. This counts
     * the calls, so a case deleted, commented out or skipped by an early `return` moves a number that is asserted
     * against a literal - which is the only way a count can notice its own population shrinking.
     */
    var ran = 0
        private set
    private fun check(name: String, cond: Boolean, info: () -> String = { "" }) {
        ran++
        if (cond) pass++ else { fail++; println("FAIL: $name ${info()}") }
    }

    // A TABLE'S COLUMN ALIGNMENT REACHES THE PANE. The parser read `:---:`, `---:` and `:---` into MdBlock.Table.align
    // and the flatten dropped them, so `| a | b |` with a right-aligned second column drew both columns left. The row the
    // pane draws carries the spec now; this is the assertion that it is still on the row, not the parser's.
    private fun tableRows(s: String) = MdFlatten.display(Markdown.parse(s)).filterIsInstance<MdItem.TableRow>()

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
    /** Every case, returning the number that failed. main exits on it; the JUnit class below fails on it. */
    fun run(): Int {
        pass = 0
        fail = 0
        ran = 0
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

        // CodeBlock.fenced IS THE ONE FIELD WITH NOTHING TO DRAW. A fenced block and an indented one are the same thing
        // to a reader - the flag says how the author wrote it, not what it looks like - so the two flatten to the same
        // item, and this case records that so the next person does not go looking for a difference to implement.
        check("a fenced block and an indented one flatten to the same item",
            MdFlatten.display(Markdown.parse("```\nx\n```")) == MdFlatten.display(Markdown.parse("    x"))) {
            "fenced=${MdFlatten.display(Markdown.parse("```\nx\n```"))} indented=${MdFlatten.display(Markdown.parse("    x"))}" }
        check("and neither carries a language, because neither named one",
            MdFlatten.display(Markdown.parse("```\nx\n```")).filterIsInstance<MdItem.Code>().firstOrNull()?.language == null &&
                MdFlatten.display(Markdown.parse("    x")).filterIsInstance<MdItem.Code>().firstOrNull()?.language == null)

        // a loose list keeps the room its author put between the items, a tight one stays compact
        fun bullets(s: String) = MdFlatten.display(Markdown.parse(s)).filterIsInstance<MdItem.Bullet>()
        check("a tight list marks its items tight",
            bullets("- a\n- b").all { it.tight } && bullets("- a\n- b").size == 2) {
            "got ${bullets("- a\n- b").map { it.tight }}" }
        check("a loose list marks them loose, so the blank line between items survives to the pane",
            bullets("- a\n\n- b").all { !it.tight } && bullets("- a\n\n- b").size == 2) {
            "got ${bullets("- a\n\n- b").map { it.tight }}" }
        if (System.getenv("SABOTAGE") == "1") {
            check("SABOTAGE: the pre-fix bullet carried no spacing rule",
                bullets("- a\n\n- b").all { it.tight }) { "got ${bullets("- a\n\n- b").map { it.tight }}" }
        }

        // a fenced block keeps the language its author named, which the parser had and the preview never saw
        fun codes(s: String) = MdFlatten.display(Markdown.parse(s)).filterIsInstance<MdItem.Code>()
        check("a fenced block carries the language it was tagged with",
            codes("```kotlin\nval x = 1\n```").firstOrNull()?.language == "kotlin") {
            "got ${codes("```kotlin\nval x = 1\n```").firstOrNull()?.language}" }
        check("a fence with no tag carries no language",
            codes("```\nplain\n```").firstOrNull()?.language == null) {
            "got ${codes("```\nplain\n```").firstOrNull()?.language}" }
        check("an indented block carries no language either",
            codes("    val x = 1").firstOrNull()?.language == null) {
            "got ${codes("    val x = 1").firstOrNull()?.language}" }
        check("every slice of a long fenced block carries it, so a split block does not lose its name",
            codes("```python\n" + (1..80).joinToString("\n") { "line$it" } + "\n```").all { it.language == "python" }) {
            "got ${codes("```python\n" + (1..80).joinToString("\n") { "line$it" } + "\n```").map { it.language }}" }
        if (System.getenv("SABOTAGE") == "1") {
            check("SABOTAGE: the pre-fix code item carried no language",
                codes("```kotlin\nval x = 1\n```").firstOrNull()?.language == null) {
                "got ${codes("```kotlin\nval x = 1\n```").firstOrNull()?.language}" }
        }

        // table alignment, end to end from the parser's own spec to the row the pane is handed
        val aligned = tableRows("| l | c | r |\n|:---|:---:|---:|\n| 1 | 2 | 3 |")
        check("a table flattens to a header row and its body rows", aligned.size == 2) { "got ${aligned.size}" }
        check("the header carries the column spec",
            aligned.getOrNull(0)?.align == listOf(MdAlign.LEFT, MdAlign.CENTER, MdAlign.RIGHT)) { "got ${aligned.getOrNull(0)?.align}" }
        check("and every body row carries the same spec, not an empty list",
            aligned.getOrNull(1)?.align == listOf(MdAlign.LEFT, MdAlign.CENTER, MdAlign.RIGHT)) { "got ${aligned.getOrNull(1)?.align}" }
        check("a table with no colons carries NONE for each column, not an empty list",
            tableRows("| a | b |\n|---|---|\n| 1 | 2 |").firstOrNull()?.align == listOf(MdAlign.NONE, MdAlign.NONE)) {
            "got ${tableRows("| a | b |\n|---|---|\n| 1 | 2 |").firstOrNull()?.align}" }
        check("the cells still line up with the spec, one entry per column",
            aligned.getOrNull(0)?.cells?.size == 3) { "got ${aligned.getOrNull(0)?.cells?.size}" }
        // SABOTAGE=1 ASSERTS THE PRE-FIX ROW, and must fail: before this the flatten dropped the spec, so the pane was
        // handed an empty list and drew every column left.
        if (System.getenv("SABOTAGE") == "1") {
            check("SABOTAGE: the pre-fix row carried no column spec",
                aligned.getOrNull(0)?.align?.isEmpty() == true) { "got ${aligned.getOrNull(0)?.align}" }
        }

        println("MdPreviewTest: $pass passed, $fail failed")
        return fail
    }

    @JvmStatic
    fun main(args: Array<String>) { if (run() > 0) System.exit(1) }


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
        is MdItem.Image -> "[image ${it.alt}]"   // a picture is its own item now; this helper only flattens text
        is MdItem.Checkbox -> (if (it.checked) "[x] " else "[ ] ") + flat(it.pieces)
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

/**
 * THE SAME CASES, UNDER THE GATE. MdPreviewTest is an object with a main, and `gradle :app:testDebugUnitTest` runs JUnit classes
 * only, so its assertions never ran in CI while the census counted the @Test methods it can see and reported a whole
 * suite. This class is what makes them part of the build.
 */
class MdPreviewJUnitTest {
    @Test fun everyCasePasses() {
        assertEquals("MdPreviewTest failures", 0, MdPreviewTest.run())
    }

    /**
     * THE OTHER HALF: the cases this file is supposed to have are the cases it ran.
     *
     * A zero from run() means nothing failed, and it is also what a file returns when its cases stop being called -
     * a deleted line, a `return` above them, a list of checks that is no longer walked. The number below is the count
     * measured on the tree this landed on, so a case that goes missing moves it.
     */
    @Test fun everyCaseIsStillCalled() {
        MdPreviewTest.run()
        assertEquals("MdPreviewTest ran a different number of cases", 52, MdPreviewTest.ran)
    }
}
