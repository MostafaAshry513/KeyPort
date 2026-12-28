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

    fun keep(content: String, needle: String): Result? = filter(content, needle, keep = true)

    /**
     * The other half: REMOVE the lines that contain [needle], keeping the ones that do not.
     *
     * Same literal, case-sensitive rule and the same refusals as [keep] - nothing matches means nothing to do, and
     * every line matching would empty the file - so the two commands are one decision with the answer inverted, not two
     * grammars that can drift apart.
     */
    fun drop(content: String, needle: String): Result? = filter(content, needle, keep = false)

    private fun filter(content: String, needle: String, keep: Boolean): Result? {
        if (needle.isEmpty()) return null
        val trailing = content.endsWith("\n")
        val body = if (trailing) content.dropLast(1) else content
        val lines = body.split("\n")
        val hits = lines.filter { it.contains(needle) }
        if (hits.isEmpty() || hits.size == lines.size) return null
        val kept = if (keep) hits else lines.filterNot { it.contains(needle) }
        val text = kept.joinToString("\n") + (if (trailing) "\n" else "")
        return Result(0, content.length, text, kept.size, lines.size - kept.size)
    }
}
