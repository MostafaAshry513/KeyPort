package app.keyport.ide

/**
 * Read a Markdown table back out as CSV, so it can be pasted into a spreadsheet.
 *
 * THE ONE DIRECTION THAT WAS MISSING. `Convert Selection to Table` takes the CSV a reader pasted out of a spreadsheet
 * and makes a Markdown table; nothing took the table back, so the numbers in a README had to be re-typed into the sheet
 * they came from - on a phone, cell by cell. This is the inverse, and it is the direction a reader needs when the table
 * is the source of truth.
 *
 * WHAT IS DROPPED AND WHAT IS KEPT. The separator row (`|---|---|`, with or without the alignment colons) is Markdown's
 * syntax, not data, so it does not become a CSV row. The padding spaces Markdown writers put around cells are not data
 * either, so every cell is trimmed. `\|` is an escaped pipe and becomes a real `|` again; `\\` becomes `\`. A row is any
 * line that carries a pipe, with or without the outer pipes, because both forms are valid Markdown.
 *
 * QUOTING IS RFC 4180's, because that is what a spreadsheet reads: a cell that contains a comma, a quote or a newline is
 * quoted and its quotes are doubled; every other cell is written bare. A table with no data row - or no table at all -
 * answers null, and the caller says so instead of copying an empty clipboard.
 */
object MdTableCsv {
    /** The CSV for the Markdown table in [text], or null when there is no table to convert. */
    fun of(text: String): String? = delimited(text, ',')

    /**
     * The same table as TAB-separated text, for a spreadsheet that wants tabs.
     *
     * TSV HAS NO QUOTING STANDARD, so a cell cannot carry a tab or a line break and stay one cell: the tab would end the
     * cell and the line break would end the row. Those two characters become a SPACE here, which is the least lossy thing
     * that keeps the shape - the alternative, quoting, is a CSV convention a TSV reader does not honour. A cell that
     * carries a comma is left alone, because a tab-separated reader does not care about commas.
     */
    fun tsv(text: String): String? = delimited(text, '\t')

    /** The table in [text] as [separator]-separated text, or null when there is no table. */
    fun delimited(text: String, separator: Char): String? {
        val rows = ArrayList<List<String>>()
        for (raw in text.split("\n")) {
            val line = raw.trim()
            if (!line.contains('|')) continue
            val cells = cells(line)
            if (cells.isEmpty()) continue
            if (isSeparator(cells)) continue
            rows.add(cells)
        }
        if (rows.isEmpty()) return null
        return rows.joinToString("\n") { r -> r.joinToString(separator.toString()) { cell(it, separator) } }
    }

    /** Split one table line into trimmed cells, honouring `\|` and dropping the empty ends the outer pipes create. */
    private fun cells(line: String): List<String> {
        val out = ArrayList<String>()
        val cur = StringBuilder()
        var i = 0
        while (i < line.length) {
            val c = line[i]
            when {
                c == '\\' && i + 1 < line.length && (line[i + 1] == '|' || line[i + 1] == '\\') -> {
                    cur.append(line[i + 1]); i += 2
                }
                c == '|' -> { out.add(cur.toString().trim()); cur.setLength(0); i++ }
                else -> { cur.append(c); i++ }
            }
        }
        out.add(cur.toString().trim())
        // An outer pipe leaves an empty cell at each end; a table written without them does not.
        if (out.size >= 2 && out.first().isEmpty() && line.startsWith("|")) out.removeAt(0)
        if (out.size >= 2 && out.last().isEmpty() && line.endsWith("|")) out.removeAt(out.size - 1)
        return out
    }

    /** `---`, `:--`, `--:` and `:-:` are the separator row, and it is syntax rather than data. */
    private fun isSeparator(cells: List<String>): Boolean = cells.isNotEmpty() && cells.all { c ->
        c.isNotEmpty() && c.all { it == '-' || it == ':' } && c.count { it == '-' } >= 1
    }

    /** A cell as [separator]-separated text: RFC 4180 quoting for a comma, tabs and breaks folded to a space for a tab. */
    private fun cell(cell: String, separator: Char): String {
        if (separator == '\t') return cell.replace('\t', ' ').replace('\n', ' ').replace('\r', ' ')
        return csvCell(cell)
    }

    private fun csvCell(cell: String): String {
        val needsQuotes = cell.any { it == ',' || it == '"' || it == '\n' || it == '\r' }
        if (!needsQuotes) return cell
        return "\"" + cell.replace("\"", "\"\"") + "\""
    }
}
