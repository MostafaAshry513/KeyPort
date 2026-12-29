package app.keyport.ide

/**
 * Sort the selected lines by their LAST word, so a list of names can be ordered by surname and a list of `key=value`
 * pairs by value.
 *
 * THE SORT THE PALETTE DID NOT HAVE. `Sort Lines Ascending` orders by the whole line, which for `Ada Lovelace`,
 * `Grace Hopper`, `Alan Turing` gives the first names' order - the order a reader who wants a bibliography does not want.
 * The last word is the one that identifies the entry in the two shapes that matter: a person's surname, and the value in
 * a `key=value` or `key: value` line.
 *
 * THE KEY IS THE TEXT AFTER THE LAST SEPARATOR, where a separator is a space, a tab, `=` or `:`. That one rule covers the
 * three shapes that matter: a surname (`Ada Lovelace` -> `Lovelace`), the value of a `key = value` pair and the value of a
 * `key: value` pair. The comparison is case-insensitive with the whole line as the tiebreak - the same two-level rule the
 * other sorts use, so two entries with the same surname keep a stable, explainable order instead of depending on the
 * sort's internals. A line that is a single word sorts by that word.
 *
 * BLANK LINES ARE NOT ITEMS. They are the separators between items, so they are kept at the END of the block rather than
 * sorted into it (a blank line's "last word" is nothing, and letting it sort would put the separators first).
 *
 * Fewer than two non-blank lines answers null, and so does a block that is already in order - the caller refuses instead
 * of rewriting a block that was fine.
 */
object LastWordSort {
    fun sort(lines: List<String>): List<String>? {
        if (lines.isEmpty()) return null
        val items = lines.filter { it.isNotBlank() }
        val blanks = lines.filter { it.isBlank() }
        if (items.size < 2) return null
        val sorted = items.sortedWith(compareBy({ lastWord(it).lowercase() }, { it }))
        if (sorted == items) return null
        return sorted + blanks
    }

    /**
     * The key for [line]: the text after the LAST separator, where a separator is a space, a tab, `=` or `:` - so a
     * surname, a `key = value`'s value and a `key: value`'s value all come out, and "" answers a line with none.
     */
    fun lastWord(line: String): String {
        val t = line.trimEnd()
        var i = t.length - 1
        while (i >= 0 && !isSeparator(t[i])) i--
        return t.substring(i + 1)
    }

    private fun isSeparator(c: Char) = c.isWhitespace() || c == '=' || c == ':'
}
