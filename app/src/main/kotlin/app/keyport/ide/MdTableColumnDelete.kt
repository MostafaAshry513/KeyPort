package app.keyport.ide

/**
 * Delete the Markdown table column the caret is in, from every row of the block.
 *
 * THE COLUMN IS THE ONE EDIT THAT CANNOT BE DONE ONE LINE AT A TIME. A row is one line, so deleting a row is a selection;
 * a column is a cell in every row, and removing it by hand means finding the same cell in each row and deleting it
 * without disturbing the pipes around it - on a phone, that is one drag per row, and the row that ends up with one pipe
 * too few is the one that silently joins two cells.
 *
 * THE LAST COLUMN IS REFUSED, WITH ITS REASON. A table with no columns is not a table: the rows would be a run of pipes
 * with nothing between them, and the block would stop rendering. A reader who wants the table gone deletes the rows, and
 * this command says so instead of producing the broken state.
 *
 * A SHORT ROW IS LEFT ALONE rather than padded. If a row has no cell at that index it has nothing to lose, and padding it
 * out to delete a cell that was never there would add characters to a line the reader did not ask to change.
 *
 * Nothing removed - every row was too short, or the block has no pipe - answers null, and the caller refuses out loud.
 */
object MdTableColumnDelete {
    /** null when the column can go, or the reason it cannot, worded for the reader. */
    fun reason(lines: List<String>): String? {
        val rows = lines.filter { it.contains('|') }
        if (rows.isEmpty()) return "not a table: no line here has a pipe"
        if (rows.all { MdTableRow.cells(it).size <= 1 }) return "the last column cannot go: a table with no columns is not a table"
        return null
    }

    /** The block with the cell at [index] removed from every row that has one, or null when nothing was removed. */
    fun remove(lines: List<String>, index: Int): List<String>? {
        var removed = 0
        val out = lines.map { line ->
            if (!line.contains('|')) return@map line
            val cells = MdTableRow.cells(line).toMutableList()
            if (index < 0 || index >= cells.size) return@map line
            if (cells.size <= 1) return@map line
            cells.removeAt(index)
            removed++
            val outerLeft = line.trimStart().startsWith("|")
            val outerRight = line.trimEnd().endsWith("|")
            (if (outerLeft) "|" else "") + cells.joinToString("|") + (if (outerRight) "|" else "")
        }
        return if (removed == 0) null else out
    }
}
