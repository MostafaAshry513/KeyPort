package app.keyport.ide

/**
 * A line range typed by a reader: `40-52`, `40`, or `40:52`, turned into 0-based line indices inside the document.
 *
 * Selecting an exact block on a phone means dragging two handles to the right rows, and a review comment or a copy that
 * says "lines 40 to 52" is a range the reader already has in their head. This is the parser for the prompt that asks for
 * it, kept pure so the refusals are testable: a range that runs backwards is swapped rather than refused (a reader who
 * typed `52-40` meant the same block), a range past the end is CLAMPED to the last line (the document is the authority
 * on how many lines it has), and anything that is not two numbers is refused.
 */
object LineRange {
    /** [first] and [last] are 0-based and inclusive, already ordered and clamped. */
    data class Range(val first: Int, val last: Int) {
        val count: Int get() = last - first + 1
    }

    fun parse(spec: String, lineCount: Int): Range? {
        if (lineCount <= 0) return null
        val t = spec.trim()
        if (t.isEmpty()) return null
        val parts = t.split('-', ':').map { it.trim() }
        if (parts.size > 2) return null
        val a = parts[0].toIntOrNull() ?: return null
        val b = if (parts.size == 2) (parts[1].toIntOrNull() ?: return null) else a
        if (a < 1 || b < 1) return null
        val lo = minOf(a, b) - 1
        val hi = maxOf(a, b) - 1
        val last = lineCount - 1
        if (lo > last) return null
        return Range(lo, minOf(hi, last))
    }
}
