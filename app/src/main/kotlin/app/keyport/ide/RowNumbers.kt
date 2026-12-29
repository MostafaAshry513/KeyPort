package app.keyport.ide

/**
 * Put a number in front of every row of a delimited block, as a new first column.
 *
 * THE INDEX COLUMN A TABLE WANTS AND NOTHING MADE. A pasted export has no row numbers, and a reader comparing two of them -
 * "row 12 is the one that broke" - has to count. `Number the Selected Lines` writes `1. ` as a LIST MARKER, which is not
 * the same thing: a table's index is a cell, separated by the block's own delimiter, so the row still has the same number
 * of fields plus one and a spreadsheet reads it as a column.
 *
 * THE NUMBER IS THE ROW'S POSITION, NOT ITS LINE NUMBER, so blank lines do not consume a number - they are spacing rather
 * than rows, and a table whose index skips is a table that looks corrupted. The start value is a parameter because a block
 * that is the second half of a longer one wants to continue its numbering.
 *
 * No rows answers null, and the caller refuses instead of writing an empty block.
 */
object RowNumbers {
    /**
     * The same numbering, REPLACING a leading number cell when the row already has one.
     *
     * `prefix` adds a column, so running it twice gives two index columns. A reader who wants the index to be right - after
     * deleting rows, after pasting a block that came with stale numbers - wants the column REPLACED, not a second one. A
     * row whose first cell is not a number is treated as having no index and gets one, so a block where only some rows were
     * numbered comes out uniformly numbered.
     */
    fun renumber(lines: List<String>, start: Int, delimiter: Char): List<String>? {
        val rows = lines.filter { it.isNotBlank() }
        if (rows.isEmpty()) return null
        var n = start
        val out = ArrayList<String>(lines.size)
        for (line in lines) {
            if (line.isBlank()) { out.add(line); continue }
            val cells = CsvRow.split(line, delimiter)
            val first = cells.firstOrNull()?.trim() ?: ""
            val rest = if (first.toBigDecimalOrNull() != null && cells.size > 1) {
                // THE REST IS TRIMMED AT ITS START: the cell after the delimiter carries the space the block was written
                // with, and re-emitting it after our own `", "` would double the space.
                cells.drop(1).joinToString(delimiter.toString()).trimStart()
            } else {
                line
            }
            out.add(n.toString() + (if (delimiter == '\t') "\t" else ", ") + rest)
            n++
        }
        return out
    }

    fun prefix(lines: List<String>, start: Int, delimiter: Char): List<String>? {
        val rows = lines.filter { it.isNotBlank() }
        if (rows.isEmpty()) return null
        var n = start
        val out = ArrayList<String>(lines.size)
        for (line in lines) {
            if (line.isBlank()) { out.add(line); continue }
            // A COMMA TAKES A SPACE AFTER IT AND A TAB DOES NOT, which is how each form is written by hand: `1, a` reads as
            // two cells and `1\ta` reads as two cells, while `1,\ta` carries a space the block never had.
            out.add(n.toString() + (if (delimiter == '\t') "\t" else ", ") + line)
            n++
        }
        return out
    }
}
