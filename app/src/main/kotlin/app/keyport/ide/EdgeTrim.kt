package app.keyport.ide

/**
 * Drop the blank lines at the start and the end of a block, keeping everything between them byte for byte.
 *
 * Text pasted out of a terminal, a log or a web page arrives with a blank line above and two below, and on a phone the
 * fix is a caret at each end and a delete per line. The interior is NOT touched: a blank line between two paragraphs is
 * the paragraph break, and only the edges are the paste's leftovers.
 *
 * A block that is nothing but blank lines answers the empty string (the whole thing was leftovers), and a block with no
 * blank edge answers null so the caller can say there was nothing to trim instead of rewriting the buffer with itself.
 */
object EdgeTrim {
    fun trim(text: String): String? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        var first = 0
        var last = lines.size - 1
        while (first <= last && lines[first].isBlank()) first++
        while (last >= first && lines[last].isBlank()) last--
        if (first == 0 && last == lines.size - 1) return null
        if (first > last) return ""
        return lines.subList(first, last + 1).joinToString("\n")
    }
}
