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
}
