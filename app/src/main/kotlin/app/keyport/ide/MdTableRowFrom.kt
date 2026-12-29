package app.keyport.ide

/**
 * Turn one delimited line into a Markdown table row.
 *
 * THE INVERSE OF `Copy the Table as CSV`, AND THE HALF A HAND-BUILT TABLE NEEDS. A row of values copied out of a
 * spreadsheet arrives as `a,b,c` or with tabs between the cells; a Markdown table wants `| a | b | c |`, with the pipes
 * typed at both ends and between every pair - on a phone, two characters per cell.
 *
 * THE DELIMITER IS DECIDED ONCE: a TAB if the line has one, otherwise a comma. That is the same rule the table builder
 * uses, and it is what makes a paste out of a spreadsheet work whether the clipboard carries tabs (the usual case) or
 * commas (a CSV file).
 *
 * A PIPE INSIDE A CELL IS ESCAPED, because an unescaped one would split the cell in two and change the row's shape. The
 * cells are trimmed, and a line with fewer than two cells is refused: one cell is not a row, it is a value, and wrapping
 * it in pipes would be inventing a table the reader did not ask for.
 */
object MdTableRowFrom {
    /** `| a | b |` for [line], or null when there is nothing to make a row from. */
    fun of(line: String): String? {
        val text = line.trim()
        if (text.isEmpty()) return null
        val delimiter = if (text.contains('\t')) '\t' else ','
        val cells = text.split(delimiter).map { it.trim() }
        if (cells.size < 2) return null
        return "| " + cells.joinToString(" | ") { it.replace("|", "\\|") } + " |"
    }
}
