package app.keyport.ide

/**
 * The selected lines with their real line numbers in front, for pasting into a message.
 *
 * "Here is the loop that fails, lines 41 to 47" is how a reader asks for help, and on a phone the numbers are the part
 * they cannot get: selecting the block and copying gives the text with no idea where in the file it came from. This
 * prefixes each line with the number it HAS in the document (not 1, 2, 3 from the top of the selection), right-aligned
 * to the widest one so the code stays in a column, and separated by `: ` - the shape every log and stack trace uses.
 *
 * [firstLine] is the 0-based line the text starts on, so the caller does not have to count; the numbers are printed
 * 1-based, which is what a reader and every other tool in this app use.
 */
object NumberedCopy {
    fun format(text: String, firstLine: Int): String {
        if (text.isEmpty()) return ""
        val trailing = text.endsWith("\n")
        val body = if (trailing) text.dropLast(1) else text
        val lines = body.split("\n")
        val last = firstLine + lines.size
        val width = last.toString().length
        return lines.mapIndexed { i, l ->
            (firstLine + i + 1).toString().padStart(width) + ": " + l
        }.joinToString("\n") + (if (trailing) "\n" else "")
    }
}
