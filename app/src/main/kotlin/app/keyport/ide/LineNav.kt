package app.keyport.ide

/**
 * Moving the caret to the next or previous blank line (empty or only spaces/tabs) - pure over the document text so
 * the boundary rules can be tested without an editor. The current line is never a candidate, so pressing the command
 * on a blank line moves to the next one rather than staying put; CRLF's `\r` counts as whitespace, and the empty last
 * line a trailing newline leaves is a line like any other.
 */
object LineNav {
    /** Offset of the first blank line's start strictly below/above the caret's line, or null at the document edge. */
    fun blankLine(text: String, caret: Int, down: Boolean): Int? {
        val c = caret.coerceIn(0, text.length)
        val starts = ArrayList<Int>()
        starts.add(0)
        for (i in text.indices) if (text[i] == '\n') starts.add(i + 1)
        var cur = 0
        for (i in starts.indices) if (starts[i] <= c) cur = i else break
        fun blank(i: Int): Boolean {
            val s = starts[i]
            val e = if (i + 1 < starts.size) starts[i + 1] - 1 else text.length
            return text.substring(s, e).isBlank()
        }
        if (down) {
            for (i in cur + 1 until starts.size) if (blank(i)) return starts[i]
        } else {
            for (i in cur - 1 downTo 0) if (blank(i)) return starts[i]
        }
        return null
    }
}
