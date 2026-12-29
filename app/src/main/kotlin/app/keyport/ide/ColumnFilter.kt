package app.keyport.ide

/**
 * Keep the lines whose column contains a value, dropping the rest.
 *
 * THE OTHER HALF OF WORKING A DATA BLOCK. `Keep Only Lines Containing the Selection` (`LineFilter.keep`) matches the whole
 * LINE, so filtering a pasted table by its second column also keeps every row whose OTHER columns happen to contain the
 * text - `1, apple` and `apple, 2` both survive a search for `apple` when only one of them is a row about apples. This is
 * the same filter with the column named.
 *
 * THE MATCH IS CASE-INSENSITIVE AND IS A CONTAINS, not an equality: a column of `Apple`, `apple pie` and `pineapple` is one
 * the reader filtering for `apple` wants all three of, and an exact match would give none of them. A reader who wants the
 * exact value can type the whole cell.
 *
 * THE COLUMN IS ONE-BASED and the delimiter is the block's own, the same rules the column sort and the column copy use,
 * and the fields are split by [CsvRow] so a quoted cell keeps its delimiter. Blank lines are dropped rather than kept: a
 * blank line is spacing, not a row, and keeping it would leave holes in the filtered table.
 *
 * Nothing kept, or everything kept, answers null - the caller refuses rather than replacing a block with itself or with
 * nothing.
 */
object ColumnFilter {
    fun keep(lines: List<String>, column: Int, needle: String, delimiter: Char): List<String>? {
        if (column < 1) return null
        val wanted = needle.trim()
        if (wanted.isEmpty()) return null
        val rows = lines.filter { it.isNotBlank() }
        if (rows.size < 2) return null
        val kept = rows.filter { line ->
            CsvRow.split(line, delimiter).getOrNull(column - 1)?.trim()?.contains(wanted, ignoreCase = true) == true
        }
        if (kept.isEmpty() || kept.size == rows.size) return null
        return kept
    }
}
