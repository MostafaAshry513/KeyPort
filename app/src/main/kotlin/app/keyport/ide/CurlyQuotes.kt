package app.keyport.ide

/**
 * Turn straight quotes into the typographic ones prose is set in.
 *
 * THE OTHER DIRECTION, AND THE ONE A WRITER NEEDS. `Straighten the Selection's Quotes` exists because code needs `"`; a
 * note, a README or a commit message that is prose wants `“ ”` and `‘ ’`, and typing them on a phone means holding a key
 * and picking from a popup for every single one. A pair of straight quotes is also ambiguous in a way a pair of curly ones
 * is not: a reader cannot see which one opens and which one closes.
 *
 * WHICH MARK IS WHICH IS DECIDED BY ALTERNATION, PER LINE. The first `"` on a line opens and the next closes, then the
 * next opens again - that is what a pair is, and a line is the unit because a paragraph that wraps is still one line in
 * the source. The state resets at every newline, so an unbalanced quote on one line cannot flip every quote after it.
 *
 * AN APOSTROPHE IS NOT A QUOTE. A `'` with a letter or digit on BOTH sides is the apostrophe in `don't` or `'90s`-style
 * elision, and it becomes `’` without touching the open/close state - otherwise `don't "quote" me` would come out with
 * its quote marks inverted. That is the one rule that makes this more than a character swap.
 *
 * Nothing to change answers null, so the caller refuses instead of writing an identical buffer.
 */
object CurlyQuotes {
    private fun isWord(c: Char?) = c != null && (c.isLetterOrDigit())

    fun of(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        var doubleOpen = true
        var singleOpen = true
        val out = StringBuilder(text.length)
        for ((i, ch) in text.withIndex()) {
            when (ch) {
                '\n' -> { out.append(ch); doubleOpen = true; singleOpen = true }
                '"' -> {
                    out.append(if (doubleOpen) '\u201C' else '\u201D')
                    doubleOpen = !doubleOpen
                    changed = true
                }
                '\'' -> {
                    val apostrophe = isWord(text.getOrNull(i - 1)) && isWord(text.getOrNull(i + 1))
                    if (apostrophe) {
                        out.append('\u2019')
                    } else {
                        out.append(if (singleOpen) '\u2018' else '\u2019')
                        singleOpen = !singleOpen
                    }
                    changed = true
                }
                else -> out.append(ch)
            }
        }
        return if (changed) out.toString() else null
    }
}
