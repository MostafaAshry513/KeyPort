package app.keyport.ide

import android.util.Log

/*
 * Preview pipeline: parse and flatten Markdown off the main thread, then hand the UI a display model
 * that is cheap to draw. Pure Kotlin/JVM: no Compose, no Android, no Handler.
 *
 *   val loader = MdPreview.Loader { runOnUiThread(it) }
 *   preview = loader.load(text, previous = preview) { preview = it }
 *
 * load() returns what the pane should show *right now*, so the first preview of a large file is never
 * blank and a re-preview never flickers; the finished model arrives later through the callback.
 *
 * Two rules this type exists to keep:
 *  - the parse and the flattening never run on the thread that calls load();
 *  - a result that a newer load() has superseded, or that cancel() followed, is dropped, not applied.
 */

/** One run of text with the inline styles already resolved, so drawing needs no tree walk. */
data class MdPiece(
    val text: String,
    val bold: Boolean = false,
    val italic: Boolean = false,
    val strike: Boolean = false,
    val code: Boolean = false,
    val link: String? = null,
)

/**
 * One drawable line of the preview. The list is flat: nesting is carried by [depth] and [quote], not by
 * child lists, because the pane renders it through a lazy list that needs a countable, flat sequence
 * and composes only the items on screen. A 330 KB document is a few thousand of these as plain data
 * (strings and flags), where the same document as a Compose node tree is hundreds of megabytes.
 */
sealed class MdItem {
    abstract val depth: Int
    abstract val quote: Boolean

