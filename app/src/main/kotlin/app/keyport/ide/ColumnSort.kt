package app.keyport.ide

/**
 * Sort a block of delimited lines by one of their columns, keeping the lines whole.
 *
 * THE SORT A DATA BLOCK NEEDS AND THE LINE SORTS CANNOT DO. A pasted TSV or CSV block is a table: sorting it by the first
 * column sorts names, by the third sorts dates, and `Sort Lines Ascending` sorts the raw text - which for
 * `2, b` / `10, a` gives the wrong order twice over (the number as text, and the whole line rather than a field). On a
 * phone the fix is a copy into a spreadsheet and back.
 *
 * THE COLUMN IS ONE-BASED, because that is how a reader counts columns and how a spreadsheet labels them. A line with
 * fewer cells than the column gets an EMPTY key rather than being dropped: a short row is still a row, and dropping it
 * would lose data the reader did not ask to lose. Empty keys sort first, which puts the short rows together where they can
 * be seen.
 *
 * THE DELIMITER IS DECIDED ONCE, by the same rule the table commands use: a tab if any line carries one outside quotes,
 * otherwise a comma. The fields are split by [CsvRow], so a quoted cell keeps its delimiter and the sort key is the cell
 * the reader sees rather than a fragment of it.
 *
 * Blank lines are kept at the END, because they separate items rather than being items. Fewer than two non-blank lines, or
 * a column below one, answers null and the caller refuses.
 */
object ColumnSort {
    fun sort(lines: List<String>, column: Int, delimiter: Char): List<String>? {
        if (column < 1) return null
        val items = lines.filter { it.isNotBlank() }
        val blanks = lines.filter { it.isBlank() }
        if (items.size < 2) return null
        fun key(line: String): String = CsvRow.split(line, delimiter).getOrNull(column - 1)?.trim() ?: ""
        val sorted = items.sortedWith(compareBy({ key(it).lowercase() }, { it }))
        if (sorted == items) return null
        return sorted + blanks
    }

    /** The delimiter a block is written with: a tab when one appears outside quotes, a comma otherwise. */
    fun delimiterOf(lines: List<String>): Char =
        if (lines.any { CsvRow.hasDelimiterOutsideQuotes(it, '\t') }) '\t' else ','
}
