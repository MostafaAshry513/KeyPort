package app.keyport.ide

/**
 * Cycle the list marker of the lines a reader has selected: plain -> `- ` -> `1. ` -> `- [ ] ` -> plain.
 *
 * The same reason the heading cycle exists: every one of these markers starts at the shallowest column of the line,
 * which on a phone is the column a soft keyboard makes expensive to reach, and a note is where a reader wants a
 * bullet, then a number, then a checkbox, without leaving the buffer. Four presses come back to where they started,
 * and nothing but the marker moves - the text of the line, its indentation and its trailing spaces come back as they
 * went in.
 *
 * WHAT IS REFUSED, because the caller writes the result into the open buffer:
 *  - a line inside a fenced code block (` ``` ` / `~~~`), where a `-` is text;
 *  - a blank line, which has nothing to mark;
 *  - a line that is already an ATX heading (`# `): turning a heading into a bullet would silently delete the heading,
 *    and the heading cycle is the command that owns that marker;
 *  - a line that is already a SETEXT heading (the next line is `===` or `---`), for the same reason the heading cycle
 *    refuses it.
 *
 * The edits are described against the ORIGINAL text, so the caller applies them in one batch (in reverse order) and
 * the whole cycle is one undo. The line and fence scan is [MdLineScan]'s, shared with the heading cycle.
 */
object MdList {
    /** [start,end) replaced by [text]; [kind] is the marker AFTER the edit: "none", "bullet", "number" or "task". */
    data class Edit(val start: Int, val end: Int, val text: String, val kind: String)

    /** marker + one space run, indented for a nested item: `- `, `* `, `+ `, `1. `, `1) `, `- [ ] `. */
    private val MARKER = Regex("^([ \\t]*)([-*+]|[0-9]{1,9}[.)])([ \\t]+)(\\[[ xX]\\][ \\t]+)?")
    private val ATX = Regex("^[ \\t]{0,3}#{1,6}([ \\t]+|$)")

    fun plan(content: String, firstLine: Int, lastLine: Int): List<Edit> {
        if (firstLine < 0 || lastLine < firstLine) return emptyList()
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (firstLine > last) return emptyList()
        val to = minOf(lastLine, last)
        val fenced = MdLineScan.fenced(content, starts)
        val out = ArrayList<Edit>()
        for (l in firstLine..to) {
            if (fenced[l]) continue
            val body = MdLineScan.body(content, starts, l)
            if (body.isBlank()) continue
            if (ATX.containsMatchIn(body)) continue
            if (l + 1 <= last && MdLineScan.isSetext(MdLineScan.body(content, starts, l + 1))) continue
            val s = starts[l]
            val m = MARKER.find(body)
            if (m == null) {
                val at = s + body.takeWhile { it == ' ' || it == '\t' }.length
                out.add(Edit(at, at, "- ", "bullet"))
                continue
            }
            val indent = m.groupValues[1]
            val bullet = m.groupValues[2]
            val box = m.groupValues[4]
            val next = when {
                box.isNotEmpty() -> "" to "none"
                bullet[0].isDigit() -> "- [ ] " to "task"
                else -> "1. " to "number"
            }
            out.add(Edit(s + indent.length, s + m.value.length, next.first, next.second))
        }
        return out
    }
}
