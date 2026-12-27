package app.keyport.ide

/**
 * Ctrl+C / Ctrl+X WITH NOTHING SELECTED: the text a reader means, and the range a cut removes.
 *
 * ON A PHONE THIS IS THE COMMON CASE, NOT THE EDGE. Selecting exactly one line with a finger is the awkward gesture the whole
 * app is built to avoid, so the caret sitting on a line with no selection is how copy and cut actually arrive - and both keys
 * did nothing there: the clipboard stayed as it was and nothing said so. Every desktop editor copies the line instead, which
 * is the behaviour a reader already has in their fingers.
 *
 * THE NEWLINE BELONGS TO THE LINE, AND THAT IS THE ONLY SUBTLE PART. Copying `abc` from the middle of a file and pasting it
 * joins it to whatever follows; copying `abc\n` pastes as its own line, which is what "copy this line" means. The last line of
 * a file has no newline to take, so it is copied without one rather than borrowing the end of the file. A cut removes the line
 * and its newline together, except at the end of the file, where the newline it removes is the one BEFORE the line - removing
 * it is what leaves no empty line behind.
 */
object LineClip {
    /** The line as clipboard text: with its newline unless it is the last line of the file. */
    fun lineText(raw: String, isLastLine: Boolean): String = if (isLastLine) raw else raw + "\n"

    /** A deletion in the editor's own line/column terms. */
    data class Del(val fromLine: Int, val fromCol: Int, val toLine: Int, val toCol: Int)

    /**
     * What a cut of [line] removes, or null when there is nothing to remove (an empty only line).
     *
     * [prevLen] is the length of the line above, needed only for the last line: the deletion then starts at the end of that
     * line, so the file does not keep a trailing empty line. [lineLen] is the length of the line being cut.
     */
    fun deleteSpan(line: Int, lineCount: Int, lineLen: Int, prevLen: Int): Del? = when {
        line < lineCount - 1 -> Del(line, 0, line + 1, 0)
        line > 0 -> Del(line - 1, prevLen, line, lineLen)
        lineLen > 0 -> Del(0, 0, 0, lineLen)
        else -> null
    }
}
