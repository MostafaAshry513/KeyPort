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

/** A block flattened to what the view draws. Mirrors MdBlock, but inline spans are pieces. */
sealed class MdRow {
    data class Heading(val level: Int, val pieces: List<MdPiece>) : MdRow()
    data class Para(val pieces: List<MdPiece>) : MdRow()
    data class Code(val code: String) : MdRow()
    data class Quote(val rows: List<MdRow>) : MdRow()
    data class Bullets(val ordered: Boolean, val start: Int, val items: List<Item>) : MdRow() {
        data class Item(val rows: List<MdRow>, val checked: Boolean?)
    }
    data class Table(val header: List<List<MdPiece>>, val align: List<MdAlign>, val rows: List<List<List<MdPiece>>>) : MdRow()
    object Rule : MdRow() {
        override fun toString() = "Rule"
    }
    /** The first lines of the document, drawn dimmed while the real model is being built. */
    data class Pending(val lines: List<String>) : MdRow()
}

/**
 * What the preview pane draws. [placeholder] is true while [rows] is the quick first-lines stand-in
 * rather than the parsed document.
 */
data class MdDisplay(val rows: List<MdRow>, val placeholder: Boolean = false) {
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
            return MdDisplay(listOf(MdRow.Pending(lines)), placeholder = true)
        }
    }
}

/** Flattens the parser's model into the display model. Runs on the worker thread. */
object MdFlatten {
    fun display(blocks: List<MdBlock>): List<MdRow> = blocks.map { row(it) }

    private fun row(b: MdBlock): MdRow = when (b) {
        is MdBlock.Heading -> MdRow.Heading(b.level, pieces(b.spans))
        is MdBlock.Paragraph -> MdRow.Para(pieces(b.spans))
        is MdBlock.CodeBlock -> MdRow.Code(b.code)
        is MdBlock.BlockQuote -> MdRow.Quote(b.blocks.map { row(it) })
        is MdBlock.ListBlock -> MdRow.Bullets(
            ordered = b.ordered,
            start = b.start,
            items = b.items.map { MdRow.Bullets.Item(it.blocks.map { r -> row(r) }, it.checked) },
        )
        is MdBlock.Table -> MdRow.Table(
            header = b.header.map { pieces(it) },
            align = b.align,
            rows = b.rows.map { r -> r.map { pieces(it) } },
        )
        is MdBlock.ThematicBreak -> MdRow.Rule
    }

    /** Inline spans to a flat piece list; nested styles accumulate into the flags. */
    fun pieces(spans: List<MdSpan>): List<MdPiece> {
        val out = ArrayList<MdPiece>(spans.size)
        walk(spans, false, false, false, null, out)
        return out
    }

    private fun walk(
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
            is MdSpan.Bold -> walk(s.children, true, italic, strike, link, out)
            is MdSpan.Italic -> walk(s.children, bold, true, strike, link, out)
            is MdSpan.Strike -> walk(s.children, bold, italic, true, link, out)
            is MdSpan.Link -> walk(s.children, bold, italic, strike, s.url, out)
            is MdSpan.Image -> out.add(MdPiece("[image: ${s.alt}]", bold, italic, strike, false, s.url))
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

        override fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay {
            val mine = synchronized(this) { ++seq }
            // A re-preview keeps what is on screen; a first preview shows the top of the document.
            val shown = previous?.takeUnless { it.placeholder } ?: MdDisplay.pending(text)
            executor.execute {
                if (mine != seq) return@execute
                val model = try {
                    MdDisplay(MdFlatten.display(parse(text)), placeholder = false)
                } catch (t: Throwable) {
                    // A parser bug must not take the pane down or leave it stuck on the stand-in.
                    MdDisplay(listOf(MdRow.Para(listOf(MdPiece("Preview failed: ${t.message ?: t.javaClass.simpleName}")))),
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
