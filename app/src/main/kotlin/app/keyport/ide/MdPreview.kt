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

    data class Heading(val level: Int, val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    data class Para(val pieces: List<MdPiece>, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    /** A slice of a code block; long blocks are split so one item never holds thousands of lines. */
    data class Code(val code: String, val opensBlock: Boolean, val closesBlock: Boolean, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
    data class Bullet(val marker: String, val pieces: List<MdPiece>, override val depth: Int, override val quote: Boolean = false) : MdItem()

    /**
     * A task-list item: `- [ ] thing` / `- [x] thing`. The parser has recorded the state since it was written
     * (MdListItem.checked), and the flattener used to turn it into a bullet whose MARKER was the literal string
     * "[x] " - so a README's checklist previewed as punctuation instead of boxes. The pane draws a box now.
     */
    data class Checkbox(val checked: Boolean, val pieces: List<MdPiece>, override val depth: Int, override val quote: Boolean = false, val line: Int = -1) : MdItem()
    data class TableRow(val cells: List<List<MdPiece>>, val header: Boolean, override val depth: Int = 0, override val quote: Boolean = false) : MdItem()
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
        val out = ArrayList<MdItem>(blocks.size)
        walk(blocks, 0, false, out, docPath)
        return out
    }

    private fun walk(blocks: List<MdBlock>, depth: Int, quote: Boolean, out: MutableList<MdItem>, docPath: String?) {
        for (b in blocks) when (b) {
            // AN IMAGE IS DRAWN AS ITS OWN ITEM, so a block that holds nothing but images must not also be drawn as an
            // empty row above them: pieces() contributes nothing for an image, and the pane is a lazy list, so the empty
            // item is a real row of padding - a blank heading line, a bullet with no text. Text beside an image still
            // draws its row, which is where the author's words belong.
            is MdBlock.Heading -> {
                val text = pieces(b.spans)
                if (text.any { it.text.isNotBlank() } || b.spans.none { it is MdSpan.Image })
                    out.add(MdItem.Heading(b.level, text, depth, quote))
                images(b.spans, depth, quote, out, docPath)
            }
            is MdBlock.Paragraph -> {
                val text = pieces(b.spans)
                if (text.any { it.text.isNotBlank() } || b.spans.none { it is MdSpan.Image })
                    out.add(MdItem.Para(text, depth, quote))
                images(b.spans, depth, quote, out, docPath)
            }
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
            is MdBlock.BlockQuote -> walk(b.blocks, depth + 1, true, out, docPath)
            is MdBlock.ListBlock -> b.items.forEachIndexed { i, item ->
                // a task item is a checkbox, not a bullet whose marker happens to be "[x] "
                if (item.checked != null) {
                    val head = item.blocks.firstOrNull()
                    val spans = if (head is MdBlock.Paragraph) pieces(head.spans) else emptyList()
                    if (head is MdBlock.Paragraph && head.spans.any { it is MdSpan.Image } && spans.none { it.text.isNotBlank() }) {
                        // a task item whose only content is a picture: the picture is the item
                        images(head.spans, depth + 1, quote, out, docPath)
                        walk(item.blocks.drop(1), depth + 1, quote, out, docPath)
                        return@forEachIndexed
                    }
                    out.add(MdItem.Checkbox(item.checked == true, spans, depth, quote, item.line))
                    // the same missing call as the bullet: a picture in a task item's own text was dropped
                    if (head is MdBlock.Paragraph) images(head.spans, depth + 1, quote, out, docPath)
                    walk(if (head is MdBlock.Paragraph) item.blocks.drop(1) else item.blocks, depth + 1, quote, out, docPath)
                    return@forEachIndexed
                }
                val marker = if (b.ordered) "${b.start + i}. " else "\u2022 "
                // the first block of the item carries the marker; the rest hang under it
                val first = item.blocks.firstOrNull()
                if (first is MdBlock.Paragraph && first.spans.any { it is MdSpan.Image } && pieces(first.spans).none { it.text.isNotBlank() }) {
                    // an item whose only content is a picture: the picture is the item, not a bullet above it
                    images(first.spans, depth + 1, quote, out, docPath)
                    walk(item.blocks.drop(1), depth + 1, quote, out, docPath)
                    return@forEachIndexed
                }
                if (first is MdBlock.Paragraph) {
                    out.add(MdItem.Bullet(marker, pieces(first.spans), depth, quote))
                    // A PICTURE INSIDE A LIST ITEM WAS NEVER DRAWN AT ALL: the bullet row takes the text pieces and the
                    // item's own images() call was missing, so "- see ![alt](p.png)" showed the words and nothing else.
                    images(first.spans, depth + 1, quote, out, docPath)
                    walk(item.blocks.drop(1), depth + 1, quote, out, docPath)
                } else {
                    out.add(MdItem.Bullet(marker, emptyList(), depth, quote))
                    walk(item.blocks, depth + 1, quote, out, docPath)
                }
            }
            is MdBlock.Table -> {
                out.add(MdItem.TableRow(b.header.map { pieces(it) }, header = true, depth = depth, quote = quote))
                for (r in b.rows) out.add(MdItem.TableRow(r.map { pieces(it) }, header = false, depth = depth, quote = quote))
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
 * Anchors inside one document: a README's table of contents is a list of `[Section](#section)` links, and tapping one
 * used to say "this document, near #section" and leave the reader where they were.
 *
 * The slug is GitHub's rule as far as a reader notices it: lowercase, spaces become hyphens, and everything that is not
 * a letter, a digit, a hyphen or an underscore is dropped.
 */
/**
 * HTML COMMENTS ARE AUTHORING NOTES, NOT CONTENT. A README written from a template is full of them - Best-README-Template
 * opens with `<!-- Improved compatibility of back to top link -->` and carries a `<!-- PROJECT SHIELDS -->` block - and
 * GitHub hides every one. The pane drew them as paragraphs, so the first thing a reader saw was the template's own
 * instructions to itself.
 *
 * REMOVED BY BLANKING, NOT BY DELETING, and that is the whole design. Every character of a comment becomes a space and
 * its newlines stay newlines, so the text the parser sees has exactly the offsets and line numbers the document has. A
 * task item's checkbox ticks the buffer line the parser reported, so deleting a comment would shift every line below it
 * and a tick would edit the wrong line.
 *
 * NOT INSIDE CODE: a fenced block or an inline code span that shows `<!--` is showing it as content, and blanking it
 * would delete code from the preview. Fences are tracked by line, inline spans by counting backticks before the marker
 * on the same line. An unterminated `<!--` blanks to the end of the document, which is what a browser does with the rest
 * of the page.
 */
object MdHtml {

    fun blankComments(text: String): String {
        if (!text.contains("<!--")) return text
        val out = StringBuilder(text.length)
        var fence: String? = null
        var inComment = false
        var i = 0
        while (true) {
            val nl = text.indexOf('\n', i)
            val lineEnd = if (nl < 0) text.length else nl
            val line = text.substring(i, lineEnd)
            val trimmed = line.trimStart()
            val opens = if (trimmed.startsWith("```")) "```" else if (trimmed.startsWith("~~~")) "~~~" else null
            when {
                inComment -> { val (blanked, still) = blankLine(line, true); out.append(blanked); inComment = still }
                fence != null -> { out.append(line); if (opens == fence) fence = null }
                opens != null -> { out.append(line); fence = opens }
                else -> { val (blanked, opened) = blankLine(line, false); out.append(blanked); inComment = opened }
            }
            if (nl < 0) break
            out.append('\n')
            i = lineEnd + 1
        }
        return out.toString()
    }

    /** One line, given whether a comment was already open: (the line with comments blanked, whether one is still open). */
    private fun blankLine(line: String, inComment: Boolean): Pair<String, Boolean> {
        val sb = StringBuilder(line.length)
        var pos = 0
        var inC = inComment
        while (pos < line.length) {
            if (inC) {
                val close = line.indexOf("-->", pos)
                if (close < 0) {
                    for (k in pos until line.length) sb.append(' ')
                    pos = line.length
                } else {
                    for (k in pos until close + 3) sb.append(' ')
                    pos = close + 3
                    inC = false
                }
            } else {
                val at = line.indexOf("<!--", pos)
                if (at < 0) {
                    sb.append(line, pos, line.length)
                    pos = line.length
                } else if (line.substring(pos, at).count { it == '`' } % 2 == 1) {
                    // an odd number of backticks before the marker means it is inside a code span: content, not a comment
                    sb.append(line, pos, at + 4)
                    pos = at + 4
                } else {
                    // the opening marker is blanked too, not dropped: every character keeps its place, so an offset a
                    // find-in-preview match reported still points at the same character of the document
                    sb.append(line, pos, at)
                    for (k in at until at + 4) sb.append(' ')
                    inC = true
                    pos = at + 4
                }
            }
        }
        return sb.toString() to inC
    }
}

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
        val want = slug(fragment.removePrefix("#"))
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
                    MdDisplay(MdFlatten.display(parse(MdHtml.blankComments(text)), docPath), placeholder = false)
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
