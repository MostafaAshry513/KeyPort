package app.keyport.ide

/**
 * Split one delimited line into fields the way a spreadsheet writes them, quoting and all.
 *
 * THE HALF OF CSV THAT A `split` CANNOT DO. `a,b,c` is three fields, and so is `a,"b,c",d` - the second one being `b,c`.
 * A plain split on the comma turns the second into two fields and the row loses a cell, which is the asymmetry
 * `MdTableRowFrom` recorded when it landed: the CSV export QUOTES a cell that carries a comma, and nothing here could read
 * that quoting back.
 *
 * THE RULES ARE RFC 4180'S, AS FAR AS A SINGLE LINE NEEDS THEM: a field may be wrapped in double quotes; inside the
 * quotes the delimiter is data; `""` inside a quoted field is one literal quote; a field that is not quoted is taken as it
 * is. An UNBALANCED quote - a line that opens a quoted field and never closes it - takes the rest of the line as that
 * field's content rather than refusing: a paste that lost its closing quote is still a row a reader wants, and guessing
 * "everything after this point is one cell" is the least surprising thing to do with it.
 *
 * THE DELIMITER IS DECIDED BY THE CALLER, because the same line can be tab-separated or comma-separated and only the
 * caller knows which it is looking at.
 */
object CsvRow {
    fun split(line: String, delimiter: Char): List<String> {
        val out = ArrayList<String>()
        val cur = StringBuilder()
        var i = 0
        var quoted = false
        while (i < line.length) {
            val c = line[i]
            when {
                quoted && c == '"' && i + 1 < line.length && line[i + 1] == '"' -> { cur.append('"'); i += 2 }
                c == '"' -> { quoted = !quoted; i++ }
                !quoted && c == delimiter -> { out.add(cur.toString()); cur.setLength(0); i++ }
                else -> { cur.append(c); i++ }
            }
        }
        out.add(cur.toString())
        return out
    }

    /**
     * The whole block as rows of fields, honouring quotes that SPAN LINES.
     *
     * A spreadsheet cell may contain a newline, and a CSV file writes it as a quoted field with a real line break inside -
     * so splitting the block into lines first (which is what every one-line reader has to do) turns that one cell into
     * two rows. This is the reader that does not: the newline is a row break only when it is OUTSIDE the quotes.
     *
     * A trailing newline does not produce an empty row, and a blank line does not either - a block of text ends with a
     * newline far more often than it ends with a row.
     */
    fun splitBlock(text: String, delimiter: Char): List<List<String>> {
        val rows = ArrayList<List<String>>()
        var cur = ArrayList<String>()
        val field = StringBuilder()
        var quoted = false
        var i = 0
        while (i < text.length) {
            val c = text[i]
            when {
                quoted && c == '"' && i + 1 < text.length && text[i + 1] == '"' -> { field.append('"'); i += 2 }
                c == '"' -> { quoted = !quoted; i++ }
                !quoted && c == delimiter -> { cur.add(field.toString()); field.setLength(0); i++ }
                !quoted && c == '\n' -> {
                    cur.add(field.toString()); field.setLength(0)
                    if (cur.size > 1 || cur[0].isNotBlank()) rows.add(cur)
                    cur = ArrayList(); i++
                }
                else -> { field.append(c); i++ }
            }
        }
        cur.add(field.toString())
        if (cur.size > 1 || cur[0].isNotBlank()) rows.add(cur)
        return rows
    }

    /** True when [line] carries [delimiter] outside any quoted field, so the caller can pick the delimiter it means. */
    fun hasDelimiterOutsideQuotes(line: String, delimiter: Char): Boolean {
        var quoted = false
        for (c in line) {
            if (c == '"') quoted = !quoted
            else if (!quoted && c == delimiter) return true
        }
        return false
    }
}
