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
 * the whole cycle is one undo.
 */
object MdHeading {
    /** [start,end) replaced by [text]; [level] is the level AFTER the edit, 0 when the marker was removed. */
    data class Edit(val start: Int, val end: Int, val text: String, val level: Int)

    private val ATX = Regex("^([ \\t]{0,3})(#{1,6})([ \\t]+|$)")
    private val FENCE = Regex("^[ \\t]{0,3}(```|~~~)")
    private val SETEXT = Regex("^[ \\t]{0,3}(=+|-+)[ \\t]*$")

    fun plan(content: String, firstLine: Int, lastLine: Int): List<Edit> {
        if (firstLine < 0 || lastLine < firstLine) return emptyList()
        val starts = ArrayList<Int>()
        starts.add(0)
        for (i in content.indices) if (content[i] == '\n') starts.add(i + 1)
        val last = starts.size - 1
        if (firstLine > last) return emptyList()
        val from = firstLine
        val to = minOf(lastLine, last)
        val out = ArrayList<Edit>()
        var fenced = false
        for (l in 0..to) {
            val s = starts[l]
            var e = content.indexOf('\n', s)
            if (e < 0) e = content.length
            val body = content.substring(s, e)
            if (FENCE.containsMatchIn(body)) { fenced = !fenced; continue }
            if (l < from || fenced) continue
            if (body.isBlank()) continue
            val next = if (l + 1 <= last) {
                val ns = starts[l + 1]
                var ne = content.indexOf('\n', ns)
                if (ne < 0) ne = content.length
                content.substring(ns, ne)
            } else null
            if (next != null && SETEXT.containsMatchIn(next)) continue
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
