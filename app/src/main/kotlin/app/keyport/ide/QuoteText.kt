package app.keyport.ide

/**
 * The selected text as a Markdown blockquote, for pasting into a reply.
 *
 * `Markdown: Toggle Blockquote` edits the BUFFER, which is right when the note is the thing being written. Replying to a
 * message is the other case: the text stays as it is and the quote goes on the clipboard, with every line prefixed `> `
 * so it renders as one block.
 *
 * BLANK LINES STAY BLANK — a `>` alone is a quote of nothing and breaks the block into two in most renderers — and the
 * prefix is added to the line's own text, so indentation inside the quote survives. Text with nothing in it answers null,
 * so the caller says so instead of putting an empty string on the clipboard.
 */
object QuoteText {
    const val MARKER = "> "

    fun format(text: String): String? {
        if (text.isEmpty()) return null
        val trailing = text.endsWith("\n")
        val body = if (trailing) text.dropLast(1) else text
        val lines = body.split("\n")
        if (lines.all { it.isBlank() }) return null
        val out = lines.joinToString("\n") { l -> if (l.isBlank()) l else MARKER + l }
        return out + (if (trailing) "\n" else "")
    }
}
