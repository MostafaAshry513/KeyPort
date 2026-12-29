package app.keyport.ide

/**
 * A STYLED RUN OF A FENCED CODE BLOCK: the characters from [start] up to but not including [end], and a colour
 * [colorIndex] into whatever palette the pane is drawing with.
 *
 * WHY AN INDEX AND NOT A COLOUR. The colour a token gets belongs to the editor's theme, and the theme can change while
 * the pane is open. An analyzer hands back a scope; the pane asks this file which slot that scope is, and looks the
 * colour up at draw time. A span that carried an int colour would be a span that has to be recomputed on a theme
 * change, and the recompute is the whole block re-analyzed.
 *
 * The analyzer itself is not here on purpose: it is Sora's TextMate analyzer, which needs the Android SDK, and this
 * file is the part that can be measured on a plain JVM. What the analyzer hands back is not trustworthy either - a
 * block can be re-analyzed while the text under it changed, so the runs can be out of order, overlap, run past the end
 * of the text, or be empty - and [normalise] is where that is settled once, in one place, instead of in the drawing
 * code where a bad range is an exception on a phone.
 */
data class MdCodeSpan(val start: Int, val end: Int, val colorIndex: Int)

object MdCodeSpans {

    /** The block's own colour: what a run that is not inside any span is drawn with. */
    const val PLAIN = 0

    /** The palette has PLAIN plus these eight slots; a scope outside the eight is drawn plain rather than guessed. */
    const val PALETTE_SIZE = 9

    const val COMMENT = 1
    const val STRING = 2
    const val KEYWORD = 3
    const val NUMBER = 4
    const val FUNCTION = 5
    const val TYPE = 6
    const val VARIABLE = 7
    const val PUNCTUATION = 8

    /**
     * THE SLOT A TEXTMATE SCOPE IS DRAWN IN, by its leading segments.
     *
     * A scope is a dot-separated path and the first segment is the family: `comment.line.double-slash.kotlin` is a
     * comment, `constant.numeric.hex` is a number, `entity.name.function` is a function name. Matching the family
     * rather than the whole path is what keeps this table short and what makes an unseen language work: a grammar
     * nobody has tested still says `string` and `keyword`, and those are the two a reader needs most.
     *
     * `constant` is split because a number and a language constant (`true`, `null`) are different colours in every
     * theme the editor ships, and a scope this table does not know is PLAIN - not the nearest guess, because a wrong
     * colour on a token is worse than the block's own colour.
     */
    fun indexFor(scope: String?): Int {
        val s = scope?.trim()?.lowercase().orEmpty()
        if (s.isEmpty()) return PLAIN
        val head = s.substringBefore('.')
        val second = s.split('.').getOrNull(1).orEmpty()
        return when {
            head == "comment" -> COMMENT
            head == "string" -> STRING
            head == "keyword" || head == "storage" -> KEYWORD
            head == "constant" && second == "numeric" -> NUMBER
            head == "constant" -> NUMBER
            head == "entity" && second == "name" -> if (s.contains("function") || s.contains("method")) FUNCTION else TYPE
            head == "entity" -> TYPE
            head == "support" -> TYPE
            head == "variable" -> VARIABLE
            head == "punctuation" || head == "operator" -> PUNCTUATION
            else -> PLAIN
        }
    }

    /**
     * WHAT THE PANE ACTUALLY DRAWS, from what an analyzer said.
     *
     * Drops a run that is empty or inverted, clamps one that runs past the end of the text (a re-analysis that raced
     * an edit does this), sorts what is left by position, and resolves an overlap by keeping the run that starts first
     * and cutting the later one where they meet. Overlapping styled runs are not something a text widget can draw: it
     * takes a list of non-overlapping ranges, and a list that overlaps is either an exception or silently one colour.
     */
    fun normalise(spans: List<MdCodeSpan>, length: Int): List<MdCodeSpan> {
        if (length <= 0) return emptyList()
        val kept = ArrayList<MdCodeSpan>(spans.size)
        for (s in spans) {
            // NO CLAMP HERE. The merge loop below starts at reached = 0 and takes maxOf(s.start, reached), so a span
            // that arrives with a negative start is floored there. Two clamps where one suffices is a line the next
            // reader treats as load-bearing and is afraid to touch - the mutation that removed this one changed nothing
            // observable, and MdCodeSpansTest.aSpanThatStartsBeforeTheTextIsClampedToItsStart pins the behaviour that
            // matters either way.
            val start = s.start
            val end = minOf(length, s.end)
            if (end > start) kept.add(MdCodeSpan(start, end, s.colorIndex))
        }
        kept.sortWith(compareBy({ it.start }, { it.end }))
        val out = ArrayList<MdCodeSpan>(kept.size)
        var reached = 0
        for (s in kept) {
            val start = maxOf(s.start, reached)
            if (s.end > start) {
                out.add(MdCodeSpan(start, s.end, s.colorIndex))
                reached = s.end
            }
        }
        return out
    }

    /**
     * THE BLOCK AS CONSECUTIVE RUNS: the styled ones and the plain ones between them, in order, covering every
     * character once. A caller that builds the whole string in one pass wants this rather than two lists it has to
     * interleave itself - and interleaving is where a character goes missing.
     */
    fun runs(spans: List<MdCodeSpan>, length: Int): List<MdCodeSpan> =
        (normalise(spans, length) + gaps(spans, length)).sortedBy { it.start }

    /**
     * THE PART OF A BLOCK'S SPANS THAT FALLS INSIDE ONE SLICE, moved to the slice's own origin.
     *
     * A long block is tokenized whole - a slice has no state of its own, so tokenizing per slice would lose the block
     * comment on the second slice - and then each slice is drawn with the runs that belong to it. A run that starts
     * before the slice and ends inside it is cut at the slice's start, and the result is shifted so it indexes the
     * slice's text rather than the block's.
     */
    fun clip(spans: List<MdCodeSpan>, start: Int, end: Int): List<MdCodeSpan> {
        if (end <= start) return emptyList()
        val out = ArrayList<MdCodeSpan>()
        for (s in spans) {
            val from = maxOf(s.start, start)
            val to = minOf(s.end, end)
            if (to > from) out.add(MdCodeSpan(from - start, to - start, s.colorIndex))
        }
        return out
    }

    /**
     * THE RUNS BETWEEN THE STYLED ONES. A text widget that draws only the styled ranges leaves the gaps to whatever
     * default it has, which is right - but a caller that wants to build the whole string in one pass needs to know
     * where the plain parts are, and a test that asserts "the spans cover the block" needs it even more: the union of
     * these and [normalise]'s output is the block, and that is the property worth holding.
     */
    fun gaps(spans: List<MdCodeSpan>, length: Int): List<MdCodeSpan> {
        if (length <= 0) return emptyList()
        val normal = normalise(spans, length)
        val out = ArrayList<MdCodeSpan>()
        var at = 0
        for (s in normal) {
            if (s.start > at) out.add(MdCodeSpan(at, s.start, PLAIN))
            at = s.end
        }
        if (at < length) out.add(MdCodeSpan(at, length, PLAIN))
        return out
    }
}
