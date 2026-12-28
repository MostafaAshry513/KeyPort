package app.keyport.ide

/**
 * Grow a selection outward to whole words: a drag that started or ended in the middle of a word becomes a clean word range.
 *
 * Selecting a word by dragging on a phone almost never lands on its edges, and every command that acts on "the word" -
 * copy, search, the transforms - reads the whole word. This is the selection aid for that: the start walks back while it
 * is inside a word, the end walks forward while it is inside one, and NOTHING ELSE MOVES - a selection that already sits
 * on word boundaries comes back unchanged, so pressing it twice is the same as pressing it once.
 *
 * A WORD is a run of letters, digits, marks and `_`, the same rule `MultiOps.wordAt` uses, so the two agree about where a
 * word begins.
 */
object WholeWords {
    fun isWord(c: Char?): Boolean = c != null && (c.isLetterOrDigit() || c == '_' || isMark(c))

    private fun isMark(c: Char): Boolean {
        val t = Character.getType(c)
        return t == Character.NON_SPACING_MARK.toInt() ||
            t == Character.COMBINING_SPACING_MARK.toInt() ||
            t == Character.ENCLOSING_MARK.toInt()
    }

    fun range(text: String, start: Int, end: Int): Pair<Int, Int> {
        val s = start.coerceIn(0, text.length)
        val e = end.coerceIn(0, text.length)
        var a = minOf(s, e)
        var b = maxOf(s, e)
        // Inside a word on the left: walk back to its first character.
        if (a > 0 && a < text.length && isWord(text[a]) && isWord(text[a - 1])) {
            while (a > 0 && isWord(text[a - 1])) a--
        }
        // Inside a word on the right: walk forward to its last character.
        if (b > 0 && b < text.length && isWord(text[b - 1]) && isWord(text[b])) {
            while (b < text.length && isWord(text[b])) b++
        }
        return a to b
    }
}
