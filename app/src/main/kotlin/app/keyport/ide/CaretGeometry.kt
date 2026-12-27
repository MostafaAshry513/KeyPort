package app.keyport.ide

/**
 * Where the "this selection continues on the next line" fill goes at the end of a line.
 *
 * The fill is a narrow bar drawn at the end of the line a multi-caret selection passes through, so a reader can see that
 * the highlight resumes below. On a left-to-right line the end of the line is its right edge, so the bar sits to the
 * right of it; on a right-to-left line - an Arabic line, or a Latin line inside an Arabic paragraph - the characters are
 * laid out from the right margin leftwards, so the end of the line is its LEFT edge and a bar drawn to the right of it
 * lands in the middle of the text it is supposed to continue past.
 *
 * [lineEndX] is what the editor reports for the position after the last character (getCharOffsetX at the line length),
 * which is that edge on either direction, so the only thing this decides is which side of it the bar occupies.
 */
object CaretGeometry {
    /** Left edge of the fill bar, [width] wide, at a line whose end sits at [lineEndX]. */
    fun continuationFillX(rtl: Boolean, lineEndX: Float, width: Float): Float =
        if (rtl) lineEndX - width else lineEndX

    /**
     * The offset a caret added one line up or down takes on the target line.
     *
     * [hitTest] answers "which column of the target line sits at the reference caret's X", or null when there is no
     * layout to ask. THE ANSWER IS USED WHATEVER THE LINE'S LENGTH: an earlier cut walked the target line and gave up
     * over 400 columns, falling back to the logical column, which is the very defect this is here to remove - a
     * minified file or a long string literal is where a reader meets it. There is no length in this function at all.
     *
     * WHEN THE LAYOUT CANNOT ANSWER - it is null, or it named a different line - the caret keeps the same COLUMN,
     * clamped into the target line. That is a wrong answer on a right-to-left line, and it is the least wrong one
     * available: the column is where the caret would have gone before this mapping existed, and it is cheap and
     * bounded. What it must not be is the start of the line, which is what returning the line's first offset would
     * give - a caret that jumps to column 0 is worse than one that keeps its column, and nothing in the result would
     * say which of the two happened.
     */
    fun caretOnLine(refColumn: Int, lineStart: Int, lineLength: Int, hitTest: (() -> Int?)? = null): Int {
        val column = hitTest?.invoke() ?: refColumn
        return lineStart + column.coerceIn(0, lineLength)
    }

    /**
     * Whether [x] lies on the target row at all: [rowEnd] is the layout's own X for the position after the row's last
     * character, so the row spans 0..[rowEnd] in the same coordinates the hit test is asked in.
     *
     * PAST THE ROW'S END THE LAYOUT HAS NO X TO REPORT, ONLY A CLAMP. A row whose text ends at 98 answers the position
     * after its last character - its length - when asked about 115, and that is not a place on the row: it is where the
     * row ran out. On a SHORTER row that clamp lands PAST the column the caret came from, so a caret at column 5 of
     * abcdef, asked on a row 98 wide, came back at column 6 (offset 13 where 12 is correct) - the last character of
     * the caret's own row skipped, and nothing in the result says the row had ended. The caller drops an x outside the
     * row and keeps the caret's column instead, which is caretOnLine's fallback and never moves a caret past the column
     * it asked from.
     *
     * BOTH EDGES ARE PART OF THE ROW. 0 is the leading edge of the first character on a left-to-right row; on a
     * right-to-left row it is the position after its LAST character, and the leading edge of the first character sits
     * at [rowEnd] - which is why the end is inclusive and not exclusive. A character's own leading edge belongs to that
     * character, so an x exactly on one answers that character's column rather than the one after it.
     */
    fun xInsideRow(x: Float, rowEnd: Float): Boolean = x >= 0f && x <= rowEnd
}
