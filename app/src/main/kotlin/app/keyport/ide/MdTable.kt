package app.keyport.ide

/**
 * A Markdown table skeleton, for a phone keyboard where typing a header, an alignment row and a body of pipes by hand
 * is the tedious part of the note. Pure Kotlin so the shape can be tested without an editor; the command only asks for
 * the size and inserts the answer at the caret.
 *
 * ROWS COUNT THE HEADER ROW, so 1x3 is a header and its separator with no body - the smallest valid table. Every cell
 * is two spaces between pipes, which is valid CommonMark and leaves room for a thumb to put the caret inside.
 */
object MdTable {
    const val MAX_ROWS = 50
    const val MAX_COLS = 12

    /** "3x4", "3 x 4" or "3×4" -> rows to cols, within the limits; null for anything else or out of range. */
    fun parse(spec: String): Pair<Int, Int>? {
        val m = Regex("^\\s*(\\d{1,2})\\s*[xX×]\\s*(\\d{1,2})\\s*$").matchEntire(spec) ?: return null
        val rows = m.groupValues[1].toInt()
        val cols = m.groupValues[2].toInt()
        if (rows !in 1..MAX_ROWS || cols !in 1..MAX_COLS) return null
        return rows to cols
    }

    /** The table text without a trailing newline: header row, separator row, then [rows] - 1 empty body rows. */
    fun build(rows: Int, cols: Int): String {
        val r = rows.coerceIn(1, MAX_ROWS)
        val c = cols.coerceIn(1, MAX_COLS)
        val empty = "|" + "  |".repeat(c)
        val sep = "|" + " --- |".repeat(c)
        val out = ArrayList<String>(r + 1)
        out.add(empty)
        out.add(sep)
        repeat(r - 1) { out.add(empty) }
        return out.joinToString("\n")
    }
}
