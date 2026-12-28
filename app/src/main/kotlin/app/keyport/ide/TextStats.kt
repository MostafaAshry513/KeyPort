package app.keyport.ide

/**
 * How much text there is: words, characters, characters without spaces, and lines.
 *
 * A word count is the one number a note, a post or a commit message is judged by, and on a phone there is no status
 * bar for it. The counting rules are the ones a reader expects rather than a linguist's: a WORD is a run of characters
 * that is not whitespace, so `don't`, `42` and `well-known` each count once; characters are counted as code points, not
 * UTF-16 units, so an emoji or an Arabic letter is one character and not two; and the line count is the number of lines
 * the text occupies, where a trailing newline does not invent an extra empty line.
 */
object TextStats {
    data class Stats(val words: Int, val chars: Int, val charsNoSpaces: Int, val lines: Int)

    fun of(text: String): Stats {
        if (text.isEmpty()) return Stats(0, 0, 0, 0)
        var words = 0
        var inWord = false
        for (ch in text) {
            if (ch.isWhitespace()) { inWord = false } else if (!inWord) { inWord = true; words++ }
        }
        val chars = text.codePointCount(0, text.length)
        val noSpaces = text.codePoints().filter { !Character.isWhitespace(it) }.count().toInt()
        val body = if (text.endsWith("\n")) text.dropLast(1) else text
        val lines = body.count { it == '\n' } + 1
        return Stats(words, chars, noSpaces, lines)
    }

    /** "42 words, 231 chars, 5 lines" - the status line's sentence, with the singulars a reader would write. */
    fun sentence(s: Stats): String {
        val w = if (s.words == 1) "1 word" else s.words.toString() + " words"
        val c = if (s.chars == 1) "1 char" else s.chars.toString() + " chars"
        val l = if (s.lines == 1) "1 line" else s.lines.toString() + " lines"
        return "$w, $c, $l"
    }
}
