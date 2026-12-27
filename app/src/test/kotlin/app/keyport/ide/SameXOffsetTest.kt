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
 * KpEditor.offsetAtSameX: the caret a Ctrl+Alt+Down lands on the line below, asked through the layout's own hit test.
 *
 * THE QUESTION IS "WHICH COLUMN OF THE TARGET LINE SITS AT THIS X", and on a proportional row it has an answer only
 * while the x is on that row. Past the row's end the layout answers the position after its last character - a clamp,
 * not a place - and on a row narrower than the caret's own that clamp lands PAST the column the caret came from. With
 * abcdef over ghijkl, a caret at column 5 asks about x=115 on a row whose character offsets end at 98, and the answer
 * came back as column 6 (offset 13) where the caret's own column 5 (offset 12) is the one to keep.
 *
 * Every expectation here is read off the editor's own geometry (getCharOffsetX), never off a font: the rows are
 * proportional, so a hard-coded pixel would be an assertion about the font and not about the caret.
 */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class SameXOffsetTest {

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

    @Test
    fun anXPastTheEndOfAShorterRowKeepsTheCaretsColumnAndIsNotTheRowsEnd() {
        val ed = editor("abcdef\nghijkl")
        val x = ed.getCharOffsetX(0, 5)
        val rowEnd = ed.getCharOffsetX(1, 6)
        assertTrue("the requested x ($x) is past the shorter row's end ($rowEnd)", x > rowEnd)
        ed.setSelection(0, 5)
        ed.addCaretLine(true)
        // column 5 of the second row: the caret's own column, NOT column 6 which is where the row ends
        assertEquals(12, ed.cursor.left)
    }

    @Test
    fun anXAtTheLeadingEdgeOfAShorterRowsFirstCharacterMapsToThatCharacter() {
        val ed = editor("abcdef\ngh")
        // both rows start at the text region's left edge, so the reference caret at column 0 sits on the leading edge
        // of the shorter row's first character - the row is shorter, and this x is still on it
        assertEquals(ed.getCharOffsetX(0, 0), ed.getCharOffsetX(1, 0), 0.01f)
        ed.setSelection(0, 0)
        ed.addCaretLine(true)
        assertEquals("the first character's column, not the one after it", 7, ed.cursor.left)
    }

    @Test
    fun aCaretOnAMiddleLineLandsOnTheCharacterItsXIsOver() {
        val ed = editor("abcdef\nghijkl\nmnopqr")
        // NOT the last line: the layout is asked at the line's own middle, because its bottom edge is the boundary
        // with the line below and the answer would name that line and be thrown away.
        val x = ed.getCharOffsetX(0, 3)
        val expected = columnAt(ed, 1, x)
        assertTrue("the x maps to another column than the caret's own (got $expected)", expected != 3)
        ed.setSelection(0, 3)
        ed.addCaretLine(true)
        assertEquals(expected, ed.cursor.left - 7)
    }

    @Test
    fun anXInsideTheShorterRowStillWinsOverTheCaretsColumn() {
        val ed = editor("abcdef\nghijkl")
        // column 4's x is over the second row's fifth column: the layout's answer wins, because this x does exist
        // there - the rule that drops an x past the row's end must not swallow one on it
        val x = ed.getCharOffsetX(0, 4)
        val expected = columnAt(ed, 1, x)
        assertTrue("the x maps right of the caret's own column (got $expected)", expected > 4)
        ed.setSelection(0, 4)
        ed.addCaretLine(true)
        assertEquals(expected, ed.cursor.left - 7)
        assertEquals(12, ed.cursor.left)
    }
}
