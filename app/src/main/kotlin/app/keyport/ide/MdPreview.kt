package app.keyport.ide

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

    data class Heading(val level: Int, val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false, val line: Int = -1) : MdItem()
    data class Para(val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    /** A slice of a code block; long blocks are split so one item never holds thousands of lines. */
    /**
     * One drawn chunk of a code block. A long block is split into chunks so the list stays cheap, so [blockId] is what
     * joins them back together: the pane copies the whole block, not the chunk under the finger.
     */
    data class Code(val code: String, val opensBlock: Boolean, val closesBlock: Boolean, override val depth: Int = 0,
                    override val quote: Boolean = false, val blockId: Int = -1) : MdItem()
    data class Bullet(val marker: String, val pieces: List<MdPiece>, override val depth: Int, override val quote: Boolean = false) : MdItem()

    /**
     * A task-list item: `- [ ] thing` / `- [x] thing`. The parser has recorded the state since it was written
     * (MdListItem.checked), and the flattener used to turn it into a bullet whose MARKER was the literal string
     * "[x] " - so a README's checklist previewed as punctuation instead of boxes. The pane draws a box now.
     */
    data class Checkbox(val checked: Boolean, val pieces: List<MdPiece>, override val depth: Int, override val quote: Boolean = false, val line: Int = -1) : MdItem()
    /**
     * One drawn row of a table. [align] is the column alignment the author wrote (`:---`, `:---:`, `---:`), carried
     * here because a numeric column right-aligned in the source and left-aligned on screen is the table lying about
     * itself. Empty means every column is the default.
     */
    data class TableRow(val cells: List<List<MdPiece>>, val header: Boolean, override val depth: Int = 0,
                        override val quote: Boolean = false, val align: List<MdAlign> = emptyList()) : MdItem()
    data class Rule(override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    /** The first lines of the document, drawn dimmed while the real model is being built. */
    /**
     * A markdown image, with its target already resolved against the document it appears in. The pane draws
     * [target]; [alt] is what the author wrote, kept for a local file that will not decode and for TalkBack.
     */
    data class Image(val target: MdImageTarget, val alt: String, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()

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

    fun display(blocks: List<MdBlock>, docPath: String? = null): List<MdItem> {
        nextCodeId = 0
        val out = ArrayList<MdItem>(blocks.size)
        walk(blocks, 0, false, out, docPath)
        return out
    }

    /** One id per code block, so the chunks of a long block can be joined back into the text a tap copies. */
    private var nextCodeId = 0

    private fun walk(blocks: List<MdBlock>, depth: Int, quote: Boolean, out: MutableList<MdItem>, docPath: String?) {
        for (b in blocks) when (b) {
            is MdBlock.Heading -> { out.add(MdItem.Heading(b.level, pieces(b.spans), depth, quote, b.line)); images(b.spans, depth, quote, out, docPath) }
            is MdBlock.Paragraph -> {
                // AN IMAGE IS DRAWN AS ITS OWN ITEM, so a paragraph holding nothing but images must not also be drawn:
                // pieces() contributes nothing for an image, and the pane is a lazy list, so the empty item was a real
                // row of padding above the picture. Text beside an image still draws its paragraph, which is where the
                // author's words belong.
                val text = pieces(b.spans)
                if (text.any { it.text.isNotBlank() } || b.spans.none { it is MdSpan.Image }) out.add(MdItem.Para(text, depth, quote))
                images(b.spans, depth, quote, out, docPath)
            }
            is MdBlock.CodeBlock -> {
                val id = nextCodeId++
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
                            blockId = id,
                        )
                    )
                    at = end
                }
                if (lines.isEmpty()) out.add(MdItem.Code("", true, true, depth, quote, id))
            }
            is MdBlock.BlockQuote -> walk(b.blocks, depth + 1, true, out, docPath)
            is MdBlock.ListBlock -> b.items.forEachIndexed { i, item ->
                // a task item is a checkbox, not a bullet whose marker happens to be "[x] "
                if (item.checked != null) {
                    val head = item.blocks.firstOrNull()
                    val spans = if (head is MdBlock.Paragraph) pieces(head.spans) else emptyList()
                    out.add(MdItem.Checkbox(item.checked == true, spans, depth, quote, item.line))
                    walk(if (head is MdBlock.Paragraph) item.blocks.drop(1) else item.blocks, depth + 1, quote, out, docPath)
                    return@forEachIndexed
                }
                val marker = if (b.ordered) "${b.start + i}. " else "\u2022 "
                // the first block of the item carries the marker; the rest hang under it
                val first = item.blocks.firstOrNull()
                if (first is MdBlock.Paragraph) {
                    out.add(MdItem.Bullet(marker, pieces(first.spans), depth, quote))
                    walk(item.blocks.drop(1), depth + 1, quote, out, docPath)
                } else if (first is MdBlock.Heading) {
                    // A HEADING IS ITS OWN MARKER. A setext heading under a list item used to draw a bullet with nothing
                    // beside it and the heading underneath, so the reader saw a stray dot; the heading alone says what
                    // the item is. Every other first block keeps the marker row, because a code block or a table does
                    // not say "this is a list item" by itself.
                    walk(item.blocks, depth + 1, quote, out, docPath)
                } else {
                    out.add(MdItem.Bullet(marker, emptyList(), depth, quote))
                    walk(item.blocks, depth + 1, quote, out, docPath)
                }
            }
            is MdBlock.Table -> {
                out.add(MdItem.TableRow(b.header.map { pieces(it) }, header = true, depth = depth, quote = quote, align = b.align))
                for (r in b.rows) out.add(MdItem.TableRow(r.map { pieces(it) }, header = false, depth = depth, quote = quote, align = b.align))
            }
            is MdBlock.ThematicBreak -> out.add(MdItem.Rule(depth, quote))
        }
    }

    /**
     * Emits one [MdItem.Image] per image span in a block, with the target resolved against [docPath].
     *
     * The image used to be flattened into the paragraph as the literal text "[image: alt]", so a README with
     * a screenshot previewed as a line of text where the picture should be. Resolution happens here rather
     * than in the pane so that the answer - local, remote, unsupported, outside the document - is testable
     * without a device.
     */
    private fun images(spans: List<MdSpan>, depth: Int, quote: Boolean, out: MutableList<MdItem>, docPath: String?) {
        for (s in spans) when (s) {
            is MdSpan.Image -> out.add(MdItem.Image(MdImages.resolve(docPath, s.url), s.alt, depth, quote))
            is MdSpan.Bold -> images(s.children, depth, quote, out, docPath)
            is MdSpan.Italic -> images(s.children, depth, quote, out, docPath)
            is MdSpan.Strike -> images(s.children, depth, quote, out, docPath)
            is MdSpan.Link -> images(s.children, depth, quote, out, docPath)
            else -> {}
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
            is MdSpan.Image -> {}   // drawn as its own MdItem.Image; see images()
            is MdSpan.LineBreak -> out.add(MdPiece(if (s.hard) "\n" else " ", bold, italic, strike, false, link))
        }
    }
}

