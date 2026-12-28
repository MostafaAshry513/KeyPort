package app.keyport.ide

/**
 * What the go-to bar accepts, and what it means.
 *
 * THE FIELD WAS DIGITS ONLY, which is enough for a line and nothing else - and a column is the half of a position a reader
 * copies out of a log, a compiler error or a review comment, where the text reads `42:10`. Typing or pasting that used to
 * give `4210`: a line number that does not exist, from a position that did. The colon is now part of the grammar, at most
 * one of them, and the column is optional - `42` still means line 42.
 *
 * COLUMNS AND LINES ARE 1-BASED HERE, because that is what every tool that prints them uses; the editor's own 0-based
 * offsets are the caller's business, done in one place there rather than twice. A negative or zero line is not accepted as
 * a position: `parse` answers null rather than a number the caller would have to second-guess.
 */
object GotoInput {
    /** Keep the digits and the first colon of [raw]: what a paste into the field may contribute. */
    fun filter(raw: String): String {
        val out = StringBuilder(raw.length)
        var colon = false
        for (c in raw) {
            if (c in '0'..'9') out.append(c)
            // A SECOND COLON ENDS THE POSITION rather than being dropped: keeping the digits after it would turn a paste
            // like 12:5:7 into column 57, which is a column nothing printed and the reader never asked for.
            else if (c == ':') { if (colon) break else { colon = true; out.append(c) } }
        }
        return out.toString()
    }

    /**
     * [text] as a position: the line and, when the field names one, the column. Null when there is no line number at all,
     * which is the only thing this refuses - `12:` means line 12, because a column that was never typed is not an error.
     */
    fun parse(text: String): Pair<Int, Int?>? {
        val clean = filter(text)
        val colon = clean.indexOf(':')
        val lineText = if (colon < 0) clean else clean.substring(0, colon)
        val colText = if (colon < 0) "" else clean.substring(colon + 1)
        val line = lineText.toIntOrNull()?.takeIf { it > 0 } ?: return null
        val col = colText.toIntOrNull()?.takeIf { it > 0 }
        return line to col
    }

    /**
     * A position from clipboard text: the field grammar first (`42`, `42:10`), then a trailing `:line` or
     * `:line:col` after a path (`/srv/app/a.py:42:10`, `C:\work\a.py:7:1`, `a.py:42`). The path is not returned -
     * only the position - and a URL scheme (`://`) is refused so a copied link's port is never read as a line. Zero
     * or a non-number in either position is refused (null) rather than guessed.
     */
    fun parseClipboard(raw: String): Pair<Int, Int?>? {
        val text = raw.trim()
        if (text.isEmpty()) return null
        parse(text)?.let { return it }
        val both = Regex("^(.*):(\\d+):(\\d+)$").matchEntire(text)
        if (both != null && !both.groupValues[1].contains("://")) {
            val line = both.groupValues[2].toIntOrNull()
            val col = both.groupValues[3].toIntOrNull()
            return if (line != null && col != null && line > 0 && col > 0) line to col else null
        }
        val one = Regex("^(.*):(\\d+)$").matchEntire(text)
        if (one != null && !one.groupValues[1].contains("://")) {
            val line = one.groupValues[2].toIntOrNull()
            return if (line != null && line > 0) line to null else null
        }
        return null
    }
}
