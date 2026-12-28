package app.keyport.ide

/**
 * Reverse the order of the words in the selection, keeping the line's own separators where they are.
 *
 * THE SIBLING OF `Sort the Selected Words`, AND THE ONE THAT IS ALWAYS A MISTAKE BY HAND. `b, a` from `a, b` looks like
 * a one-character edit and is not: the commas have to stay between the words, so the reader moves the words and leaves
 * the punctuation, and on a phone that is two selections and two pastes per pair - with the punctuation arriving in the
 * wrong place the first time.
 *
 * THE SEPARATORS ARE POSITIONAL, the same rule `Sort the Selected Words` and `Remove the Duplicate Words` use: the text
 * is read as prefix · word · separator · word · … · suffix, the WORDS are reversed, and the separators go back into the
 * slots between them. So `a, b, c` becomes `c, b, a` and not `c, b, a` with the commas dragged along by the words, and
 * `a  b` keeps its two spaces in the middle.
 *
 * A WORD IS A RUN THAT IS NEITHER WHITESPACE NOR `,`, `;` OR `|`, so quotes and brackets stay inside the word they
 * belong to and `"b"` moves as one thing.
 *
 * Fewer than two words answers null, and so does a list that reads the same backwards - the caller refuses out loud
 * rather than writing an identical buffer.
 */
object ReverseWords {
    private fun isSeparator(c: Char) = c.isWhitespace() || c == ',' || c == ';' || c == '|'

    fun reverse(text: String): String? {
        if (text.isEmpty()) return null
        val words = ArrayList<String>()
        val separators = ArrayList<String>()
        var i = 0
        val prefix = StringBuilder()
        while (i < text.length && isSeparator(text[i])) prefix.append(text[i++])
        while (i < text.length) {
            val start = i
            while (i < text.length && !isSeparator(text[i])) i++
            words.add(text.substring(start, i))
            val sepStart = i
            while (i < text.length && isSeparator(text[i])) i++
            separators.add(text.substring(sepStart, i))
        }
        if (words.size < 2) return null
        val suffix = separators.removeAt(separators.size - 1)
        val reversed = words.asReversed()
        if (reversed == words) return null
        val out = StringBuilder(prefix)
        for (k in reversed.indices) {
            out.append(reversed[k])
            if (k < separators.size) out.append(separators[k])
        }
        out.append(suffix)
        return out.toString()
    }
}
