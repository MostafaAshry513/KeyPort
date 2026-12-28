package app.keyport.ide

/**
 * The two halves of a Markdown footnote: the reference in the text and the definition at the end of the note.
 *
 * A footnote is the one Markdown construct that cannot be typed in one place: the marker goes where the sentence is
 * and the definition goes at the bottom, so on a phone it means scrolling to the end and back, and getting the number
 * right by hand. The number is the next free one, decided by scanning the references AND the definitions already in the
 * document, so a note that deleted its footnote 2 does not reuse the number.
 *
 * The definition is appended at the very end of the document with one blank line above it (two when the note does not
 * already end with a blank line), which is what CommonMark needs to read it as a definition rather than as part of the
 * last paragraph.
 */
object MdFootnote {
    private val REF = Regex("\\[\\^(\\d+)]")

    /** The next unused footnote number: one more than the highest reference or definition already in [content]. */
    fun nextNumber(content: String): Int {
        val used = REF.findAll(content).mapNotNull { it.groupValues[1].toIntOrNull() }.maxOrNull() ?: 0
        return used + 1
    }

    /** `[^n]`, the marker that goes in the sentence. */
    fun reference(n: Int): String = "[^$n]"

    /**
     * The text to append for [n]: one blank line when the document already ends in a blank line, two when it ends in
     * text, and nothing at all in front of an empty document.
     */
    fun definition(content: String, n: Int, text: String): String {
        val body = text.replace('\r', ' ').replace('\n', ' ').trim()
        val line = "[^" + n + "]: " + body
        return when {
            content.isEmpty() -> line
            content.endsWith("\n\n") -> line
            content.endsWith("\n") -> "\n" + line
            else -> "\n\n" + line
        }
    }
}
