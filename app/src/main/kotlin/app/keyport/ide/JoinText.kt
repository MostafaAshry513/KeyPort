package app.keyport.ide

/**
 * The selected lines joined with a separator the reader chooses: `a`, `b`, `c` becomes `a, b, c`.
 *
 * `Join Lines` joins with a single space, which is right for prose and wrong for the two cases a reader actually meets on
 * a phone: turning a column into a CSV row, and turning a list into a `WHERE x IN (...)` list. The separator is asked
 * for, so the same command covers `,`, `;`, ` | `, `','` and an empty separator (which glues the lines together).
 *
 * ITEMS ARE TRIMMED AND BLANK LINES ARE DROPPED, the same rule the Sort and Number commands follow: a blank line in the
 * middle of a list is spacing, not an empty item, and a trailing one would otherwise put a separator at the end. Fewer
 * than two items answers null — there is nothing to join, and the caller says so instead of rewriting the selection with
 * itself.
 */
object JoinText {
    fun join(text: String, separator: String): String? {
        val items = text.split('\n').map { it.trimEnd('\r').trim() }.filter { it.isNotEmpty() }
        if (items.size < 2) return null
        return items.joinToString(separator)
    }
}
