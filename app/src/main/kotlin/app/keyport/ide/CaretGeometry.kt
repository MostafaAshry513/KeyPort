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
}
