package app.keyport.ide

/**
 * "Insert Line Above" and "Insert Line Below" for a set of carets: one new line per caret's own line, carrying that
 * line's indentation, with every caret left on the new line at the indentation's end.
 *
 * The single-caret command opened a line under the primary only, so a reader with several carets - Alt+Click,
 * Ctrl+Alt+Down, or "Add a Cursor on Each Selected Line" - had to open the rest one at a time. Two carets on ONE line
 * open one line, not two: the line is what gets a neighbour, and both carets land on it together ([MultiOps.normalize]
 * then merges them, which is the honest answer - they are in the same place).
 *
 * The edits are described against the ORIGINAL text, so the caller applies them in one batch (in reverse) and the whole
 * command is one undo. The carets come back as offsets in the text AFTER those edits, which is why the final text is
 * built here once: a new line does not exist in the original, so no shift rule can name its offsets.
 */
object InsertLineAll {
    data class Plan(val reps: List<Rep>, val carets: List<Sel>)

    fun plan(text: String, sels: List<Sel>, below: Boolean): Plan {
        if (sels.isEmpty()) return Plan(emptyList(), sels)
        val starts = ArrayList<Int>()
        starts.add(0)
        for (i in text.indices) if (text[i] == '\n') starts.add(i + 1)
        val lineOf = { off: Int ->
            var lo = 0
            var hi = starts.size - 1
            val o = off.coerceIn(0, text.length)
            while (lo < hi) {
                val mid = (lo + hi + 1) / 2
                if (starts[mid] <= o) lo = mid else hi = mid - 1
            }
            lo
        }
        val refLine = sels.map { lineOf(if (below) it.end else it.start) }
        val lines = refLine.distinct().sorted()
        val reps = ArrayList<Rep>()
        val indentOf = HashMap<Int, String>()
        for (l in lines) {
            val ls = starts[l]
            val le = if (l + 1 < starts.size) starts[l + 1] - 1 else text.length
            val indent = text.substring(ls, le).takeWhile { it == ' ' || it == '\t' }
            indentOf[l] = indent
            if (below) reps.add(Rep(le, le, "\n" + indent)) else reps.add(Rep(ls, ls, indent + "\n"))
        }
        // The final text, so each caret can be named by the line it now sits on instead of by arithmetic.
        val sb = StringBuilder(text)
        for (r in reps.asReversed()) sb.replace(r.start, r.end, r.text)
        val finalText = sb.toString()
        val finalStarts = ArrayList<Int>()
        finalStarts.add(0)
        for (i in finalText.indices) if (finalText[i] == '\n') finalStarts.add(i + 1)
        val carets = sels.indices.map { i ->
            val l = refLine[i]
            val before = lines.count { if (below) it <= l else it < l }
            val finalLine = l + before
            val col = indentOf.getValue(l).length
            val at = finalStarts[finalLine] + col
            Sel(at, at)
        }
        return Plan(reps, carets)
    }
}
