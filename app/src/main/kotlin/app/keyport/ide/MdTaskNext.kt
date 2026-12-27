package app.keyport.ide

/**
 * The next task line of a Markdown checklist, pure over the document text.
 *
 * A caret on `- [ ] item` continues the list with the same indentation and bullet and a fresh empty box; an ordered
 * item's number is incremented (`9. [x]` -> `10. [ ]`). Items inside a fenced code block are refused (a box there is
 * code, not a task), as is any line that is not a task item, so the command never guesses a marker for prose. The
 * return is the marker line to append after a newline (without the newline itself); the caller inserts it and puts
 * the caret at its end.
 */
object MdTaskNext {
    private val TASK = Regex("^([ \\t]*)([-*+]|(\\d{1,9})([.)]))[ \\t]+\\[[ xX]\\](?:[ \\t].*)?$")
    private val FENCE = Regex("^[ \\t]{0,3}(```|~~~)")

    fun continuation(content: String, line: Int): String? {
        if (line < 0) return null
        val lines = content.split("\n")
        if (line !in lines.indices) return null
        var fenced = false
        for (i in 0 until line) if (FENCE.containsMatchIn(lines[i])) fenced = !fenced
        if (fenced) return null
        val m = TASK.matchEntire(lines[line]) ?: return null
        val indent = m.groupValues[1]
        val bullet = m.groupValues[2]
        val marker = if (bullet[0].isDigit()) {
            val n = m.groupValues[3].toIntOrNull() ?: return null
            if (n >= 999_999_999) return null
            "${n + 1}${m.groupValues[4]}"
        } else bullet
        return "$indent$marker [ ] "
    }
}
