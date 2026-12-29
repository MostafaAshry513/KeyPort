package app.keyport.ide

/**
 * Sort a block of delimited lines by one of their columns, keeping the lines whole.
 *
 * THE SORT A DATA BLOCK NEEDS AND THE LINE SORTS CANNOT DO. A pasted TSV or CSV block is a table: sorting it by the first
 * column sorts names, by the third sorts dates, and `Sort Lines Ascending` sorts the raw text - which for
 * `2, b` / `10, a` gives the wrong order twice over (the number as text, and the whole line rather than a field). On a
 * phone the fix is a copy into a spreadsheet and back.
 *
 * A COLUMN OF NUMBERS SORTS AS NUMBERS. When EVERY key in the column parses as a decimal number the comparison is
 * numeric, so `2` comes before `10`; when even one key is not a number the whole column is compared as text, because a
 * block that mixed the two rules would put some rows in one order and some in another. The rule is all-or-nothing so the
 * answer is predictable from the data rather than from which row happened to parse.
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
        // NUMERIC WHEN EVERY KEY IS A NUMBER, TEXT OTHERWISE - all or nothing, so the order of a block is predictable
        // rather than depending on which rows happen to parse. `2, b` / `10, a` sorted as text puts 10 first; sorted as
        // numbers it puts 2 first, and that is what a reader of a numeric column means.
        val keys = items.map { key(it) }
        val numbers = keys.map { it.toBigDecimalOrNull() }
        val sorted = if (keys.isNotEmpty() && numbers.all { it != null }) {
            items.sortedWith(compareBy({ numbers[items.indexOf(it)] }, { it }))
        } else {
            items.sortedWith(compareBy({ key(it).lowercase() }, { it }))
        }
        if (sorted == items) return null
        return sorted + blanks
    }

    /** The delimiter a block is written with: a tab when one appears outside quotes, a comma otherwise. */
    fun delimiterOf(lines: List<String>): Char =
        if (lines.any { CsvRow.hasDelimiterOutsideQuotes(it, '\t') }) '\t' else ','
}
