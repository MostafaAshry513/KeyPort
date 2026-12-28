package app.keyport.ide

/**
 * Delete the Markdown table row the caret is in, and say why when it must not.
 *
 * THE ROW THAT IS EASIER TO BREAK THAN TO ADD. Deleting a row by hand means selecting the whole line INCLUDING its
 * newline - miss the newline and a blank line is left behind, take one character too many and the row above loses its
 * last cell. On a phone, with a long row, that is a drag of a selection handle.
 *
 * TWO REFUSALS, EACH FOR A REASON THE READER CAN ACT ON.
 *  - A line with no pipe is not a table row. Deleting it would be "delete this line", which the palette already has as
 *    `Delete Line`, and doing it from a table command would be a surprise.
 *  - The SEPARATOR row (`|---|---|`) is refused. It is the row that makes the rest of the block a table: without it the
 *    pipes are just text and the table stops rendering. A reader who wants it gone can use `Delete Line` deliberately.
 *
 * THE RANGE TAKES THE NEWLINE, NOT THE NEIGHBOUR'S CHARACTER. A row in the middle of the block is removed with the
 * newline that FOLLOWS it; the last row of the block is removed with the newline BEFORE it, because there is no
 * following newline to take and taking the previous one leaves the block with no trailing blank line.
 */
object MdTableRowDelete {
    /** null when [line] can be deleted, or the reason it cannot, worded for the reader. */
    fun reason(line: String): String? {
        if (!line.contains('|')) return "not a table row: this line has no pipe"
        if (MdTableColumn.isSeparator(MdTableRow.cells(line))) return "the separator row is what makes the block a table"
        return null
    }

    /** The characters to remove for [line] of [text]: the row and one newline, never a character of another row. */
    fun range(text: String, line: Int): Pair<Int, Int>? {
        val lines = text.split("\n")
        if (line !in lines.indices) return null
        var start = 0
        for (k in 0 until line) start += lines[k].length + 1
        val end = start + lines[line].length
        return if (line < lines.size - 1) start to end + 1 else (start - 1).coerceAtLeast(0) to end
    }
}
