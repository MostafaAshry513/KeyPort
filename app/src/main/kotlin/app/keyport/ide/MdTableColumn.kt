package app.keyport.ide

/**
 * Insert an empty column into a Markdown table, to the right of the caret's cell.
 *
 * THE OTHER HALF OF ADDING A COLUMN. `Insert a Table Row Below` copies the row's shape; a column has no such shortcut -
 * every row of the block has to gain a cell in the same place, the separator row has to gain a cell of DASHES rather
 * than spaces (a space there stops being a separator and the table stops rendering), and each new cell has to be as wide
 * as the column it sits next to or the source goes ragged. On a phone that is one edit per row, each one with the caret
 * placed by hand between two pipes.
 *
 * THE WIDTH IS THE WIDEST CELL ALREADY IN THAT COLUMN, so the new column is aligned with the one it joins instead of
 * being as wide as whichever row the reader happened to be looking at. A table whose rows disagree about a column's
 * width is already ragged; taking the widest keeps the new column from making it worse. The floor is three characters,
 * because a column narrower than that cannot hold a separator cell at all.
 *
 * THE SEPARATOR ROW IS RECOGNISED, NOT ASSUMED. A row whose every cell is dashes with optional alignment colons gets
 * `---` padded to the width; every other row gets spaces. Rows with fewer cells than the caret's row are padded out to
 * the new index first, so the block still has one column count.
 *
 * Something that is not a table - no line carries a pipe - answers null and the caller refuses out loud.
 */
object MdTableColumn {
    /** The block with one empty column inserted at [index], or null when nothing in [lines] is a table row. */
    fun insert(lines: List<String>, index: Int): List<String>? {
        val rows = lines.filter { it.contains('|') }
        if (rows.isEmpty()) return null
        val cellsPerRow = rows.map { MdTableRow.cells(it) }
        val columns = cellsPerRow.maxOf { it.size }
        val at = index.coerceAtLeast(0)
        val width = (cellsPerRow.mapNotNull { it.getOrNull(at)?.length }.maxOrNull() ?: 3).coerceAtLeast(3)
        return lines.map { line ->
            if (!line.contains('|')) return@map line
            val cells = MdTableRow.cells(line).toMutableList()
            val separator = isSeparator(cells)
            val filler = if (separator) " " + "-".repeat(width - 2) + " " else " ".repeat(width)
            if (at >= columns) {
                // Past the last column: one new cell at the end, and no invented columns in between.
                cells.add(filler)
            } else {
                while (cells.size < at) cells.add(if (separator) " " + "-".repeat(width - 2) + " " else " ".repeat(width))
                cells.add(at, filler)
            }
            val outerLeft = line.trimStart().startsWith("|")
            val outerRight = line.trimEnd().endsWith("|")
            (if (outerLeft) "|" else "") + cells.joinToString("|") + (if (outerRight) "|" else "")
        }
    }

    /** True when every cell is dashes with optional alignment colons: Markdown's separator row. */
    fun isSeparator(cells: List<String>): Boolean = cells.isNotEmpty() && cells.all { c ->
        val t = c.trim()
        t.isNotEmpty() && t.all { it == '-' || it == ':' } && t.count { it == '-' } >= 1
    }
}
