package app.keyport.ide

/**
 * Sort the words of a line, keeping the line's own punctuation where it was.
 *
 * THE PROBLEM THIS IS NOT. `Sort Lines` sorts whole lines, and on a phone the list that most often needs sorting is
 * INSIDE one line: `import os, sys, json`, a `__all__`, a row of CSS properties, a list of flags. Typing them in order
 * by hand means re-typing the separators as well, which is the part that gets them wrong.
 *
 * THE SEPARATORS ARE POSITIONAL, NOT PART OF THE WORD. That is the whole design decision. `os, sys, json` must become
 * `json, os, sys` - the commas stay where they are and the WORDS move between them. So the text is read as
 * prefix · word · separator · word · … · suffix, the words are sorted, and the separators are put back in their
 * original order. Sorting the words with their trailing punctuation attached would produce `json os, sys,`, which is
 * not a sorted list, it is a broken one.
 *
 * A word is a run of characters that are neither whitespace nor a comma, semicolon or pipe - the separators a list is
 * written with. Everything else (quotes, brackets, `#`, `*`) stays inside the word, because `"b"` and `"a"` are a list
 * of quoted names and the quotes belong to the names.
 *
 * ORDER IS CASE-INSENSITIVE WITH A CASE-SENSITIVE TIEBREAK, so `Apple` and `apple` keep a stable, explainable order
 * instead of depending on the sort's internals. Nothing to sort answers null: fewer than two words, or a list that is
 * already in order - the caller refuses out loud rather than rewriting a line that was fine.
 */
object WordSort {
    private fun isSeparator(c: Char) = c.isWhitespace() || c == ',' || c == ';' || c == '|'

    fun sort(text: String): String? {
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
        // The last "separator" is the suffix: it must stay at the end, not travel with the last word.
        val suffix = separators.removeAt(separators.size - 1)
        val sorted = words.sortedWith(compareBy({ it.lowercase() }, { it }))
        if (sorted == words) return null
        val out = StringBuilder(prefix)
        for (k in sorted.indices) {
            out.append(sorted[k])
            if (k < separators.size) out.append(separators[k])
        }
        out.append(suffix)
        return out.toString()
    }
}
