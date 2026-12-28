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

    /**
     * The document line this item starts on, or -1 when the parser could not place it.
     *
     * The editor knows a line and the pane knows an item index, and these two coordinate systems are only connected if
     * every item carries the line it came from. A footnote body has no line because it is printed somewhere other than
     * where it was written; nothing may scroll to it or write to it.
     */
    open val line: Int = -1

    /**
     * The note's number when this item is a footnote body, or -1.
     *
     * A footnote body has no line - it is printed where it is read, not where it was written - so a reference cannot
     * navigate to it by line. This is what it navigates by instead.
     */
    open val footnote: Int = -1

    data class Heading(val level: Int, val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false, override val line: Int = -1) : MdItem()
    data class Para(val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false, override val line: Int = -1) : MdItem()
    /**
     * A slice of a code block; long blocks are split so one item never holds thousands of lines.
     *
     * [language] is what the author wrote after the fence - the parser has kept it in MdBlock.CodeBlock.language all
     * along and the preview never saw it, so a ```kotlin block drew exactly like a block that named nothing.
     */
    data class Code(
        val code: String,
        val opensBlock: Boolean,
        val closesBlock: Boolean,
        override val depth: Int = 0,
        override val quote: Boolean = false,
        val language: String? = null,
        override val line: Int = -1,
        /**
         * The runs of THIS slice, already clipped into the slice's own coordinates, with a palette slot each.
         *
         * THEY ARE COMPUTED ONCE PER BLOCK, OFF THE DRAWING PATH, and carried here as data. The pane used to tokenize
         * the whole block inside a composable, once per visible slice - measured at 70 ms for a 40-line block and 344 ms
         * for a 400-line one, per slice, on the main thread. A slot rather than a colour is what makes this possible:
         * the theme is read at draw time, so the worker never needs to know it.
         */
        val spans: List<MdCodeSpan> = emptyList()
    ) : MdItem()
    /* [tight] is the list's own spacing rule: `- a\n- b` is one compact block and `- a\n\n- b` is a loose list whose
     * items get room between them. The parser records it in ListBlock.tight and the preview drew both the same way, so
     * the blank lines an author wrote to separate items disappeared. */
    data class Bullet(
        val marker: String,
        val pieces: List<MdPiece>,
        override val depth: Int,
        override val quote: Boolean = false,
        val tight: Boolean = true,
        override val line: Int = -1,
        override val footnote: Int = -1
    ) : MdItem()

    /**
     * A task-list item: `- [ ] thing` / `- [x] thing`. The parser has recorded the state since it was written
     * (MdListItem.checked), and the flattener used to turn it into a bullet whose MARKER was the literal string
     * "[x] " - so a README's checklist previewed as punctuation instead of boxes. The pane draws a box now.
     */
    data class Checkbox(val checked: Boolean, val pieces: List<MdPiece>, override val depth: Int, override val quote: Boolean = false, override val line: Int = -1, override val footnote: Int = -1) : MdItem()
    /* [align] is the table's own column spec, one entry per cell: the parser reads `:---:`, `---:` and `:---` and the
     * preview used to drop them, so every table drew left-aligned whatever the author wrote. It travels with the row
     * rather than being looked up again, because the pane has one row at a time and no table to ask. */
    data class TableRow(
        val cells: List<List<MdPiece>>,
        val header: Boolean,
        override val depth: Int = 0,
        override val quote: Boolean = false,
        val align: List<MdAlign> = emptyList(),
        override val line: Int = -1,
        /**
         * THE PICTURES EACH CELL HOLDS, by cell index, for the cells that hold any.
         *
         * A cell is built from [pieces], and a piece is text with style flags - there is nowhere in it to put a picture.
         * So `![alt](p.png)` inside a table cell was parsed and then DROPPED: the cell came out with an empty piece list
         * and the pane drew a blank column, which is worse than a missing line because the picture never appears at all.
         * Sparse and by index rather than one entry per cell, so a row with no pictures in it is equal to one built by
         * hand in a test, and so the cell index is the only thing the renderer has to line up.
         */
        val cellImages: Map<Int, List<MdItem.Image>> = emptyMap()
    ) : MdItem()
    data class Rule(override val depth: Int = 0, override val quote: Boolean = false, override val line: Int = -1) : MdItem()
    /** The first lines of the document, drawn dimmed while the real model is being built. */
    /**
     * A markdown image, with its target already resolved against the document it appears in. The pane draws
     * [target]; [alt] is what the author wrote, kept for a local file that will not decode and for TalkBack.
     */
    data class Image(val target: MdImageTarget, val alt: String, override val depth: Int = 0, override val quote: Boolean = false, override val line: Int = -1) : MdItem()

    data class Pending(val lines: List<String>, override val depth: Int = 0, override val quote: Boolean = false, override val line: Int = -1) : MdItem()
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

    fun display(
        blocks: List<MdBlock>,
        docPath: String? = null,
        tokenize: (language: String?, code: String) -> List<MdCodeSpan> = { _, _ -> emptyList() },
    ): List<MdItem> {
        val out = ArrayList<MdItem>(blocks.size)
        walk(blocks, 0, false, out, docPath, tokenize)
        return out
    }

    private fun walk(
        blocks: List<MdBlock>,
        depth: Int,
        quote: Boolean,
        out: MutableList<MdItem>,
        docPath: String?,
        tokenize: (language: String?, code: String) -> List<MdCodeSpan>,
    ) {
        for (b in blocks) when (b) {
            // AN IMAGE IS DRAWN AS ITS OWN ITEM, so a block that holds nothing but images must not also be drawn as an
            // empty row above them: pieces() contributes nothing for an image, and the pane is a lazy list, so the empty
            // item is a real row of padding - a blank heading line, a bullet with no text. Text beside an image still
            // draws its row, which is where the author's words belong.
            is MdBlock.Heading -> {
                val text = pieces(b.spans)
                if (text.any { it.text.isNotBlank() } || b.spans.none { it is MdSpan.Image })
                    out.add(MdItem.Heading(b.level, text, depth, quote, b.line))
                images(b.spans, depth, quote, b.line, out, docPath)
            }
            is MdBlock.Paragraph -> {
                val text = pieces(b.spans)
                if (text.any { it.text.isNotBlank() } || b.spans.none { it is MdSpan.Image })
                    out.add(MdItem.Para(text, depth, quote, b.line))
                images(b.spans, depth, quote, b.line, out, docPath)
            }
            is MdBlock.CodeBlock -> {
                // ONE TOKENIZE FOR THE BLOCK, not one per slice: a slice has no grammar state of its own, so a block
                // comment would lose its second slice - and doing it per slice repeated the work for every slice the
                // reader scrolled past. This runs on the loader's worker; the pane only reads the result.
                val blockSpans = tokenize(b.language, b.code)
                val lines = b.code.split('\n')
                var at = 0
                var sliceStart = 0
                while (at < lines.size) {
                    val end = (at + CODE_CHUNK_LINES).coerceAtMost(lines.size)
                    val sliceText = lines.subList(at, end).joinToString("\n")
                    out.add(
                        MdItem.Code(
                            code = sliceText,
                            opensBlock = at == 0,
                            closesBlock = end == lines.size,
                            depth = depth,
                            quote = quote,
                            language = b.language,
                            // THE SLICE KNOWS ITS OWN LINE: a long block starts at b.line and this slice starts `at`
                            // lines into it, which is what lets the pane follow a caret into the middle of a block.
                            line = if (b.line < 0) -1 else b.line + at,
                            spans = if (blockSpans.isEmpty()) emptyList()
                                    else MdCodeSpans.clip(blockSpans, sliceStart, sliceStart + sliceText.length),
                        )
                    )
                    sliceStart += sliceText.length + 1
                    at = end
                }
                if (lines.isEmpty()) out.add(MdItem.Code("", true, true, depth, quote, b.language, b.line, blockSpans))
            }
            is MdBlock.BlockQuote -> walk(b.blocks, depth + 1, true, out, docPath, tokenize)
            is MdBlock.ListBlock -> b.items.forEachIndexed { i, item ->
                // a task item is a checkbox, not a bullet whose marker happens to be "[x] "
                if (item.checked != null) {
                    val head = item.blocks.firstOrNull()
                    val spans = if (head is MdBlock.Paragraph) pieces(head.spans) else emptyList()
                    if (head is MdBlock.Paragraph && head.spans.any { it is MdSpan.Image } && spans.none { it.text.isNotBlank() }) {
                        // a task item whose only content is a picture: the picture is the item
                        images(head.spans, depth + 1, quote, head.line, out, docPath)
                        walk(item.blocks.drop(1), depth + 1, quote, out, docPath, tokenize)
                        return@forEachIndexed
                    }
                    out.add(MdItem.Checkbox(item.checked == true, spans, depth, quote, item.line, if (b.footnotes) i + 1 else -1))
                    // the same missing call as the bullet: a picture in a task item's own text was dropped
                    if (head is MdBlock.Paragraph) images(head.spans, depth + 1, quote, head.line, out, docPath)
                    walk(if (head is MdBlock.Paragraph) item.blocks.drop(1) else item.blocks, depth + 1, quote, out, docPath, tokenize)
                    return@forEachIndexed
                }
                val marker = if (b.ordered) "${b.start + i}. " else "\u2022 "
                // the first block of the item carries the marker; the rest hang under it
                val first = item.blocks.firstOrNull()
                if (first is MdBlock.Paragraph && first.spans.any { it is MdSpan.Image } && pieces(first.spans).none { it.text.isNotBlank() }) {
                    // an item whose only content is a picture: the picture is the item, not a bullet above it
                    images(first.spans, depth + 1, quote, first.line, out, docPath)
                    walk(item.blocks.drop(1), depth + 1, quote, out, docPath, tokenize)
                    return@forEachIndexed
                }
                if (first is MdBlock.Paragraph) {
                    out.add(MdItem.Bullet(marker, pieces(first.spans), depth, quote, b.tight, item.line, if (b.footnotes) i + 1 else -1))
                    // A PICTURE INSIDE A LIST ITEM WAS NEVER DRAWN AT ALL: the bullet row takes the text pieces and the
                    // item's own images() call was missing, so "- see ![alt](p.png)" showed the words and nothing else.
                    images(first.spans, depth + 1, quote, first.line, out, docPath)
                    walk(item.blocks.drop(1), depth + 1, quote, out, docPath, tokenize)
                } else {
                    out.add(MdItem.Bullet(marker, emptyList(), depth, quote, b.tight, item.line, if (b.footnotes) i + 1 else -1))
                    walk(item.blocks, depth + 1, quote, out, docPath, tokenize)
                }
            }
            is MdBlock.Table -> {
                out.add(MdItem.TableRow(b.header.map { pieces(it) }, header = true, depth = depth, quote = quote, align = b.align, line = b.line,
                    cellImages = cellImages(b.header, depth, quote, b.line, docPath)))
                // EVERY ROW NAMES ITS OWN LINE. The body rows all took the header's, so a table was one line to the pane:
                // a caret on its tenth row scrolled to the top of it, and the pane could not say which row it was showing.
                b.rows.forEachIndexed { i, r ->
                    val rowLine = b.rowLines.getOrElse(i) { b.line }
                    out.add(MdItem.TableRow(r.map { pieces(it) }, header = false, depth = depth, quote = quote,
                        align = b.align, line = rowLine,
                        cellImages = cellImages(r, depth, quote, rowLine, docPath)))
                }
            }
            is MdBlock.ThematicBreak -> out.add(MdItem.Rule(depth, quote, b.line))
        }
    }

    /**
     * Emits one [MdItem.Image] per image span in a block, with the target resolved against [docPath].
     *
     * The image used to be flattened into the paragraph as the literal text "[image: alt]", so a README with
     * a screenshot previewed as a line of text where the picture should be. Resolution happens here rather
     * than in the pane so that the answer - local, remote, unsupported, outside the document - is testable
     * without a device.
     *
     * A LINK OR IMAGE TITLE IS PARSED AND THEN DROPPED IN THE PANE, ON PURPOSE, and this is where it happens:
     * `[x](url "title")` keeps its title in MdSpan.Link, and MdItem.Image and MdPiece carry no field for it. A
     * title is a tooltip, and a phone has no hover: the only gesture that could show one is long-press, which is
     * already the context menu everywhere in this app, so a title would either never appear or take an gesture
     * the reader needs for something else. The alt text is what serves a reader who cannot see the picture, and
     * that is carried. MdHtml keeps the title, and that is not a contradiction: the same document is shown two
     * ways, and a browser has the hover the pane does not.
     */
    /**
     * The pictures in each cell of one row, by cell index.
     *
     * It walks a cell's spans with the same [images] the paragraphs use, so a picture in a cell resolves its target and
     * names its line exactly as one in prose does; only the place it is drawn differs.
     */
    private fun cellImages(cells: List<List<MdSpan>>, depth: Int, quote: Boolean, line: Int, docPath: String?): Map<Int, List<MdItem.Image>> {
        val found = LinkedHashMap<Int, List<MdItem.Image>>()
        cells.forEachIndexed { ci, spans ->
            val here = ArrayList<MdItem>(1)
            images(spans, depth, quote, line, here, docPath)
            if (here.isNotEmpty()) found[ci] = here.filterIsInstance<MdItem.Image>()
        }
        return found
    }

    private fun images(spans: List<MdSpan>, depth: Int, quote: Boolean, line: Int, out: MutableList<MdItem>, docPath: String?): Int {
        var at = line
        for (s in spans) when (s) {
            // THE PICTURE'S OWN LINE. It carried -1 until the block's line was handed down, and the block's line is still
            // not the picture's: a README puts pictures inside prose, and the pane could only ever scroll to the top of
            // the paragraph. A span has no line of its own and does not need one - the block keeps its line breaks, so
            // the breaks walked past are the offset inside the block.
            is MdSpan.Image -> out.add(MdItem.Image(MdImages.resolve(docPath, s.url), s.alt, depth, quote, at))
            // THE RETURN VALUE IS THE POINT. A break inside a bold run or a link label is still a line of the source, and
            // a walk that did not carry the count out of these would put every picture after a wrapped line one too high.
            is MdSpan.Bold -> at = images(s.children, depth, quote, at, out, docPath)
            is MdSpan.Italic -> at = images(s.children, depth, quote, at, out, docPath)
            is MdSpan.Strike -> at = images(s.children, depth, quote, at, out, docPath)
            is MdSpan.Link -> at = images(s.children, depth, quote, at, out, docPath)
            // A BREAK IS A LINE, hard (two trailing spaces or a backslash) or soft. Both are a new line in the source, and
            // the count is the source's - not the pane's, which draws a soft break as a space.
            is MdSpan.LineBreak -> at += 1
            else -> {}
        }
        return at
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
            // s.title is dropped here; see the note on titles in images() above.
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
 * Anchors inside one document: a README's table of contents is a list of `[Section](#section)` links, and tapping one
 * used to say "this document, near #section" and leave the reader where they were.
 *
 * The slug is GitHub's rule as far as a reader notices it: lowercase, spaces become hyphens, and everything that is not
 * a letter, a digit, a hyphen or an underscore is dropped.
 */

object MdAnchors {

    fun slug(text: String): String {
        val sb = StringBuilder()
        for (ch in text.trim().lowercase()) {
            when {
                ch.isLetterOrDigit() -> sb.append(ch)
                // an underscore and a hyphen are part of the word (GitHub keeps both)
                ch == '_' || ch == '-' -> sb.append(ch)
                // ONE HYPHEN PER SPACE, and punctuation between two spaces therefore leaves TWO: GitHub slugs
                // "Authentication & Authorization" as "authentication--authorization", and the public-apis README's
                // own contents list links to exactly that. Collapsing them, which this did first, resolved 0 of those.
                ch == ' ' || ch == '\t' -> sb.append('-')
            }
        }
        // A LEADING HYPHEN IS PART OF THE ANCHOR. GitHub slugs "## 🔨 Utilities" as "-utilities": the emoji is dropped and
        // the space after it becomes a hyphen, and nothing trims it. Trimming, which this did first, turned that anchor
        // into "utilities" and a contents link copied from GitHub resolved to nothing.
        return sb.toString()
    }

    /**
     * The item index of the heading [fragment] names, or -1. Case and punctuation are the reader's, not the author's.
     *
     * A REPEATED HEADING GETS A NUMBER, the way GitHub numbers it: the second `## Notes` is `#notes-1` and the third is
     * `#notes-2`. Authors copy those anchors out of a rendered README, so a table of contents in the wild contains them,
     * and matching only the plain slug would send the reader to the first Notes or to nothing.
     */
    fun find(items: List<MdItem>, fragment: String): Int {
        // A FOOTNOTE REFERENCE IS AN ANCHOR TOO, and it is the one anchor whose target is not a heading: `#fn-1` is the
        // first note, printed at the end of the document. The heading search below would answer "no heading matches",
        // which is true and useless - the reader tapped a reference the document itself put there.
        val fn = fragment.removePrefix("#")
        if (fn.startsWith("fn-")) {
            val n = fn.removePrefix("fn-").toIntOrNull()
            if (n != null) {
                val at = items.indexOfFirst { it.footnote == n }
                if (at >= 0) return at
            }
        }
        val want = slug(fn)
        if (want.isEmpty()) return -1
        // the headings' own text, not MdFind.plain: this file must not depend on the find work to compile
        val texts = items.mapNotNull { (it as? MdItem.Heading)?.pieces?.joinToString("") { p -> p.text } }
        val names = anchors(texts)
        var h = 0
        for (i in items.indices) {
            if (items[i] !is MdItem.Heading) continue
            if (names[h] == want) return i
            h++
        }
        return -1
    }

    /**
     * THE ANCHOR EVERY HEADING GETS, IN ONE PLACE. [find] matches fragments against these names and the table-of-contents
     * writer builds links out of them, so a list it writes is a list this resolves: a second implementation that agrees
     * today is one that drifts the first time either side is touched, and the failure looks like a dead link rather than
     * like two functions disagreeing.
     */
    fun anchors(texts: List<String>): List<String> {
        val seen = HashMap<String, Int>()
        return texts.map { text ->
            val base = slug(text)
            val n = seen[base] ?: 0
            seen[base] = n + 1
            if (n == 0) base else "$base-$n"
        }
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
        /**
         * How a fenced block's runs are found, injected rather than called.
         *
         * THE WORK BELONGS ON THIS THREAD. It is a grammar and a tokenizer, which is milliseconds per block and was
         * measured at 70 ms for a 40-line block - doing it inside a composable put that on the frame, once per visible
         * slice. Here it runs once per block, on the executor, before anything is drawn.
         *
         * The default answers nothing, so a caller with no grammar (and every test that is not about colour) still gets
         * a model, with every slice plain.
         */
        private val tokenize: (language: String?, code: String) -> List<MdCodeSpan> = { _, _ -> emptyList() },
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
                    // comments blanked before the parse, so an authoring note is not drawn as a paragraph; blanked, not
                    // deleted, so every line number below it is the one the buffer has
                    MdDisplay(MdFlatten.display(parse(MdHtml.blankComments(text)), docPath, tokenize), placeholder = false)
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
