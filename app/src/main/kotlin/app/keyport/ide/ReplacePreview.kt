package app.keyport.ide

/**
 * The sentence a replace-all is confirmed with, and nothing else.
 *
 * THE BAR REPLACES BLIND, and on a phone that is the one edit a reader cannot check before it happens: the count is somewhere in
 * the find row, the replacement text is in another row, and the key that writes runs before the reader has read either. Replace
 * in files has planned before writing since it was written; this is the in-file half of the same courtesy - name how many
 * matches went, quote what they became, and let the reader press the row.
 *
 * A COUNT THE SEARCHER STOPPED COUNTING IS NOT A TOTAL, and it is not shown as one: the searcher caps its results on a large
 * document, so the sentence says "at least N" - the same rule the find row already follows when it prints 1/N+.
 */
object ReplacePreview {
    /** How much of the replacement text is quoted before it is elided: a row is one line on a phone. */
    const val QUOTE_MAX = 24

    /**
     * "Replace 12 matches with "foo"" - singular for one, "at least" when the count is a floor.
     *
     * [replacement] is quoted and elided; a multi-line replacement says how many lines it has instead of breaking the row, since
     * a newline in a label would draw over the row below it.
     */
    fun sentence(count: Int, truncated: Boolean, replacement: String): String {
        val n = count.coerceAtLeast(0)
        val what = if (n == 1) "1 match" else "$n matches"
        val atLeast = if (truncated) "at least " else ""
        return "Replace $atLeast$what with ${quote(replacement)}"
    }

    /** The replacement as it appears in the sentence: one line, quoted, elided. */
    fun quote(replacement: String): String {
        val lines = replacement.count { it == '\n' }
        val first = replacement.lineSequence().firstOrNull().orEmpty().replace('\t', ' ')
        val body = if (first.length > QUOTE_MAX) first.take(QUOTE_MAX - 1) + "\u2026" else first
        val note = if (lines > 0) " (+$lines line" + (if (lines == 1) "" else "s") + ")" else ""
        return "\"" + body + "\"" + note
    }
}
