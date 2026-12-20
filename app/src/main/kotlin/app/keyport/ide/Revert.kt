package app.keyport.ide

/**
 * The two parts of File: Revert File to Saved that a device row cannot pin exactly: whether a tab may be reverted at
 * all, and where the caret lands when the file on disk is shorter than the buffer.
 *
 * WHY THE ARM LIVES ELSEWHERE. Reverting discards work, so the command is armed like closeActive is - the first run
 * warns, the second one does it. The arm is dangerous in a way closeArmed is not: a close that was armed against a
 * buffer, then edited, then closed, is a close the user confirmed twice on what they saw; a revert that was armed,
 * then edited, then reverted, discards edits the user made AFTER reading the warning. So the arm carries the edit
 * counter it was taken at ([armEdits]) and [stillArmed] refuses it once any edit has happened since - the check is
 * here, in the pure file, because it is the one rule the wiring must not be able to get wrong quietly.
 *
 * WHY THE CARET IS CLAMPED. The buffer is replaced by the file's text, which may be shorter: a caret on line 40 of a
 * buffer whose file has 12 lines is a caret the editor draws nowhere, and the next keystroke lands at the wrong place.
 * The clamp keeps the caret where it was whenever that position still exists, and pulls it to the last line otherwise.
 */
object Revert {
    /**
     * Why this tab cannot be reverted, or null when it can. Ordered so the reason shown is the most specific one: a
     * Welcome tab has no file, a tab that was never saved has nothing on disk, and a read-only or unwritable tab would
     * lose the edits for nothing.
     */
    fun refusal(uri: String?, remote: String?, readOnly: Boolean, noWrite: Boolean, isWelcome: Boolean): String? = when {
        isWelcome -> "the Welcome tab is not a file"
        uri == null && remote == null -> "this tab was never saved, so there is no file to go back to"
        readOnly -> "this tab is read-only"
        noWrite -> "this tab's file could not be written, so the edits it would discard cannot be recovered"
        else -> null
    }

    /**
     * True when an arm taken at [armedEdits] still describes the buffer in front of the user. Any edit since the
     * warning - in this tab or, conservatively, in any tab, because [edits] is one counter - voids the arm.
     */
    fun stillArmed(armedEdits: Int, editsNow: Int): Boolean = armedEdits == editsNow

    /**
     * Where the caret goes after the buffer is replaced. [line] and [col] are 0-based, [lineCount] and
     * [lastLineLength] describe the NEW text. Each coordinate is clamped to what the new text can hold, so as much of
     * the caret survives as there is text for: the line becomes min(line, last line), and the column becomes
     * min(col, that line's length) when the caret landed on the last line. A caret inside the new text is left exactly
     * where it was.
     */
    fun caretAfter(line: Int, col: Int, lineCount: Int, lastLineLength: Int): Pair<Int, Int> {
        if (lineCount <= 0) return 0 to 0
        val l = line.coerceIn(0, lineCount - 1)
        val c = if (l == lineCount - 1) col.coerceIn(0, lastLineLength.coerceAtLeast(0)) else col.coerceAtLeast(0)
        return l to c
    }
}
