package app.keyport.ide

/**
 * Cycle the ATX heading level of the lines a reader has selected: `# ` -> `## ` -> `### ` -> plain -> `# `.
 *
 * On a phone the marker sits at column 0, which is the one column a soft keyboard makes expensive to reach, so
 * "make this line a heading" and "make it stop being one" both need a command. The cycle is fixed and short on
 * purpose: a reader who presses it four times is back where they started, and nothing else in the line moves -
 * every byte after the marker comes back as it went in.
 *
 * WHAT IS REFUSED, because the caller writes the result into the open buffer and a heading in the wrong place
 * corrupts a document the reader is not looking at:
 *  - a line inside a fenced code block (` ``` ` / `~~~`) draws as code, so a `#` there is text;
 *  - a blank line has no text to head;
 *  - a line that is already a SETEXT heading (the next line is `===` or `---`) is left alone: adding an ATX marker
 *    above it would give one heading two markers.
 *
 * The edits are described against the ORIGINAL text, so the caller applies them in one batch (in reverse order) and
 * the whole cycle is one undo. The line and fence scan is [MdLineScan]'s, shared with the list-marker cycle.
 */
object MdHeading {
    /** [start,end) replaced by [text]; [level] is the level AFTER the edit, 0 when the marker was removed. */
    data class Edit(val start: Int, val end: Int, val text: String, val level: Int)

    private val ATX = Regex("^([ \\t]{0,3})(#{1,6})([ \\t]+|$)")

    fun plan(content: String, firstLine: Int, lastLine: Int): List<Edit> {
        if (firstLine < 0 || lastLine < firstLine) return emptyList()
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (firstLine > last) return emptyList()
        val from = firstLine
        val to = minOf(lastLine, last)
        val fenced = MdLineScan.fenced(content, starts)
        val out = ArrayList<Edit>()
        for (l in from..to) {
            if (fenced[l]) continue
            val body = MdLineScan.body(content, starts, l)
            if (body.isBlank()) continue
            if (l + 1 <= last && MdLineScan.isSetext(MdLineScan.body(content, starts, l + 1))) continue
            val s = starts[l]
            val m = ATX.find(body)
            if (m != null) {
                val indent = m.groupValues[1]
                val level = m.groupValues[2].length
                val newLevel = if (level >= 3) 0 else level + 1
                val marker = if (newLevel == 0) "" else "#".repeat(newLevel) + " "
                out.add(Edit(s + indent.length, s + m.value.length, marker, newLevel))
            } else {
                val at = s + body.takeWhile { it == ' ' || it == '\t' }.length
                out.add(Edit(at, at, "# ", 1))
            }
        }
        return out
    }
}
