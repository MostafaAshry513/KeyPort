package app.keyport.ide

/**
 * Keep only the lines that contain a piece of text, for reading a log or a CSV down to the part that matters.
 *
 * A phone is where a reader looks at a build log or an export and wants the twenty lines about one error, not the four
 * thousand around them. Selecting the word and running this leaves the lines that contain it, in order, with nothing
 * else changed - the text of each kept line is byte-for-byte what it was.
 *
 * THE MATCH IS A LITERAL, CASE-SENSITIVE SUBSTRING. A regex here would be a second search grammar beside the find bar's,
 * with its own escaping rules to get wrong on a phone keyboard; a reader who wants a pattern has Find in Files. An empty
 * needle, a document where every line already matches, and a document where nothing matches all answer null: the first
 * two have nothing to do and the third would empty the file, and the caller says so instead of destroying the buffer.
 */
object LineFilter {
    /** [start,end) replaced by [text]; [kept] and [removed] are the line counts. */
    data class Result(val start: Int, val end: Int, val text: String, val kept: Int, val removed: Int)

    fun keep(content: String, needle: String): Result? {
        if (needle.isEmpty()) return null
        val trailing = content.endsWith("\n")
        val body = if (trailing) content.dropLast(1) else content
        val lines = body.split("\n")
        val kept = lines.filter { it.contains(needle) }
        if (kept.isEmpty() || kept.size == lines.size) return null
        val text = kept.joinToString("\n") + (if (trailing) "\n" else "")
        return Result(0, content.length, text, kept.size, lines.size - kept.size)
    }
}
