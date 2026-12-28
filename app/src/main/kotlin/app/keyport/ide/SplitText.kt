package app.keyport.ide

/**
 * Split the selected text into one item per line at a delimiter: `a, b, c` becomes three lines.
 *
 * The inverse of Join Lines, and the command a phone needs when a comma-separated list arrives as one long line -
 * retyping it as a list means placing the caret at every comma. The delimiter is LITERAL text, not a regular
 * expression: a reader typing `|` or `.` means that character, and a regex would make `.` match everything and `|`
 * match the empty string.
 *
 * EVERY line of the selection is split, so a block of `a,b` lines becomes a flat list of items; each item is trimmed
 * (a space after the comma is punctuation, not content), and empty items are dropped (`a,,b` and a trailing comma are
 * what a hand-typed list looks like). Nothing is returned when the delimiter is empty or when no line contains it -
 * the caller says so instead of replacing the selection with itself.
 */
object SplitText {
    fun split(text: String, delimiter: String): String? {
        if (delimiter.isEmpty()) return null
        var found = false
        val out = ArrayList<String>()
        for (line in text.split('\n')) {
            if (!line.contains(delimiter)) { if (line.isNotBlank()) out.add(line.trim()); continue }
            found = true
            for (piece in line.split(delimiter)) {
                val t = piece.trim()
                if (t.isNotEmpty()) out.add(t)
            }
        }
        if (!found || out.isEmpty()) return null
        return out.joinToString("\n")
    }
}
