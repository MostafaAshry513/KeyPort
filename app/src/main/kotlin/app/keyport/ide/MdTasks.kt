package app.keyport.ide

/**
 * Tick or untick every task item in the selected lines, in one edit.
 *
 * A checklist on a phone is a shopping list or a todo list, and ticking it one box at a time is the gesture this
 * replaces: `Markdown: Toggle Task Checkbox at Caret` answers the caret's own line, and the marker cycle answers what
 * kind of line it is, but nothing answered "these ten are done".
 *
 * THE WHOLE SELECTION GOES ONE WAY, the rule the line-comment command uses: when EVERY task line in the range is
 * already ticked the batch is unticked, otherwise every box in it is ticked. A half-ticked list therefore becomes a
 * fully ticked one instead of flipping each box to the other state, which is what a reader means by "tick these".
 *
 * Only task lines are touched - a plain bullet, a paragraph or a fenced block is left exactly as it is, and a range
 * with no task item answers null so the caller can say so instead of rewriting the buffer with itself.
 */
object MdTasks {
    /** [start,end) is the box character; [text] is what replaces it; [ticked] is the state AFTER the edit. */
    data class Edit(val start: Int, val end: Int, val text: String, val ticked: Boolean)

    private val TASK = Regex("^([ \\t]*(?:[-*+]|[0-9]{1,9}[.)])[ \\t]+)\\[([ xX])\\]")

    /** The most items one command will insert, so a mistyped count cannot fill the buffer. */
    const val MAX_INSERT = 50

    /**
     * [n] empty task lines, ready to type into: `- [ ] ` on each, separated by newlines and with no trailing one, so the
     * caller can put the caret after the first marker and the reader types the items in order.
     */
    fun insert(n: Int): String {
        val count = n.coerceIn(1, MAX_INSERT)
        return (1..count).joinToString("\n") { "- [ ] " }
    }

    fun plan(content: String, firstLine: Int, lastLine: Int): List<Edit>? {
        if (firstLine < 0 || lastLine < firstLine) return null
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (firstLine > last) return null
        val fenced = MdLineScan.fenced(content, starts)
        val boxes = ArrayList<Triple<Int, Boolean, Int>>()   // offset, ticked, line
        for (l in firstLine..minOf(lastLine, last)) {
            if (fenced[l]) continue
            val m = TASK.find(MdLineScan.body(content, starts, l)) ?: continue
            val ticked = m.groupValues[2] != " "
            boxes.add(Triple(starts[l] + m.groups[2]!!.range.first, ticked, l))
        }
        if (boxes.isEmpty()) return null
        val allTicked = boxes.all { it.second }
        val want = !allTicked
        return boxes.map { Edit(it.first, it.first + 1, if (want) "x" else " ", want) }
    }
}
