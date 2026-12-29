package app.keyport.ide

/**
 * Take the emphasis markers off a selection, keeping the words they emphasised.
 *
 * THE INVERSE OF THE EMPHASIS TOGGLES, AND THE PASTE THAT NEEDS IT. Text copied out of a note arrives as `**bold**`,
 * `_italic_`, `~~struck~~` and `` `code` ``; pasted into a chat message, a commit subject or a plain-text field, the
 * markers are noise, and on a phone the fix is two deletes per pair.
 *
 * A MARKER ONLY COUNTS WHEN IT IS A DELIMITER, which is the whole difficulty and the reason this is not four
 * `String.replace` calls. `snake_case_name` and `2*3*4` are not emphasis: an opening `*` or `_` must be followed by
 * something that is not a space and must not be preceded by a letter or digit, and a closing one must be preceded by
 * something that is not a space and must not be followed by a letter or digit. `**`, `__`, `~~` and the backtick have no
 * such ambiguity in practice and are matched as pairs directly.
 *
 * ONLY PAIRS ARE REMOVED. A lone `*` in prose, an unclosed `**` and a backtick with no partner are left exactly as they
 * are: guessing at half a pair is how a stripper deletes text the reader wanted.
 *
 * Nothing removed answers null, and the caller refuses instead of writing an identical buffer.
 */
object EmphasisStrip {
    private val PAIRS = listOf("**", "__", "~~", "`")

    fun of(text: String): String? {
        if (text.isEmpty()) return null
        var out = text
        var changed = false
        for (m in PAIRS) {
            val next = removePairs(out, m)
            if (next != out) { changed = true; out = next }
        }
        val star = removeDelimited(out, '*')
        if (star != out) { changed = true; out = star }
        val under = removeDelimited(out, '_')
        if (under != out) { changed = true; out = under }
        return if (changed) out else null
    }

    /** `**a**` -> `a` for a marker with no flanking ambiguity, applied left to right over the whole text. */
    private fun removePairs(text: String, marker: String): String {
        val out = StringBuilder(text.length)
        var i = 0
        while (i < text.length) {
            if (text.startsWith(marker, i)) {
                val close = text.indexOf(marker, i + marker.length)
                if (close > i + marker.length) {
                    out.append(text, i + marker.length, close)
                    i = close + marker.length
                    continue
                }
            }
            out.append(text[i])
            i++
        }
        return out.toString()
    }

    /** `*a*` and `_a_`, only where the two markers are delimiters by their neighbours. */
    private fun removeDelimited(text: String, marker: Char): String {
        val out = StringBuilder(text.length)
        var i = 0
        while (i < text.length) {
            if (text[i] == marker && opensAt(text, i)) {
                val close = findClose(text, marker, i + 1)
                if (close > 0) {
                    out.append(text, i + 1, close)
                    i = close + 1
                    continue
                }
            }
            out.append(text[i])
            i++
        }
        return out.toString()
    }

    private fun opensAt(text: String, i: Int): Boolean {
        val before = if (i == 0) null else text[i - 1]
        val after = if (i + 1 >= text.length) null else text[i + 1]
        if (after == null || after.isWhitespace()) return false
        return before == null || !before.isLetterOrDigit()
    }

    private fun findClose(text: String, marker: Char, from: Int): Int {
        var i = from
        while (i < text.length) {
            if (text[i] == marker) {
                val before = text[i - 1]
                val after = if (i + 1 >= text.length) null else text[i + 1]
                if (!before.isWhitespace() && (after == null || !after.isLetterOrDigit())) return i
            }
            i++
        }
        return -1
    }
}