/** What the pane uses to ask for a render; the sync one exists only so tests can show the old shape. */
interface MdPreviewLoader {
    /** Returns the model to show now; [onReady] receives the finished one, unless it is superseded. */
    fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay
    /** Drops any in-flight render: its result will not be delivered. */
    fun cancel()
}

/**
 * Find inside the pane. The preview is a list of drawn items, not a text buffer, so a search is "which items contain
 * this text" - case-insensitive, in document order, and empty for an empty query rather than matching everything.
 *
 * It lives here, beside the model, because it is pure: the pane draws the count, and a JVM test can hold the matching
 * to a document without a device.
 */
object MdFind {

    /** Item indices whose text contains [query], in document order. An empty or blank query matches nothing. */
    fun matches(items: List<MdItem>, query: String): List<Int> {
        val q = query.trim()
        if (q.isEmpty()) return emptyList()
        return items.indices.filter { plain(items[it]).contains(q, ignoreCase = true) }
    }

    /**
     * Where [query] sits inside [text], for drawing the matches rather than only counting them: a strip that says "6
     * matches" while the pane shows none of them makes the reader hunt for each one.
     *
     * Case-insensitive like [matches], non-overlapping, and in order, so the same query marks the same runs every time.
     */
    fun mark(text: String, query: String): List<IntRange> {
        val q = query.trim()
        if (q.isEmpty() || text.isEmpty()) return emptyList()
        val out = ArrayList<IntRange>()
        var at = 0
        while (true) {
            val i = text.indexOf(q, at, ignoreCase = true)
            if (i < 0) break
            out.add(i until i + q.length)
            at = i + q.length
        }
        return out
    }

    /** The runs to mark per item index, for the items that carry the query. Empty when there is nothing to mark. */
    fun markAll(items: List<MdItem>, query: String): Map<Int, List<IntRange>> {
        val q = query.trim()
        if (q.isEmpty()) return emptyMap()
        val out = LinkedHashMap<Int, List<IntRange>>()
        for (i in items.indices) {
            val runs = mark(plain(items[i]), q)
            if (runs.isNotEmpty()) out[i] = runs
        }
        return out
    }

