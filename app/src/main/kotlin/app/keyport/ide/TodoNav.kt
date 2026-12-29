package app.keyport.ide

/**
 * The next or previous TODO-style marker in the file, so the notes a codebase leaves for itself can be walked.
 *
 * THE LIST THAT IS ALWAYS IN THE COMMENTS AND NEVER IN ONE PLACE. `TODO`, `FIXME`, `XXX` and `HACK` are how a codebase
 * says "not finished" and "do not trust this", and they are scattered by nature - one in a header, one three hundred lines
 * down, one in a test. `Go: Next Comment` finds comments, not the ones that matter; on a phone, scrolling for the marker
 * is one long drag per marker.
 *
 * THE MARKER IS A WORD, NOT A SUBSTRING. `TODO` matches `TODO:`, `TODO(me)` and `todo`, and does NOT match `TODOS` or
 * `mastodon` - the match has to be bounded by something that is not a letter or a digit, or a search for TODO would walk
 * the reader to a variable named `todoCount` and call it a task. The four markers are recognised case-insensitively,
 * because a codebase writes `Todo` and `TODO` in the same file.
 *
 * THE SEARCH STARTS AT THE NEXT LINE AND DOES NOT WRAP, the same rule `Go: Next Comment` follows: a caret already on a
 * marker must move on, and a reader at the last marker is done rather than silently sent back to the top.
 *
 * Nothing to find answers null, and the caller says so.
 */
object TodoNav {
    /** The markers, longest first so `FIXME` is not reported as `FIX`-something. */
    private val MARKERS = listOf("FIXME", "TODO", "HACK", "XXX")

    /** The line and the marker found after [from], or null when there is none. */
    fun step(text: String, from: Int, forward: Boolean): Pair<Int, String>? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        if (forward) {
            var i = from + 1
            while (i < lines.size) { markerIn(lines[i])?.let { return i to it }; i++ }
        } else {
            var i = minOf(from - 1, lines.size - 1)
            while (i >= 0) { markerIn(lines[i])?.let { return i to it }; i-- }
        }
        return null
    }

    /** The first marker in [line], or null. Exposed because the caller reports which one it found. */
    fun markerIn(line: String): String? {
        val upper = line.uppercase()
        for (m in MARKERS) {
            var at = upper.indexOf(m)
            while (at >= 0) {
                val before = if (at == 0) null else upper[at - 1]
                val afterAt = at + m.length
                val after = if (afterAt >= upper.length) null else upper[afterAt]
                val boundedBefore = before == null || !before.isLetterOrDigit()
                val boundedAfter = after == null || !after.isLetterOrDigit()
                if (boundedBefore && boundedAfter) return m
                at = upper.indexOf(m, at + 1)
            }
        }
        return null
    }
}
