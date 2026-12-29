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

    /**
     * A table built from delimited text - the CSV/TSV a reader pasted out of a spreadsheet, or a block of `a,b,c`
     * lines typed in the note. The FIRST line is the header, a `| --- |` separator follows it, and every later line is
     * a body row.
     *
     * THE DELIMITER IS DECIDED, NOT GUESSED: a tab anywhere makes the block tab-separated (a spreadsheet copy is
     * always tabs), otherwise a comma, otherwise there is no table to build and the answer is null - a block of prose
     * is not a one-column table. Cells are trimmed, a `|` inside a cell is escaped so it cannot end the cell early,
     * a `"quoted, with commas"` cell is unquoted (doubled `""` becomes one `"`), short rows are padded to the widest
     * row, and the same row/column limits as [build] apply so a pasted 5000-line export is refused instead of
     * becoming a table no phone can scroll.
     */
    fun fromDelimited(text: String): String? {
        val body = text.replace("\r\n", "\n")
        if (body.isBlank()) return null
        // THE DELIMITER IS FOUND OUTSIDE THE QUOTES, and the rows are read by [CsvRow.splitBlock] rather than by splitting
        // the block into lines first: a spreadsheet cell may contain a newline, and a CSV file writes it as a quoted field
        // with a real line break inside - which a line-first reader turns into two rows.
        val delim = when {
            CsvRow.hasDelimiterOutsideQuotes(body, '\t') -> '\t'
            CsvRow.hasDelimiterOutsideQuotes(body, ',') -> ','
            else -> return null
        }
        val rows = CsvRow.splitBlock(body, delim).map { r -> r.map { it.trim() } }
        if (rows.isEmpty()) return null
        if (rows.size > MAX_ROWS) return null
        val cols = rows.maxOf { it.size }
        if (cols > MAX_COLS) return null
        val out = ArrayList<String>(rows.size + 1)
        for ((i, r) in rows.withIndex()) {
            val cells = (0 until cols).map { c -> escape(r.getOrElse(c) { "" }) }
            out.add("| " + cells.joinToString(" | ") + " |")
            if (i == 0) out.add("|" + " --- |".repeat(cols))
        }
        return out.joinToString("\n")
    }

    private fun splitRow(line: String, delim: Char): List<String> {
        val cells = ArrayList<String>()
        val cur = StringBuilder()
        var quoted = false
        var i = 0
        while (i < line.length) {
            val ch = line[i]
            when {
                quoted && ch == '"' && i + 1 < line.length && line[i + 1] == '"' -> { cur.append('"'); i++ }
                ch == '"' -> quoted = !quoted
                !quoted && ch == delim -> { cells.add(cur.toString().trim()); cur.setLength(0) }
                else -> cur.append(ch)
            }
            i++
        }
        cells.add(cur.toString().trim())
        return cells
    }

    private fun escape(cell: String): String = cell.replace("|", "\\|")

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
