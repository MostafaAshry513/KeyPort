package app.keyport.ide

/**
 * Fold the fullwidth characters a CJK keyboard produces back to the ASCII they stand for.
 *
 * THE PASTE THAT LOOKS LIKE CODE AND IS NOT. A reader typing on a Chinese, Japanese or Korean keyboard with the input
 * method in its fullwidth mode produces `，`, `：`, `（`, `）` and fullwidth letters and digits - characters that render
 * almost like `,`, `:`, `(`, `)` and look correct in a line of code, and are not those characters. A compiler rejects
 * them, a shell passes them as text, and a search for `foo,` does not find `foo，`. The same paste can also carry the
 * IDEOGRAPHIC SPACE (U+3000), which looks like a space and is not one.
 *
 * THE RULE IS THE UNICODE ONE, NOT A HAND-WRITTEN TABLE: U+FF01..U+FF5E are the fullwidth forms of U+0021..U+007E, so
 * each one folds by subtracting 0xFEE0; U+3000 folds to a plain space. Nothing else is touched - a CJK ideograph is not a
 * fullwidth Latin character and folding it would destroy the text.
 *
 * Nothing to fold answers null, so the caller refuses out loud instead of writing an identical buffer.
 */
object Fullwidth {
    private const val OFFSET = 0xFEE0
    private const val FIRST = 0xFF01
    private const val LAST = 0xFF5E

    fun fold(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        val out = StringBuilder(text.length)
        for (ch in text) {
            when {
                ch.code in FIRST..LAST -> { out.append((ch.code - OFFSET).toChar()); changed = true }
                ch == '\u3000' -> { out.append(' '); changed = true }
                else -> out.append(ch)
            }
        }
        return if (changed) out.toString() else null
    }
}
