package app.keyport.ide

/**
 * Turn the dashes a word processor writes into the hyphen a compiler, a flag and a range accept.
 *
 * THE SAME PROBLEM AS SMART QUOTES, ONE CHARACTER CLASS OVER. A dash pasted out of a word processor, a PDF or a web page
 * is not `-`: it is an en dash, an em dash, a minus sign or a non-breaking hyphen, and every one of them renders as a
 * line the reader reads as a hyphen. `--flag` typed with an en dash is not a flag, `2020–2024` pasted into a CSV is not
 * a range a script can split, and `x − 1` with a minus sign is not an expression a compiler accepts. Nothing in the
 * palette changed them; `Straighten the Selection's Quotes` handles the quote marks and stops there.
 *
 * WHAT IS MAPPED: U+2010 HYPHEN, U+2011 NON-BREAKING HYPHEN, U+2012 FIGURE DASH, U+2013 EN DASH, U+2014 EM DASH,
 * U+2015 HORIZONTAL BAR, U+2212 MINUS SIGN, U+FE58 SMALL EM DASH, U+FE63 SMALL HYPHEN-MINUS and U+FF0D FULLWIDTH
 * HYPHEN-MINUS all become `-` (U+002D). They are the same mark to a reader and a different byte to a program, which is
 * exactly the case this exists for.
 *
 * WHAT IS NOT: the ASCII hyphen is left alone (it is already the answer), the em dash used as punctuation is still
 * turned into a hyphen because the command is about making text program-readable and a sentence dash in a comment is
 * not harmed by it, and the ELLIPSIS is not touched - it is not a dash, and a command called "dashes" that also rewrote
 * `…` would be doing something it did not say.
 *
 * Nothing to change answers null, so the caller refuses out loud instead of writing an identical buffer.
 */
object DashText {
    private val MAP = mapOf(
        '\u2010' to '-', '\u2011' to '-', '\u2012' to '-', '\u2013' to '-', '\u2014' to '-',
        '\u2015' to '-', '\u2212' to '-', '\uFE58' to '-', '\uFE63' to '-', '\uFF0D' to '-',
    )

    /** The text with every typographic dash turned into `-`, or null when there was none. */
    fun toHyphens(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        val out = StringBuilder(text.length)
        for (ch in text) {
            val hyphen = MAP[ch]
            if (hyphen == null) out.append(ch) else { out.append(hyphen); changed = true }
        }
        return if (changed) out.toString() else null
    }
}
