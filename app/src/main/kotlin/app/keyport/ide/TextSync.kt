package app.keyport.ide

/**
 * Turns a whole new document text into the smallest single edit that explains it.
 *
 * The editor hands the sync path the full text after every change, and the client used to forward that text
 * whole on every keystroke: for a remote file that is the entire document over the SSH channel, plus a full
 * reparse on the server, for one typed character. One contiguous replacement describes any two texts, so the
 * ordinary edit costs a few bytes instead of the file.
 */
object TextSync {
    /**
     * The single [TextChange] that turns [old] into [new], or null when sending the whole text is the better
     * deal: identical texts, or a change covering more than half the document (a reload, a format, a rename
     * across the file), where the full text is no larger and one code path stays honest.
     */
    fun singleChange(old: String, new: String): TextChange? {
        if (old == new) return null
        var p = 0
        val maxP = minOf(old.length, new.length)
        while (p < maxP && old[p] == new[p]) p++
        // Never cut a surrogate pair in half: a range that starts or ends between the two halves of one
        // character is not a position LSP can express.
        if (p > 0 && p < old.length && Character.isLowSurrogate(old[p])) p--
        var s = 0
        val maxS = minOf(old.length, new.length) - p
        while (s < maxS && old[old.length - 1 - s] == new[new.length - 1 - s]) s++
        if (s > 0 && Character.isHighSurrogate(old[old.length - s])) s--
        val oldEnd = old.length - s
        val newEnd = new.length - s
        if ((oldEnd - p) + (newEnd - p) > new.length / 2) return null
        val (sl, sc) = lineCol(old, p)
        val (el, ec) = lineCol(old, oldEnd)
        return TextChange(sl, sc, el, ec, new.substring(p, newEnd))
    }

    /** Zero-based line and UTF-16 column of [offset] in [text]. */
    fun lineCol(text: String, offset: Int): Pair<Int, Int> {
        val end = minOf(offset, text.length)
        var line = 0
        var lineStart = 0
        var i = 0
        while (i < end) {
            if (text[i] == '\n') { line++; lineStart = i + 1 }
            i++
        }
        return line to (end - lineStart)
    }
}
