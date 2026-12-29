package app.keyport.ide

/**
 * The next or previous TODO-style marker in the file, so the notes a codebase leaves for itself can be walked.
 *
 * THE LIST THAT IS ALWAYS IN THE COMMENTS AND NEVER IN ONE PLACE. `TODO`, `FIXME`, `XXX` and `HACK` are how a codebase
 * says "not finished" and "do not trust this", and they are scattered by nature - one in a header, one three hundred lines
 * down, one in a test. `Go: Next Comment` finds comments, not the ones that matter; on a phone, scrolling for the marker
 * is one long drag per marker.
 *
 * THE MARKER IS A WORD, NOT A SUBSTRING. `TODO` matches `TODO:`, `TODO(me)` and `todo`, and does NOT match `TODOS` or
 * `mastodon` - the match has to be bounded by something that is not a letter or a digit, or a search for TODO would walk
 * the reader to a variable named `todoCount` and call it a task. The four markers are recognised case-insensitively,
 * because a codebase writes `Todo` and `TODO` in the same file.
 *
 * THE SEARCH STARTS AT THE NEXT LINE AND DOES NOT WRAP, the same rule `Go: Next Comment` follows: a caret already on a
 * marker must move on, and a reader at the last marker is done rather than silently sent back to the top.
 *
 * A MARKER INSIDE A STRING LITERAL IS NOT A MARKER. `val s = "TODO"` is data, not a note, and a command that reported it
 * would send the reader to a line that has nothing to do; the same goes for a marker in a single-quoted or backtick
 * string. The scan tracks quote state per line with backslash escapes, which is exact for the one-line strings that carry
 * a marker in practice and is stated as an approximation: a string that spans lines, or a language whose quotes mean
 * something else, is not modelled, and a marker after an unbalanced quote on the same line is treated as inside the
 * string.
 *
 * Nothing to find answers null, and the caller says so.
 */
object TodoNav {
    /** The markers, longest first so `FIXME` is not reported as `FIX`-something. */
    private val MARKERS = listOf("FIXME", "TODO", "HACK", "XXX")

    /** The line and the marker found after [from], or null when there is none. */
    fun step(text: String, from: Int, forward: Boolean): Pair<Int, String>? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        // THE MASK IS PER FILE, NOT PER LINE: a marker inside a string that opened on an earlier line is data too, and a
        // line-local scan cannot see that it is inside anything.
        val masks = masks(lines)
        if (forward) {
            var i = from + 1
            while (i < lines.size) { markerIn(lines[i], masks[i])?.let { return i to it }; i++ }
        } else {
            var i = minOf(from - 1, lines.size - 1)
            while (i >= 0) { markerIn(lines[i], masks[i])?.let { return i to it }; i-- }
        }
        return null
    }

    /** The first marker in [line] on its own, or null. For a file, pass the file mask: see [masks]. */
    fun markerIn(line: String): String? = markerIn(line, quotedMask(line))

    /** The first marker in [line] that is outside the quoted spans [quoted] marks, or null. */
    fun markerIn(line: String, quoted: BooleanArray): String? {
        val upper = line.uppercase()
        for (m in MARKERS) {
            var at = upper.indexOf(m)
            while (at >= 0) {
                val before = if (at == 0) null else upper[at - 1]
                val afterAt = at + m.length
                val after = if (afterAt >= upper.length) null else upper[afterAt]
                val boundedBefore = before == null || !before.isLetterOrDigit()
                val boundedAfter = after == null || !after.isLetterOrDigit()
                // A MARKER INSIDE A QUOTED SPAN IS DATA: `val s = "TODO"` is not a note, and reporting it would send the
                // reader to a line that has nothing to do.
                if (boundedBefore && boundedAfter && !quoted[at]) return m
                at = upper.indexOf(m, at + 1)
            }
        }
        return null
    }

    /**
     * Which characters of each line sit inside a quoted span, tracked ACROSS lines.
     *
     * A TRIPLE QUOTE SPANS LINES AND A SINGLE ONE DOES NOT. The three-times-repeated double quote and single quote are how
     * Python and several other languages write a multi-line string, and a marker inside one is data for the whole block;
     * a single-quoted string still open at the end of a line is treated as closed there, because most languages do not let
     * it span lines and carrying it forward would swallow the rest of the file after one stray quote.
     *
     * Backticks are tracked like single quotes, so a template literal that spans lines is NOT modelled - the same
     * approximation the line-local scan makes, stated rather than hidden.
     */
    fun masks(lines: List<String>): List<BooleanArray> {
        val out = ArrayList<BooleanArray>(lines.size)
        var quote = ' '
        var triple = false
        for (line in lines) {
            val mask = BooleanArray(line.length)
            var i = 0
            while (i < line.length) {
                val c = line[i]
                if (quote != ' ') {
                    mask[i] = true
                    if (c == '\\' && !triple && i + 1 < line.length) { mask[i + 1] = true; i += 2; continue }
                    if (triple) {
                        if (c == quote && i + 2 < line.length && line[i + 1] == quote && line[i + 2] == quote) {
                            mask[i + 1] = true
                            mask[i + 2] = true
                            i += 3
                            quote = ' '
                            triple = false
                            continue
                        }
                    } else if (c == quote) {
                        quote = ' '
                    }
                    i++
                    continue
                }
                if (c == '"' || c == '\'' || c == '`') {
                    if (i + 2 < line.length && line[i + 1] == c && line[i + 2] == c) {
                        mask[i] = true
                        mask[i + 1] = true
                        mask[i + 2] = true
                        quote = c
                        triple = true
                        i += 3
                        continue
                    }
                    quote = c
                    mask[i] = true
                }
                i++
            }
            // A single-line quote does not survive the newline; a triple one does.
            if (!triple) quote = ' '
            out.add(mask)
        }
        return out
    }

    /**
     * Which characters of [line] sit inside a quoted span, by a per-line scan of `'`, `"` and the backtick with backslash
     * escapes. Approximate on purpose and documented as such: a string that spans lines is not modelled, and an
     * unbalanced quote makes everything after it "inside".
     */
    fun quotedMask(line: String): BooleanArray {
        val mask = BooleanArray(line.length)
        var quote = ' '
        var i = 0
        while (i < line.length) {
            val c = line[i]
            if (quote != ' ') {
                mask[i] = true
                if (c == '\\' && i + 1 < line.length) { mask[i + 1] = true; i += 2; continue }
                if (c == quote) quote = ' '
            } else if (c == '"' || c == '\'' || c == '`') {
                quote = c
                mask[i] = true
            }
            i++
        }
        return mask
    }
}
