package app.keyport.ide

/**
 * Copy one column out of a delimited block, one value per line.
 *
 * THE EXTRACTION THAT IS A SPREADSHEET TRIP TODAY. A pasted TSV or CSV block is a table, and taking its second column out -
 * a list of ids, of names, of values to paste into a query - means opening a spreadsheet, deleting the other columns and
 * copying back. On a phone that is not a small detour.
 *
 * THE COLUMN IS ONE-BASED, the same rule the column sort uses, because that is how a reader counts columns and how a
 * spreadsheet labels them. A line with FEWER cells than the column contributes an EMPTY line rather than being skipped:
 * skipping would silently change the number of values and break the correspondence with the rows the reader is looking at,
 * and an empty line is visible.
 *
 * THE DELIMITER IS DECIDED ONCE by the rule the table commands use - a tab if any line carries one outside quotes,
 * otherwise a comma - and the fields are split by [CsvRow], so a quoted cell keeps its delimiter and the value copied is
 * the one the reader sees.
 *
 * A column below one, or a block with no non-blank line, answers null and the caller refuses.
 */
object ColumnPick {
    fun of(text: String, column: Int, delimiter: Char): String? {
        if (column < 1) return null
        val lines = text.split('\n').filter { it.isNotBlank() }
        if (lines.isEmpty()) return null
        return lines.joinToString("\n") { line ->
            CsvRow.split(line, delimiter).getOrNull(column - 1)?.trim() ?: ""
        }
    }
}
