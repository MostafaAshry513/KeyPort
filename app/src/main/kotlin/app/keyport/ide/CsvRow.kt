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
