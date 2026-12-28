package app.keyport.ide

/**
 * Put a bracket pair around the selection, or take one off again.
 *
 * THE MISSING HALF OF A PAIR THAT ALREADY EXISTS. `Unwrap Surrounding Brackets or Quotes` takes a pair off; nothing in
 * the palette puts one on. Typing an opener around a selection does wrap it, but on a phone the opener is on the symbol
 * layer, the selection has to survive the tap, and the closer still has to be typed - so the palette route is the one a
 * reader on a phone actually wants, and it is the route that was not there.
 *
 * THE TOGGLE IS PER PAIR, NOT PER "ANY BRACKET". A selection already wrapped in `()` loses `()` when `()` is chosen and
 * GAINS `[]` when `[]` is chosen - `(a)` becomes `[(a)]`, which is what a reader means when they pick a different pair.
 * That is the opposite of what a "remove any surrounding pair" command does, and it is the right behaviour here: the
 * reader named the pair they want around the text.
 *
 * Nothing to wrap - an empty or blank selection - answers null, so the caller refuses out loud instead of inserting an
 * empty pair.
 */
object BracketWrap {
    /** The four pairs, each with the two characters it puts at the ends. */
    enum class Pair(val open: Char, val close: Char, val label: String) {
        ROUND('(', ')', "parentheses"),
        SQUARE('[', ']', "square brackets"),
        CURLY('{', '}', "braces"),
        ANGLE('<', '>', "angle brackets"),
    }

    /** True when [text] already carries [pair]'s two characters as its ends. */
    fun isWrapped(text: String, pair: Pair): Boolean =
        text.length >= 2 && text.first() == pair.open && text.last() == pair.close

    /** The text to put in place of [text]: wrapped when it is not, unwrapped when it already is, null when blank. */
    fun toggle(text: String, pair: Pair): String? {
        if (text.isBlank()) return null
        if (isWrapped(text, pair)) return text.substring(1, text.length - 1)
        return pair.open + text + pair.close
    }
}