    /** The text an item draws, so the search reads what the reader sees rather than the markdown source. */
    fun plain(it: MdItem): String = when (it) {
        is MdItem.Heading -> pieces(it.pieces)
        is MdItem.Para -> pieces(it.pieces)
        is MdItem.Bullet -> it.marker + pieces(it.pieces)
        is MdItem.Checkbox -> (if (it.checked) "\u2611 " else "\u2610 ") + pieces(it.pieces)
        is MdItem.Code -> it.code
        is MdItem.TableRow -> it.cells.joinToString(" ") { c -> pieces(c) }
        is MdItem.Image -> it.alt
        else -> ""
    }

    private fun pieces(ps: List<MdPiece>): String = ps.joinToString("") { it.text }
}

/**
 * The heading the reader is under, for the pane's top edge.
 *
 * It must not lie: above the first heading there is nothing to name, and a heading that is itself at the top of the
 * viewport is already on screen, so naming it again would be a duplicate rather than a help. Both of those answer -1.
 */
/**
 * The document's headings, in order, for the pane's outline: a long README on a phone has no other way to reach a
 * section that is thousands of lines away, because a tap only jumps to a heading the reader can already see.
 */
/**
 * The links the pane draws, in document order, for a reader on a keyboard: a link in the pane is clickable only by
 * touch, which leaves the app's own promise - keyboard first - unmet on the one surface where a README's links live.
 */
object MdPaneLinks {

    /** Distinct link targets in the order they appear, so stepping through them walks the document. */
    fun of(items: List<MdItem>): List<String> {
        val out = LinkedHashSet<String>()
        fun take(pieces: List<MdPiece>) { for (p in pieces) p.link?.let { if (it.isNotBlank()) out.add(it) } }
        for (it in items) when (it) {
            is MdItem.Heading -> take(it.pieces)
            is MdItem.Para -> take(it.pieces)
            is MdItem.Bullet -> take(it.pieces)
            is MdItem.Checkbox -> take(it.pieces)
            is MdItem.TableRow -> it.cells.forEach { c -> take(c) }
            else -> {}
        }
        return out.toList()
    }
}

object MdOutline {

    /** Indices into [items] of every heading, in document order. */
    fun headings(items: List<MdItem>): List<Int> = items.indices.filter { items[it] is MdItem.Heading }

    /** What the outline shows for the heading at [index]: its text, and its level so nesting is visible. */
    fun label(items: List<MdItem>, index: Int): String {
        val h = items.getOrNull(index) as? MdItem.Heading ?: return ""
        return MdFind.plain(h)
    }

    /**
     * Which slice of the list to draw so the chosen row is always on it: [span] rows, slid to keep [sel] inside, and
     * clamped at both ends so the first and last screens are full rather than half empty.
     */
    fun window(sel: Int, count: Int, span: Int): IntRange {
        if (count <= 0 || span <= 0) return 0 until 0
        val from = (sel - span / 2).coerceAtLeast(0).coerceAtMost((count - span).coerceAtLeast(0))
        return from until (from + span).coerceAtMost(count)
    }

    /** The level of the heading at [index], 1-6, or 0 when there is none. */
    fun level(items: List<MdItem>, index: Int): Int = (items.getOrNull(index) as? MdItem.Heading)?.level ?: 0
}

object MdSticky {

    /** Index into [items] of the nearest heading above [first], or -1 when there is nothing honest to show. */
    fun headingUnder(items: List<MdItem>, first: Int): Int {
        if (first <= 0) return -1
        var i = first - 1
        while (i >= 0) {
            if (items[i] is MdItem.Heading) return i
            i--
        }
        return -1
    }

    /** The text to show for the heading at [index], or "" when [index] is -1. */
    fun label(items: List<MdItem>, index: Int): String {
        if (index < 0 || index >= items.size) return ""
        val h = items[index] as? MdItem.Heading ?: return ""
        return MdFind.plain(h)
    }
}

object MdPreview {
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
        private val mainPost: (Runnable) -> Unit,
    ) : MdPreviewLoader {

        /** Bumped on every load and on cancel; a result is applied only if its number is still current. */
        @Volatile private var seq = 0

        /** The document this preview belongs to: relative image targets resolve against it. */
        @Volatile var docPath: String? = null

        override fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay {
            val mine = synchronized(this) { ++seq }
            // A re-preview keeps what is on screen; a first preview shows the top of the document.
            val shown = previous?.takeUnless { it.placeholder } ?: MdDisplay.pending(text)
            executor.execute {
                if (mine != seq) return@execute
                val model = try {
                    MdDisplay(MdFlatten.display(parse(text), docPath), placeholder = false)
                } catch (t: Throwable) {
                    // A parser bug must not take the pane down or leave it stuck on the stand-in.
                    MdDisplay(listOf(MdItem.Para(listOf(MdPiece("Preview failed: ${t.message ?: t.javaClass.simpleName}")))),
                        placeholder = false)
                }
                mainPost(Runnable {
                    if (mine == seq) onReady(model)
                })
            }
            return shown
        }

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
