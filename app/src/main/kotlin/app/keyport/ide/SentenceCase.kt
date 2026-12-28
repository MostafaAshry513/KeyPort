package app.keyport.ide

/**
 * Sentence case: the first letter of every sentence capitalised, everything else lower-cased.
 *
 * THE CASE THAT WAS MISSING. The palette has `Transform to Uppercase`, `Transform to Lowercase` and `Capitalize Each
 * Word`, and none of them is what a title, a commit subject or a paragraph pasted in caps needs: `Capitalize Each Word`
 * gives `The Quick Brown Fox`, and a reader who wants `The quick brown fox` has to fix every word by hand - on a phone,
 * one tap per capital.
 *
 * A SENTENCE STARTS AT THE TEXT, AFTER `.`, `!` OR `?`, AND AFTER A NEWLINE. The terminator is kept as it is, the
 * whitespace after it is skipped without being changed, and the first letter found after it is the one that is
 * capitalised - so `hello. world` becomes `Hello. World` and `hello.  world` keeps its two spaces. A newline starts a
 * sentence because a line is a sentence in a note, a list or a commit body.
 *
 * WHAT IT DOES NOT DO, SAID PLAINLY: it does not know about abbreviations. `e.g. this` becomes `E.G. This`, because the
 * period after `e` looks exactly like the end of a sentence and guessing at a list of abbreviations would be wrong more
 * often than it is right. A reader who needs that edits the one word; the alternative is a dictionary that is wrong in
 * every language but the one it was written for.
 *
 * Nothing to change - the text is already in sentence case - answers null, so the caller refuses instead of writing an
 * identical buffer.
 */
object SentenceCase {
    private val TERMINATORS = setOf('.', '!', '?')

    fun of(text: String): String? {
        if (text.isEmpty()) return null
        val out = StringBuilder(text.length)
        var startOfSentence = true
        for (ch in text) {
            when {
                ch == '\n' -> { out.append(ch); startOfSentence = true }
                ch.isWhitespace() -> out.append(ch)
                startOfSentence -> {
                    out.append(ch.uppercaseChar())
                    startOfSentence = false
                }
                else -> {
                    out.append(ch.lowercaseChar())
                    if (ch in TERMINATORS) startOfSentence = true
                }
            }
        }
        val result = out.toString()
        return if (result == text) null else result
    }
}