    data class Heading(val level: Int, val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    data class Para(val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    /** A slice of a code block; long blocks are split so one item never holds thousands of lines. */
    data class Code(val code: String, val opensBlock: Boolean, val closesBlock: Boolean, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    data class Bullet(val marker: String, val pieces: List<MdPiece>, override val depth: Int, override val quote: Boolean = false) : MdItem()
    data class TableRow(val cells: List<List<MdPiece>>, val header: Boolean, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    data class Rule(override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    /** The first lines of the document, drawn dimmed while the real model is being built. */
    data class Pending(val lines: List<String>, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
}

/**
 * What the preview pane draws. [placeholder] is true while [items] is the quick first-lines stand-in
 * rather than the parsed document.
 */
data class MdDisplay(val items: List<MdItem>, val placeholder: Boolean = false) {
    companion object {
        val EMPTY = MdDisplay(emptyList())
        /** Lines the stand-in shows, and the character cap, so a 200 KB file is still instant. */
        const val PENDING_LINES = 30
        const val PENDING_CHARS = 2000

        /** Cheap stand-in built straight from the source text: no parsing, no allocation of a model. */
        fun pending(text: String): MdDisplay {
            val lines = ArrayList<String>(PENDING_LINES)
            var used = 0
            var at = 0
            while (lines.size < PENDING_LINES && at <= text.length && used < PENDING_CHARS) {
                val nl = text.indexOf('\n', at)
                val end = if (nl < 0) text.length else nl
                var line = text.substring(at, end)
                if (line.length > 200) line = line.substring(0, 200)
                lines.add(line)
                used += line.length
                if (nl < 0) break
                at = nl + 1
            }
            return MdDisplay(listOf(MdItem.Pending(lines)), placeholder = true)
        }
    }
}

/**
 * Flattens the parser's model into the display items. Runs on the worker thread.
 *
 * Two things here exist for the heap and the first paint: nesting becomes [MdItem.depth] instead of
 * child lists, and code blocks are cut into [CODE_CHUNK_LINES]-line slices so no single drawn item can
 * be arbitrarily tall. Everything else is one item per drawn line.
 */
object MdFlatten {
    /** Lines of code per item. Small enough that one slice is cheap to lay out, large enough not to flood the list. */
    const val CODE_CHUNK_LINES = 40


    fun display(blocks: List<MdBlock>): List<MdItem> {
        val out = ArrayList<MdItem>(blocks.size)
        walk(blocks, 0, false, out)
        return out
    }

    private fun walk(blocks: List<MdBlock>, depth: Int, quote: Boolean, out: MutableList<MdItem>) {
        for (b in blocks) when (b) {
            is MdBlock.Heading -> out.add(MdItem.Heading(b.level, pieces(b.spans), depth, quote))
            is MdBlock.Paragraph -> out.add(MdItem.Para(pieces(b.spans), depth, quote))
            is MdBlock.CodeBlock -> {
                val lines = b.code.split('\n')
                var at = 0
                while (at < lines.size) {
                    val end = (at + CODE_CHUNK_LINES).coerceAtMost(lines.size)
                    out.add(
                        MdItem.Code(
                            code = lines.subList(at, end).joinToString("\n"),
                            opensBlock = at == 0,
                            closesBlock = end == lines.size,
                            depth = depth,
                            quote = quote,
                        )
                    )
                    at = end
                }
                if (lines.isEmpty()) out.add(MdItem.Code("", true, true, depth, quote))
            }
            is MdBlock.BlockQuote -> walk(b.blocks, depth + 1, true, out)
            is MdBlock.ListBlock -> b.items.forEachIndexed { i, item ->
                val marker = when {
                    item.checked == true -> "[x] "
                    item.checked == false -> "[ ] "
                    b.ordered -> "${b.start + i}. "
                    else -> "\u2022 "
                }
                // the first block of the item carries the marker; the rest hang under it
                val first = item.blocks.firstOrNull()
                if (first is MdBlock.Paragraph) {
                    out.add(MdItem.Bullet(marker, pieces(first.spans), depth, quote))
                    walk(item.blocks.drop(1), depth + 1, quote, out)
                } else {
                    out.add(MdItem.Bullet(marker, emptyList(), depth, quote))
                    walk(item.blocks, depth + 1, quote, out)
                }
            }
            is MdBlock.Table -> {
                out.add(MdItem.TableRow(b.header.map { pieces(it) }, header = true, depth = depth, quote = quote))
                for (r in b.rows) out.add(MdItem.TableRow(r.map { pieces(it) }, header = false, depth = depth, quote = quote))
            }
            is MdBlock.ThematicBreak -> out.add(MdItem.Rule(depth, quote))
        }
    }

    /** Inline spans to a flat piece list; nested styles accumulate into the flags. */
    fun pieces(spans: List<MdSpan>): List<MdPiece> {
        val out = ArrayList<MdPiece>(spans.size)
        walkSpans(spans, false, false, false, null, out)
        return out
    }

    private fun walkSpans(
        spans: List<MdSpan>,
        bold: Boolean,
        italic: Boolean,
        strike: Boolean,
        link: String?,
        out: MutableList<MdPiece>,
    ) {
        for (s in spans) when (s) {
            is MdSpan.Text -> out.add(MdPiece(s.text, bold, italic, strike, false, link))
            is MdSpan.Code -> out.add(MdPiece(s.text, bold, italic, strike, true, link))
            is MdSpan.Bold -> walkSpans(s.children, true, italic, strike, link, out)
            is MdSpan.Italic -> walkSpans(s.children, bold, true, strike, link, out)
            is MdSpan.Strike -> walkSpans(s.children, bold, italic, true, link, out)
            is MdSpan.Link -> walkSpans(s.children, bold, italic, strike, s.url, out)
            is MdSpan.Image -> out.add(MdPiece("[image: ${s.alt}]", bold, italic, strike, false, s.url))
            is MdSpan.LineBreak -> out.add(MdPiece(if (s.hard) "\n" else " ", bold, italic, strike, false, link))
        }
    }
}

/** What the pane uses to ask for a render; the sync one exists only so tests can show the old shape. */
interface MdPreviewLoader {
    /** Returns the model to show now; [onReady] receives the finished one, unless it is superseded. */
    fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay
    /**
     * Like [load], but hands over the head of the document as soon as it is parsed, so the pane can
     * paint a first screenful while the rest is still being read. A loader without a head path just
     * calls [load] and [onHead] never fires.
     */
    fun loadHead(
        text: String,
        previous: MdDisplay?,
        onHead: (MdDisplay) -> Unit,
        onReady: (MdDisplay) -> Unit,
    ): MdDisplay = load(text, previous, onReady)
    /** Drops any in-flight render: its result will not be delivered. */
    fun cancel()
}

object MdPreview {
    /** Blocks parsed before the first paint: enough for a screenful, a few milliseconds on 330 KB. */
    const val HEAD_BLOCKS = 60

    /**
     * Off-thread preview renderer.
     *
     * [mainPost] is last on purpose: `MdPreview.Loader { runOnUiThread(it) }` is the form everyone
     * writes, and with the hop anywhere but the last position that lambda binds to another parameter
     * and the UI callback silently never runs on the UI thread. Tests and other callers can still name
     * [executor] and [parse], which are the two a test overrides.
     *
     * @param executor runs parse and flatten; one daemon thread by default so two previews cannot
     *   compete for CPU, and so results come back in the order they were asked for.
     * @param parse injected only by tests, to observe the thread the work runs on.
     * @param mainPost delivers a runnable to the UI thread; the activity passes `runOnUiThread(it)`.
     */
    class Loader(
        private val executor: java.util.concurrent.Executor = defaultExecutor(),
        private val parse: (String) -> List<MdBlock> = Markdown::parse,
        private val parseHead: (String, Int) -> MarkdownParser.Head = Markdown::parseHead,
        private val parseTail: (MarkdownParser.Head) -> MarkdownParser.Tail = Markdown::parseTail,
        private val mainPost: (Runnable) -> Unit,
    ) : MdPreviewLoader {

        /** Bumped on every load and on cancel; a result is applied only if its number is still current. */
        @Volatile private var seq = 0

        override fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay {
            val mine = synchronized(this) { ++seq }
            // A re-preview keeps what is on screen; a first preview shows the top of the document.
            val shown = previous?.takeUnless { it.placeholder } ?: MdDisplay.pending(text)
            executor.execute {
                if (mine != seq) return@execute
                val model = try {
                    MdDisplay(MdFlatten.display(parse(text)), placeholder = false)
                } catch (t: Throwable) {
                    failed(t)
                }
                mainPost(Runnable {
                    if (mine == seq) onReady(model)
                })
            }
            return shown
        }

        override fun loadHead(
            text: String,
            previous: MdDisplay?,
            onHead: (MdDisplay) -> Unit,
            onReady: (MdDisplay) -> Unit,
        ): MdDisplay {
            val mine = synchronized(this) { ++seq }
            val shown = previous?.takeUnless { it.placeholder } ?: MdDisplay.pending(text)
            val t0 = System.nanoTime()
            executor.execute {
                if (mine != seq) return@execute
                val th0 = System.nanoTime()
                val head = try {
                    parseHead(text, HEAD_BLOCKS)
                } catch (t: Throwable) {
                    mainPost(Runnable { if (mine == seq) onReady(failed(t)) })
                    return@execute
                }
                // first screenful: the head on its own, with the unparsed lines behind it so a
                // scroll into them shows their text instead of a void
                val th1 = System.nanoTime()
                Log.i("KPPreview", "t=head:" + (th1 - th0) / 1_000_000 + " queued:" + (th0 - t0) / 1_000_000 +
                    " blocks:" + head.blocks.size + " bytes:" + text.length)
                if (head.blocks.isNotEmpty()) {
                    val early = MdDisplay(MdFlatten.display(head.blocks) + pendingTail(head), placeholder = false)
                    mainPost(Runnable { if (mine == seq) onHead(early) })
                }
                val tt0 = System.nanoTime()
                val model = try {
                    val tail = parseTail(head)
                    val tt1 = System.nanoTime()
                    Log.i("KPPreview", "t=tail:" + (tt1 - tt0) / 1_000_000 + " items:" + (tail.headBlocks.size + tail.blocks.size))
                    MdDisplay(MdFlatten.display(tail.headBlocks + tail.blocks), placeholder = false)
                } catch (t: Throwable) {
                    failed(t)
                }
                mainPost(Runnable {
                    if (mine == seq) onReady(model)
                })
            }
            return shown
        }

        /** The source lines the tail will parse, capped the way the stand-in caps them. */
        private fun pendingTail(head: MarkdownParser.Head): List<MdItem> {
            val lines = head.lines
            var at = head.nextIndex
            if (at >= lines.size) return emptyList()
            val out = ArrayList<String>(MdDisplay.PENDING_LINES)
            var used = 0
            while (out.size < MdDisplay.PENDING_LINES && at < lines.size && used < MdDisplay.PENDING_CHARS) {
                val line = lines[at].let { if (it.length > 200) it.substring(0, 200) else it }
                out.add(line)
                used += line.length
                at++
            }
            return if (out.isEmpty()) emptyList() else listOf(MdItem.Pending(out))
        }

        /** A parser bug must not take the pane down or leave it stuck on the stand-in. */
        private fun failed(t: Throwable) = MdDisplay(
            listOf(MdItem.Para(listOf(MdPiece("Preview failed: ${t.message ?: t.javaClass.simpleName}")))),
            placeholder = false
        )

        override fun cancel() {
            synchronized(this) { seq++ }
        }

        private companion object {
            fun defaultExecutor(): java.util.concurrent.Executor {
                val t = java.util.concurrent.ThreadFactory { r ->
                    Thread(r, "kp-md-preview").apply { isDaemon = true }
                }
                return java.util.concurrent.Executors.newSingleThreadExecutor(t)
            }
        }
    }
}
