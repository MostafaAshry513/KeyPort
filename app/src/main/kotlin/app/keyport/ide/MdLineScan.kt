package app.keyport.ide

/**
 * The line and fence scan the Markdown line commands share: where each line starts, what its body is, which lines are
 * inside a fenced code block, and whether a line is a setext underline.
 *
 * WHY IT IS ONE PLACE: the heading cycle and the list-marker cycle both have to refuse a line inside a fence and a line
 * that is already a setext heading, and a fence rule written twice is a fence rule that drifts. `MdTaskToggle` keeps
 * its own copy for the preview's tap path; these two editor commands read this one.
 */
internal object MdLineScan {
    private val FENCE = Regex("^[ \\t]{0,3}(```|~~~)")
    private val SETEXT = Regex("^[ \\t]{0,3}(=+|-+)[ \\t]*$")

    /** Offset of the first character of every line, in order; index 0 is always 0. */
    fun starts(content: String): List<Int> {
        val out = ArrayList<Int>()
        out.add(0)
        for (i in content.indices) if (content[i] == '\n') out.add(i + 1)
        return out
    }

    /** The text of [line] without its newline. */
    fun body(content: String, starts: List<Int>, line: Int): String {
        val s = starts[line]
        var e = content.indexOf('\n', s)
        if (e < 0) e = content.length
        return content.substring(s, e)
    }

    /**
     * One flag per line: true when that line belongs to a fenced code block - the ``` / ~~~ delimiters THEMSELVES and
     * everything between them. A delimiter is flagged because the line commands must not touch it either: a `# ` in
     * front of a closing fence ends the block in the wrong place, which is the same corruption as a heading inside it.
     */
    fun fenced(content: String, starts: List<Int>): BooleanArray {
        val out = BooleanArray(starts.size)
        var inside = false
        for (l in starts.indices) {
            if (FENCE.containsMatchIn(body(content, starts, l))) { inside = !inside; out[l] = true; continue }
            out[l] = inside
        }
        return out
    }

    fun isSetext(body: String): Boolean = SETEXT.containsMatchIn(body)
}
