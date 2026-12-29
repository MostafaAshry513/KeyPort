package app.keyport.ide

/**
 * Re-pad every cell of a Markdown table so the columns line up in the SOURCE.
 *
 * THE TABLE THAT RENDERS AND READS BADLY. Markdown does not care whether the pipes line up - a ragged table renders
 * exactly like a tidy one - so the source drifts the moment a row is added by hand, and the drift is invisible in the
 * preview and obvious the moment a reader opens the file. Fixing it by hand means re-padding every cell, which on a phone
 * is a caret in each one.
 *
 * THE WIDTH IS THE WIDEST CELL IN THE COLUMN, with a floor of three so the separator row can exist at all, and every cell
 * is padded to it with one space on each side - the shape every Markdown writer produces. A short row is padded out to
 * the column count rather than left short, because a table whose rows disagree about how many cells they have is the one
 * thing that does break the render.
 *
 * THE SEPARATOR ROW KEEPS ITS ALIGNMENT COLONS: `:---`, `---:` and `:---:` are re-padded with their colons in place and
 * dashes in between, so aligning a table never silently drops the alignment a writer asked for.
 *
 * Nothing to do - no table, or a table already aligned - answers null, and the caller says so instead of rewriting the
 * block with itself.
 */
object MdTableAlign {
    /** The block with every cell padded to its column, or null when there is nothing to change. */
    fun align(lines: List<String>): List<String>? {
        val rows = lines.filter { it.contains('|') }
        if (rows.isEmpty()) return null
        val parsed = rows.map { MdTableRow.cells(it) }
        val columns = parsed.maxOf { it.size }
        if (columns == 0) return null
        val widths = IntArray(columns) { c -> parsed.maxOf { cells -> (cells.getOrNull(c)?.trim()?.length ?: 0) }.coerceAtLeast(3) }
        var changed = false
        val out = lines.map { line ->
            if (!line.contains('|')) return@map line
            val cells = MdTableRow.cells(line)
            val separator = MdTableColumn.isSeparator(cells)
            val padded = (0 until columns).map { c ->
                val text = cells.getOrNull(c)?.trim() ?: ""
                // THE ESCAPE IS PART OF THE CELL: `cells` unescaped `a\|b` to `a|b`, and re-emitting that unescaped
                // would turn one cell into two and change the table's shape - the one thing aligning must not do. The
                // padding is measured on the VISIBLE text and the escape is applied after it.
                if (separator) separatorCell(text, widths[c]) else " " + text.padEnd(widths[c]).replace("|", "\\|") + " "
            }
            val outerLeft = line.trimStart().startsWith("|")
            val outerRight = line.trimEnd().endsWith("|")
            val rebuilt = (if (outerLeft) "|" else "") + padded.joinToString("|") + (if (outerRight) "|" else "")
            if (rebuilt != line) changed = true
            rebuilt
        }
        return if (changed) out else null
    }

    /** A separator cell of [width], keeping the alignment colons the writer asked for. */
    private fun separatorCell(text: String, width: Int): String {
        val left = text.startsWith(":")
        val right = text.endsWith(":")
        val dashes = (width - (if (left) 1 else 0) - (if (right) 1 else 0)).coerceAtLeast(1)
        return " " + (if (left) ":" else "") + "-".repeat(dashes) + (if (right) ":" else "") + " "
    }
}
