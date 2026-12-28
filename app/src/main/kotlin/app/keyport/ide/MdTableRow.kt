package app.keyport.ide

/**
 * Build the empty row that goes under a Markdown table row, with the same columns and the same widths.
 *
 * THE EDIT THAT MUST BE ALIGNED TO BE USEFUL. A table is written one row per line, and adding a row by hand means
 * counting the pipes, typing the same number of them, and then padding each cell so the columns still line up - on a
 * phone, with the caret between every pipe. A row that is one pipe short silently becomes part of the neighbouring cell,
 * and a row whose cells are the wrong width makes the whole table ragged in the source even though it renders.
 *
 * THE NEW ROW IS THE OLD ROW'S SHAPE WITH THE TEXT TAKEN OUT. The outer pipes stay if they were there, the number of
 * cells is the number the line already has, and each cell is as wide as the cell above it so the columns stay aligned.
 * `\|` is an escaped pipe and does not divide cells, which is the same rule the CSV export and the table builder use.
 *
 * A line with no pipe is not a table row, and answers null - the caller refuses instead of inserting a row under a
 * paragraph.
 */
object MdTableRow {
    /** The empty row for [line], or null when the line is not a table row. */
    fun blankRow(line: String): String? {
        if (!line.contains('|')) return null
        val cells = cells(line)
        if (cells.isEmpty()) return null
        val outerLeft = line.trimStart().startsWith("|")
        val outerRight = line.trimEnd().endsWith("|")
        val body = cells.joinToString("|") { " ".repeat(it.length) }
        return (if (outerLeft) "|" else "") + body + (if (outerRight) "|" else "")
    }

    /** The cells of one row, with `\|` kept inside its cell and the empty ends the outer pipes create dropped. */
    fun cells(line: String): List<String> {
        val out = ArrayList<String>()
        val cur = StringBuilder()
        var i = 0
        while (i < line.length) {
            val c = line[i]
            when {
                c == '\\' && i + 1 < line.length && line[i + 1] == '|' -> { cur.append('|'); i += 2 }
                c == '|' -> { out.add(cur.toString()); cur.setLength(0); i++ }
                else -> { cur.append(c); i++ }
            }
        }
        out.add(cur.toString())
        if (out.size >= 2 && out.first().isEmpty() && line.trimStart().startsWith("|")) out.removeAt(0)
        if (out.size >= 2 && out.last().isEmpty() && line.trimEnd().endsWith("|")) out.removeAt(out.size - 1)
        return out
    }
}
