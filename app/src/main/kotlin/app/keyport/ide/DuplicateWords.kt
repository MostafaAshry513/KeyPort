package app.keyport.ide

/**
 * Drop the words that already appeared earlier in the selection, keeping the first one and its place.
 *
 * THE LIST THAT GROWS A DUPLICATE EVERY TIME IT IS EDITED. A row of flags, a list of tags, an `import` line, a `WHERE x
 * IN (...)` list - each of them gets the same value added twice sooner or later, and the duplicate is invisible in a
 * long line on a phone. `Remove Duplicate Lines` handles whole lines; nothing handled the words INSIDE one.
 *
 * THE FIRST OCCURRENCE STAYS AND THE SEPARATORS ARE POSITIONAL. The text is read as word · separator · word · … · suffix,
 * exactly as `Sort the Selected Words` reads it, and the separators are then put back into the slots BETWEEN the words
 * that are still there - so `a, b, a` becomes `a, b` and not `a, b, ` with a dangling comma, and `a  b a` keeps its two
 * spaces. The suffix (the whitespace at the end) is always kept, because it belongs to the line rather than to any word.
 *
 * COMPARISON IS CASE-INSENSITIVE AND THE FIRST SPELLING WINS, which is the rule `Remove Duplicate Lines` uses for lines:
 * `A` and `a` are the same word in a flag list or a tag list, and the reader's first spelling is the one they meant.
 *
 * A word is a run that is neither whitespace nor a comma, semicolon or pipe, so quotes and brackets stay inside the word
 * they belong to and `"a"` and `"a",` are the same word. Nothing dropped answers null, and the caller says so instead of
 * writing an identical buffer.
 */
object DuplicateWords {
    private fun isSeparator(c: Char) = c.isWhitespace() || c == ',' || c == ';' || c == '|'

    fun remove(text: String): String? {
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
        val seen = HashSet<String>()
        val kept = ArrayList<String>()
        for (w in words) if (seen.add(w.lowercase())) kept.add(w)
        if (kept.size == words.size) return null
        // THE SEPARATORS ARE POSITIONAL, NOT PART OF THE WORD: the first kept-1 of them are the slots between the words
        // that are still there, so dropping a word drops the LAST slot and never leaves a comma or a space dangling.
        val out = StringBuilder(prefix)
        for (k in kept.indices) {
            out.append(kept[k])
            if (k < kept.size - 1 && k < separators.size) out.append(separators[k])
        }
        out.append(suffix)
        return out.toString()
    }
}
