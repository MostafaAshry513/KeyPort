package app.keyport.ide

/**
 * Remove the bracket or quote pair that surrounds a selection or the caret.
 *
 * Typing an opener or a quote around a selection already wraps it ([BracketTools.surround]); nothing took a pair OFF
 * again, and on a phone that means placing the caret exactly after the closer, deleting it, then placing the caret
 * exactly before the opener. This is the inverse edit, and it only ever removes a pair that is really there:
 *
 *  - the selection itself starts with an opener and ends with its closer (`"abc"` -> `abc`),
 *  - the characters just outside the selection are a matching pair (`"abc"` with `abc` selected -> `abc`),
 *  - with a bare caret, the characters on either side of it are a matching pair (`"|"` -> `|`).
 *
 * A pair is `()`, `[]`, `{}`, `""`, `''` or a backtick pair. Quotes close with themselves, so `''` is a pair and an
 * apostrophe inside a word is not one: both characters have to be there for anything to be removed. Nothing else is
 * guessed at - a half pair, a mismatched pair (`(]`) or no pair at all returns null and the buffer is left alone.
 *
 * The edit is described against the ORIGINAL text ([replaceStart], [replaceEnd], [replacement]) and [selStart] /
 * [selEnd] are offsets in the text AFTER that replacement, so the caller applies one replace and selects the result
 * without recomputing anything.
 */
object UnwrapText {
    data class Edit(val replaceStart: Int, val replaceEnd: Int, val replacement: String, val selStart: Int, val selEnd: Int)

    /** Opener -> closer, in the order a tie is broken: the pair that is actually there decides, not this order. */
    private val PAIRS = listOf('(' to ')', '[' to ']', '{' to '}', '"' to '"', '\'' to '\'', '`' to '`')

    private fun closerOf(open: Char): Char? = PAIRS.firstOrNull { it.first == open }?.second

    fun unwrap(content: String, start: Int, end: Int): Edit? {
        val s = start.coerceIn(0, content.length)
        val e = end.coerceIn(0, content.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        // THE SELECTION CARRIES THE PAIR: `"abc"` selected is the pair, so the bare text is what is left.
        if (b - a >= 2) {
            val open = content[a]
            val close = closerOf(open)
            if (close != null && content[b - 1] == close) {
                return Edit(a, b, content.substring(a + 1, b - 1), a, b - 2)
            }
        }
        // THE PAIR IS JUST OUTSIDE THE SELECTION: the text between the two characters is what stays.
        if (a >= 1 && b < content.length) {
            val open = content[a - 1]
            val close = closerOf(open)
            if (close != null && content[b] == close) {
                return Edit(a - 1, b + 1, content.substring(a, b), a - 1, b - 1)
            }
        }
        return null
    }
}
