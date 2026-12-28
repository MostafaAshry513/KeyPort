package app.keyport.ide

/**
 * The indent and outdent edits for a set of carets, as one replacement list plus the carets in the text that results.
 *
 * Tab, Ctrl+] and Ctrl+[ indented only the primary caret's lines, so a reader with several carets - built with Alt+Click,
 * Ctrl+Alt+Down or "Add a Cursor on Each Selected Line" - had to indent each line on its own. This plans the whole
 * batch: every line any caret touches is indented once (a line two carets share is indented once, not twice), the edits
 * are described against the ORIGINAL text so the caller applies them in one batch and one undo, and each caret is
 * carried to where its own text went.
 *
 * OUTDENT REMOVES WHAT THE INDENT STYLE SAYS IS ONE LEVEL ([outdent] is the caller's rule, `IndentStyle.outdentChars`),
 * and a caret that sat inside the removed whitespace lands at the start of its line rather than before it: the caret
 * follows its text, and that text now begins at the line start.
 */
object IndentAll {
    data class Plan(val reps: List<Rep>, val carets: List<Sel>)

    fun plan(text: String, sels: List<Sel>, unit: String, out: Boolean, outdent: (String) -> Int): Plan {
        if (sels.isEmpty()) return Plan(emptyList(), sels)
        val lines = sortedSetOf<Int>()
        for (s in sels) {
            val a = lineOf(text, s.start.coerceIn(0, text.length))
            val b = lineOf(text, s.end.coerceIn(0, text.length))
            for (l in a..b) lines.add(l)
        }
        val reps = ArrayList<Rep>()
        for (l in lines) {
            val ls = lineStart(text, l)
            val body = lineBody(text, l)
            if (!out) {
                if (body.isNotEmpty()) reps.add(Rep(ls, ls, unit))
            } else {
                val n = outdent(body).coerceIn(0, body.length)
                if (n > 0) reps.add(Rep(ls, ls + n, ""))
            }
        }
        val carets = sels.map { Sel(TextShift.apply(it.anchor, reps), TextShift.apply(it.head, reps)) }
        return Plan(reps, carets)
    }

    private fun lineStart(text: String, line: Int): Int {
        var i = 0
        var l = 0
        while (l < line && i < text.length) {
            if (text[i] == '\n') l++
            i++
        }
        return i
    }

    private fun lineBody(text: String, line: Int): String {
        val s = lineStart(text, line)
        var e = s
        while (e < text.length && text[e] != '\n') e++
        return text.substring(s, e)
    }

    private fun lineOf(text: String, off: Int): Int {
        var l = 0
        for (i in 0 until off) if (text[i] == '\n') l++
        return l
    }
}
