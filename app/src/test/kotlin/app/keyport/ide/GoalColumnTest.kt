package app.keyport.ide

import android.app.Activity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The caret's goal column: the X a run of Ctrl+Alt+Up/Down asks for, kept across the rows that cannot display it.
 *
 * TWO FACTS, NOT ONE. Where the caret is DRAWN on a short row is that row's end - there is nowhere else to draw it -
 * and where it was ASKED to be is the X the run started from. Reading the request back off the caret after a short row
 * therefore reads the row's end, and every row below inherits it: the caret walks down a ragged block and the column it
 * started on is gone for good. `KpEditor.goalX` holds the request instead, so the display clamps and the request does
 * not.
 *
 * Both directions are asserted, because either one alone is satisfied by a wrong answer: clamping only is what the
 * editor already did (it lost the X), and keeping only would draw the caret past the end of a short row.
 *
 * Every expectation is read off the editor's own geometry (getCharOffsetX), never off a font: the rows are
 * proportional, so a hard-coded pixel would be an assertion about the font and not about the caret.
 */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class GoalColumnTest {

    private fun editor(text: String): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText(text); ed.setTextSize(14f)
        act.setContentView(ed, android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, 900))
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 900)
        ed.requestFocus()
        // Sora lays out on a background thread and reports not-editable until it finishes.
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        return ed
    }

    /**
     * The column of [line] whose cell holds [x]: the row's offsets ascend left to right, so this is the last edge at or
     * left of x - the column the row's own hit test answers away from a boundary.
     */
    private fun columnAt(ed: KpEditor, line: Int, x: Float): Int {
        val len = ed.text.getColumnCount(line)
        return (0..len).last { c -> ed.getCharOffsetX(line, c) <= x }
    }

    /**
     * A SHORTER ROW AFTER A LONGER ONE CLAMPS THE DISPLAY. The caret asked for column 5's X and the row below is two
     * characters wide, so it is drawn at that row's end - offset 9, column 2 - and not past it.
     */
    @Test
    fun aShorterRowAfterALongerOneDrawsTheCaretAtThatRowsEnd() {
        val ed = editor("abcdef\ngh")
        val x = ed.getCharOffsetX(0, 5)
        val rowEnd = ed.getCharOffsetX(1, 2)
        assertTrue("the requested x ($x) is past the shorter row's end ($rowEnd)", x > rowEnd)
        ed.setSelection(0, 5)
        ed.addCaretLine(true)
        assertEquals("the short row's end, which is where the caret can be drawn", 9, ed.cursor.left)
        assertEquals("column 2 of the second row", 2, ed.cursor.left - 7)
    }

    /**
     * A LONGER ROW AFTER A SHORTER ONE PUTS THE CARET BACK ON THE X THE RUN ASKED FOR. Down from column 5 of the first
     * row is clamped to column 2 of the two-character row; the next down has to return to column 5 of the third row,
     * because that is the X the run asked for and the third row is long enough to hold it.
     *
     * WITHOUT THE GOAL COLUMN the second move reads the X back off the caret - the short row's end - and lands at
     * whatever column that X names on the third row, which is not 5.
     */
    @Test
    fun aLongerRowAfterAShorterOneRestoresTheXTheRunAskedFor() {
        val ed = editor("abcdef\ngh\nabcdef")
        val x = ed.getCharOffsetX(0, 5)
        ed.setSelection(0, 5)
        ed.addCaretLine(true)
        assertEquals("clamped on the short row", 9, ed.cursor.left)
        ed.addCaretLine(true)
        assertEquals("column 5 of the third row, the X the run asked for", 15, ed.cursor.left)
        // and the exact X, not merely the column's number: the restored column's cell is the one that holds it
        assertTrue("x=$x is left of the restored column (${ed.getCharOffsetX(2, 5)})", ed.getCharOffsetX(2, 5) <= x)
        assertTrue("x=$x is right of the restored column's cell (${ed.getCharOffsetX(2, 6)})", x <= ed.getCharOffsetX(2, 6))
    }

    /**
     * A HORIZONTAL MOVE ENDS THE RUN. After Left, the next Ctrl+Alt+Down asks for the caret's own X - the X of column 1
     * of the short row - and not the column 5 the run had been carrying.
     */
    @Test
    fun aHorizontalMoveStartsANewGoalColumn() {
        val ed = editor("abcdef\ngh\nabcdef")
        ed.setSelection(0, 5)
        ed.addCaretLine(true)
        assertEquals(9, ed.cursor.left)
        ed.move('L', false)
        assertEquals(8, ed.cursor.left)
        val x = ed.getCharOffsetX(1, 1)
        val expected = 10 + columnAt(ed, 2, x)
        ed.addCaretLine(true)
        assertEquals("the caret's own X after the Left, not the run's column 5", expected, ed.cursor.left)
        assertTrue("the run's column 5 is not where this lands", ed.cursor.left != 15)
    }
}
