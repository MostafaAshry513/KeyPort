package app.keyport.ide

/**
 * Collapse runs of spaces inside a line to one space, for text that arrived double-spaced.
 *
 * Prose pasted out of a PDF, an email or a web page comes with two or three spaces after every full stop, and on a
 * phone fixing that by hand is a caret and a delete per run. This is the cleanup, and it is deliberately narrow:
 *
 *  - LEADING WHITESPACE IS KEPT EXACTLY. Indentation is meaning in code and in a nested list, and a command that
 *    reflowed it would be a command nobody dares run twice.
 *  - TABS ARE NOT TOUCHED. A tab is one character doing the job of several spaces on purpose; collapsing it is the
 *    indentation converter's job, not this one's.
 *  - ONLY RUNS OF TWO OR MORE SPACES CHANGE, and only inside the line, so a single space between words stays a single
 *    space and the text keeps its own line structure.
 *
 * Nothing to collapse answers null so the caller can say so instead of rewriting the buffer with itself.
 */
object SpaceCollapse {
    fun collapse(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        val out = text.split("\n").map { line ->
            val lead = line.takeWhile { it == ' ' || it == '\t' }
            val rest = line.substring(lead.length)
            val fixed = rest.replace(Regex(" {2,}"), " ")
            if (fixed != rest) changed = true
            lead + fixed
        }
        return if (changed) out.joinToString("\n") else null
    }
}
