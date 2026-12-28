package app.keyport.ide

/**
 * Number the selected lines `1. `, `2. `, ... in place, keeping each line's indentation and replacing a number the line
 * already carries.
 *
 * A numbered list typed by hand on a phone means typing the number, the dot and the space at the start of every line,
 * and then fixing them all again after inserting one in the middle. Blank lines are not numbered and do not consume a
 * number (they are spacing, not items), and an existing `1.`/`1)` marker is REPLACED rather than doubled, so running
 * the command twice gives the same answer as running it once.
 *
 * The edits are described against the ORIGINAL text, so the caller applies them in one batch (in reverse) and the whole
 * command is one undo.
 */
object LineNumbers {
    /** [start,end) replaced by [text]; [count] is how many lines were numbered. */
    data class Plan(val edits: List<Edit>, val count: Int) {
        data class Edit(val start: Int, val end: Int, val text: String)
    }

    private val MARKER = Regex("^([ \\t]*)([0-9]{1,9}[.)][ \\t]+)?")

    fun plan(content: String, firstLine: Int, lastLine: Int): Plan {
        if (firstLine < 0 || lastLine < firstLine) return Plan(emptyList(), 0)
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (firstLine > last) return Plan(emptyList(), 0)
        val fenced = MdLineScan.fenced(content, starts)
        val edits = ArrayList<Plan.Edit>()
        var n = 0
        for (l in firstLine..minOf(lastLine, last)) {
            if (fenced[l]) continue
            val body = MdLineScan.body(content, starts, l)
            if (body.isBlank()) continue
            n++
            val s = starts[l]
            val m = MARKER.find(body)!!
            val indent = m.groupValues[1]
            val at = s + indent.length
            val end = s + m.value.length
            edits.add(Plan.Edit(at, end, "$n. "))
        }
        return Plan(edits, n)
    }
}
