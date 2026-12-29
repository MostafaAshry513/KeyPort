package app.keyport.ide

/**
 * Drop the rows whose column repeats a value already seen, keeping the first.
 *
 * THE DEDUPE A TABLE NEEDS AND THE LINE DEDUPE CANNOT DO. `Remove Duplicate Lines` compares whole lines, so two rows that
 * share an id but differ in any other column both survive - which is exactly the duplicate a reader of an export is
 * looking for. `Remove the Duplicate Words` is about one line. This is the row-level dedupe with the key column named.
 *
 * THE FIRST ROW WINS and the key is compared CASE-INSENSITIVELY, the same rule the line dedupe uses: `ABC` and `abc` are
 * the same id, and the row the reader sees first is the one they were reading. Which row survives is a decision, and it is
 * stated here rather than left to the sort's internals.
 *
 * A ROW WITH NO CELL AT THAT COLUMN GETS AN EMPTY KEY, so the SECOND such row is dropped as a duplicate of the first. That
 * is deliberate: two rows that both lack the key column are, as far as this command can tell, the same row.
 *
 * Blank lines are kept at the END, because they are spacing rather than rows. Nothing dropped answers null, and the caller
 * refuses instead of writing an identical block.
 */
object ColumnDedupe {
    fun keep(lines: List<String>, column: Int, delimiter: Char): List<String>? {
        if (column < 1) return null
        val rows = lines.filter { it.isNotBlank() }
        val blanks = lines.filter { it.isBlank() }
        if (rows.size < 2) return null
        val seen = HashSet<String>()
        val kept = ArrayList<String>()
        for (line in rows) {
            val key = CsvRow.split(line, delimiter).getOrNull(column - 1)?.trim()?.lowercase() ?: ""
            if (seen.add(key)) kept.add(line)
        }
        if (kept.size == rows.size) return null
        return kept + blanks
    }
}
