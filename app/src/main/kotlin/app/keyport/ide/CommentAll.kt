package app.keyport.ide

/**
 * The line-comment edits for a set of carets, as one replacement list plus the carets in the text that results.
 *
 * Ctrl+/ commented only the primary caret's lines, so a reader with several carets - Alt+Click, Ctrl+Alt+Down, or
 * "Add a Cursor on Each Selected Line" - commented one block and left the others alone. This plans the whole batch
 * over the union of the lines any caret touches: when EVERY non-blank line already carries the prefix the batch is
 * uncommented, otherwise every line gets the prefix at the shallowest indentation of the batch (the same column rule
 * the single-caret path uses). A line two carets share is edited once.
 *
 * ONLY THE LINE PREFIX IS PLANNED HERE. A language with no line prefix (HTML, XML, CSS, Markdown) is commented by
 * wrapping a range in a block delimiter, which is a different edit shape; the caller keeps that path on the primary
 * caret rather than guessing what several wrapped ranges would mean.
 */
object CommentAll {
    data class Plan(val reps: List<Rep>, val carets: List<Sel>, val commented: Boolean)

    fun plan(text: String, sels: List<Sel>, prefix: String): Plan {
        if (sels.isEmpty() || prefix.isEmpty()) return Plan(emptyList(), sels, false)
        val bare = prefix.trim()
        val starts = ArrayList<Int>()
        starts.add(0)
        for (i in text.indices) if (text[i] == '\n') starts.add(i + 1)
        val lines = sortedSetOf<Int>()
        for (s in sels) {
            val a = lineOf(text, starts, s.start.coerceIn(0, text.length))
            val b = lineOf(text, starts, s.end.coerceIn(0, text.length))
            for (l in a..b) if (lineBody(text, starts, l).isNotBlank()) lines.add(l)
        }
        if (lines.isEmpty()) return Plan(emptyList(), sels, false)
        val all = lines.all { lineBody(text, starts, it).trimStart().startsWith(bare) }
        val reps = ArrayList<Rep>()
        if (all) {
            for (l in lines) {
                val ls = starts[l]
                val body = lineBody(text, starts, l)
                val i = body.indexOf(bare)
                if (i < 0) continue
                val end = if (body.startsWith(" ", i + bare.length)) i + bare.length + 1 else i + bare.length
                reps.add(Rep(ls + i, ls + end, ""))
            }
        } else {
            val col = lines.minOf { l -> lineBody(text, starts, l).let { it.length - it.trimStart().length } }
            for (l in lines) reps.add(Rep(starts[l] + col, starts[l] + col, prefix))
        }
        val carets = sels.map { Sel(TextShift.apply(it.anchor, reps), TextShift.apply(it.head, reps)) }
        return Plan(reps, carets, !all)
    }

    private fun lineOf(text: String, starts: List<Int>, off: Int): Int {
        var lo = 0
        var hi = starts.size - 1
        while (lo < hi) {
            val mid = (lo + hi + 1) / 2
            if (starts[mid] <= off) lo = mid else hi = mid - 1
        }
        return lo
    }

    private fun lineBody(text: String, starts: List<Int>, line: Int): String {
        val s = starts[line]
        var e = text.indexOf('\n', s)
        if (e < 0) e = text.length
        return text.substring(s, e)
    }
}
