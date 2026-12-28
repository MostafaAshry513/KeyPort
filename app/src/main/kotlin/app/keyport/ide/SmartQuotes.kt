package app.keyport.ide

/**
 * Turn typographic quotes into the straight ones a compiler, a JSON file or a shell accepts.
 *
 * THE PASTE THAT LOOKS RIGHT AND DOES NOT COMPILE. A paragraph copied out of a word processor, a PDF, a chat client or a
 * web page arrives with `“smart”` quotes and `‘single’` ones. They render identically to `"` and `'` and they are not
 * the same character: a JSON string closed with `”` is invalid, a shell command quoted with `“` passes the marks as
 * text, and a Python literal with `’` is a syntax error. Nothing in the palette changed them, so the reader deleted and
 * retyped each one - on a phone, one pair at a time.
 *
 * WHAT IS MAPPED, AND WHAT IS NOT.
 *  - `“` and `”` (U+201C, U+201D) become `"`. Both ends map to the SAME character, because a straight quote has no
 *    direction and the reader's next edit is not going to care which end it came from.
 *  - `‘` and `’` (U+2018, U+2019) become `'`. That includes the apostrophe in `don’t`, which is the character a word
 *    processor writes for a typed `'` - the most common case of all.
 *  - `„` and `‟` (U+201E, U+201F) become `"` as well: they are the same two marks in another typographic convention.
 *  - GUILLEMETS, primes, en and em dashes are LEFT ALONE. `«»` is a real quotation style in several languages and
 *    turning it into `"` would be wrong for the reader who wrote it; `′`/`″` are minute and second marks as often as
 *    they are quotes; and a dash is not a quote at all, so a command that promised quotes would be doing something it
 *    did not say.
 *
 * Nothing to change answers null, so the caller refuses out loud instead of writing an identical buffer.
 */
object SmartQuotes {
    private val MAP = mapOf(
        '\u201C' to '"', '\u201D' to '"', '\u201E' to '"', '\u201F' to '"',
        '\u2018' to '\'', '\u2019' to '\'', '\u201A' to '\'', '\u201B' to '\'',
    )

    /** The text with every typographic quote straightened, or null when there was none. */
    fun straighten(text: String): String? {
        if (text.isEmpty()) return null
        var changed = false
        val out = StringBuilder(text.length)
        for (ch in text) {
            val straight = MAP[ch]
            if (straight == null) out.append(ch) else { out.append(straight); changed = true }
        }
        return if (changed) out.toString() else null
    }
}
