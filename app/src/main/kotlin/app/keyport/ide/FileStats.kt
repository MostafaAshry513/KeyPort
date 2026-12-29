package app.keyport.ide

/**
 * One line describing a file: its size on disk, and how much text is in it.
 *
 * THE ANSWER TO "HOW BIG IS THIS?" A commit message, a bug report or a review comment wants a file's size and shape -
 * "12.3 KB, 340 lines" - and the palette could count a SELECTION's words and characters (`Edit: Count Words and
 * Characters`) but nothing described the FILE: the size is not in the buffer at all, because the buffer is decoded text
 * and the file on disk carries an encoding, a BOM and a line-ending convention that change the byte count.
 *
 * THE BYTES COME FROM THE CALLER, THE TEXT FROM THE BUFFER, AND THE TWO ARE NOT DERIVED FROM EACH OTHER. [line] takes
 * both, so a file whose bytes were read from disk reports the disk's number and a document that was never saved reports
 * the buffer's - the caller passes what it has and the sentence says which is which by simply being consistent.
 *
 * THE SIZE IS HUMAN AND EXACT ENOUGH: B, KB, MB, GB with one decimal below 10 and none above, because "12.3 KB" is what
 * a reader wants and "12,595 bytes" is what they have to convert. The counts are grouped with commas for the same
 * reason. A line count does not invent a trailing line for text that ends in a newline, which is the same rule the
 * editor's own line count follows.
 */
object FileStats {
    /** `12.3 KB · 340 lines · 1,204 words · 7,890 characters` for [bytes] of [text]. */
    fun line(bytes: Long, text: String): String {
        val lines = if (text.isEmpty()) 0 else text.count { it == '\n' } + if (text.endsWith("\n")) 0 else 1
        val words = text.split(Regex("\\s+")).count { it.isNotEmpty() }
        val chars = text.codePointCount(0, text.length)
        return human(bytes) + " · " + group(lines) + " line" + (if (lines == 1) "" else "s") +
            " · " + group(words) + " word" + (if (words == 1) "" else "s") +
            " · " + group(chars) + " character" + (if (chars == 1) "" else "s")
    }

    /** `0 B`, `999 B`, `1.2 KB`, `12.3 KB`, `123 KB`, `1.2 MB`, `3 GB`. */
    fun human(bytes: Long): String {
        val b = if (bytes < 0) 0L else bytes
        if (b < 1000) return b.toString() + " B"
        val units = listOf("KB", "MB", "GB", "TB")
        var v = b.toDouble() / 1000.0
        var u = 0
        while (v >= 1000.0 && u < units.size - 1) { v /= 1000.0; u++ }
        val rounded = if (v < 10.0) String.format("%.1f", v) else v.toLong().toString()
        return rounded + " " + units[u]
    }

    /** `1234567` -> `1,234,567`. */
    fun group(n: Int): String {
        val s = n.toString()
        val out = StringBuilder()
        for ((i, c) in s.withIndex()) {
            if (i > 0 && (s.length - i) % 3 == 0) out.append(',')
            out.append(c)
        }
        return out.toString()
    }
}
