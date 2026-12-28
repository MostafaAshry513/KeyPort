package app.keyport.ide

/**
 * Quote or unquote the lines a reader has selected: `> ` in front of each line, or off it again.
 *
 * The third column-0 marker after the heading and the list: quoting a paragraph while writing a note on a phone means
 * tapping to the shallowest column of every line, and a quote of several lines means doing it once per line. Two
 * states only, because a quote is a yes/no - and the whole selection goes one way, decided by whether EVERY eligible
 * line already carries the marker, so a half-quoted block becomes a quoted block instead of flipping line by line.
 *
 * WHAT IS REFUSED, because the caller writes the result into the open buffer: a line inside a fenced code block (a `>`
 * there is text), and a blank line (a quote of nothing is not a quote). The line and fence scan is [MdLineScan]'s, the
 * same one the heading and list cycles read.
 *
 * The edits are described against the ORIGINAL text, so the caller applies them in one batch (in reverse) and the whole
 * command is one undo.
 */
object MdQuote {
    /** [start,end) replaced by [text]; [quoted] is the state AFTER the edit. */
    data class Edit(val start: Int, val end: Int, val text: String, val quoted: Boolean)

    private val MARKER = Regex("^([ \\t]*)(>[ \\t]?)")

    fun plan(content: String, firstLine: Int, lastLine: Int): List<Edit> {
        if (firstLine < 0 || lastLine < firstLine) return emptyList()
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (firstLine > last) return emptyList()
        val to = minOf(lastLine, last)
        val fenced = MdLineScan.fenced(content, starts)
        val lines = (firstLine..to).filter { l ->
            !fenced[l] && MdLineScan.body(content, starts, l).isNotBlank()
        }
        if (lines.isEmpty()) return emptyList()
        val all = lines.all { MARKER.containsMatchIn(MdLineScan.body(content, starts, it)) }
        val out = ArrayList<Edit>()
        for (l in lines) {
            val body = MdLineScan.body(content, starts, l)
            val s = starts[l]
            val m = MARKER.find(body)
            if (all) {
                if (m != null) out.add(Edit(s + m.groupValues[1].length, s + m.value.length, "", false))
            } else if (m == null) {
                val at = s + body.takeWhile { it == ' ' || it == '\t' }.length
                out.add(Edit(at, at, "> ", true))
            }
        }
        return out
    }
}
