package app.keyport.ide

/**
 * Rewriting a file's indentation from tabs to spaces or back, as text.
 *
 * WHY THIS IS NEEDED AT ALL: `insertSpaces` decides what the Tab key types from now on, and it cannot change a byte of what
 * is already in the file. A file that arrives tab-indented and has to stay readable under a four-space setting (or the
 * reverse) is a thing people fix by hand, one line at a time - and a hand fix is where mixed indentation comes from, which
 * is the state no setting can describe and every tool disagrees about.
 *
 * WHAT IT TOUCHES IS THE LEADING RUN AND NOTHING ELSE. Trailing whitespace, alignment inside a line, tabs inside string
 * literals and inside comments all stay exactly as they were: this is an indentation change, not a reformat, and a converter
 * that reached past the indent would be editing code it cannot see the meaning of.
 */
object IndentConvert {
    /** The leading whitespace of [line]: the run of spaces and tabs before the first other character. */
    fun leading(line: String): String = line.takeWhile { it == ' ' || it == '\t' }

    /**
     * The leading whitespace [line] should have after the conversion, or null when it is already that - the caller writes
     * only the lines something happened to, so an untouched file is not rewritten (and keeps its one undo step cheap).
     *
     * TO SPACES: every tab becomes [width] spaces and the spaces already there stay, so `\t  ` becomes six spaces at width
     * four. TO TABS: only whole groups of [width] spaces become a tab, a shorter remainder stays as spaces, and tabs already
     * there are left alone - a run that is not a multiple of the width cannot be expressed in tabs without moving the text
     * to its left, which is a reformat rather than a conversion.
     */
    fun rewrite(line: String, toSpaces: Boolean, width: Int): String? {
        val w = width.coerceIn(Settings.TAB_MIN, Settings.TAB_MAX)
        val lead = leading(line)
        if (lead.isEmpty()) return null
        val out = StringBuilder(lead.length)
        if (toSpaces) {
            for (c in lead) repeat(if (c == '\t') w else 1) { out.append(if (c == '\t') ' ' else c) }
        } else {
            var spaces = 0
            for (c in lead) {
                if (c == '\t') {
                    while (spaces >= w) { out.append('\t'); spaces -= w }
                    repeat(spaces) { out.append(' ') }
                    spaces = 0
                    out.append('\t')
                } else {
                    spaces++
                }
            }
            while (spaces >= w) { out.append('\t'); spaces -= w }
            repeat(spaces) { out.append(' ') }
        }
        return if (out.toString() == lead) null else out.toString()
    }

    /** [text] with every line's indentation converted: what [rewrite] does over a whole document. */
    fun convert(text: String, toSpaces: Boolean, width: Int): String =
        text.split("\n").joinToString("\n") { line ->
            val to = rewrite(line, toSpaces, width)
            if (to == null) line else to + line.substring(leading(line).length)
        }
}
