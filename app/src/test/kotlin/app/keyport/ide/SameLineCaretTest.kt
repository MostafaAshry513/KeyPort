package app.keyport.ide

import android.app.Activity
import android.graphics.PointF
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.style.CursorAnimator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Same-line multi-caret: Alt+Click toggles a caret at the hit-tested offset while Sora's cursor stays the primary caret,
 * and every existing multi-caret operation keeps working when two entries share one line.
 */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class SameLineCaretTest {
    /** Robolectric does not draw, so the production cursor animator's layout reads are not needed for these edits. */
    private val noCursorAnimation = object : CursorAnimator {
        override fun markStartPos() {}
        override fun markEndPos() {}
        override fun start() {}
        override fun cancel() {}
        override fun isRunning() = false
        override fun animatedX() = 0f
        override fun animatedY() = 0f
        override fun animatedLineHeight() = 0f
        override fun animatedLineBottom() = 0f
    }

    private fun editor(text: String, folding: Boolean = false): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        // FoldingLayout.install must run before setText: it is what makes the editor build a folding layout, and the folded
        // caret case needs one (FoldGitScrollTest installs it the same way).
        if (folding) FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setCursorAnimator(noCursorAnimation)
        ed.getComponent(EditorAutoCompletion::class.java).setEnabled(false)
        ed.setTextSize(14f)
        ed.setText(text)
        act.setContentView(ed, ViewGroup.LayoutParams(1080, 900))
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(900, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 1080, 900)
        ed.requestFocus()
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) {
            org.robolectric.shadows.ShadowLooper.idleMainLooper()
            Thread.sleep(10)
        }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        return ed
    }

    /** A point inside the leading half of the character cell at [column], or just before the end of the line. */
    private fun pointAt(ed: KpEditor, line: Int, column: Int): PointF {
        val len = ed.text.getColumnCount(line)
        val x = if (column < len) {
            val x0 = ed.getCharOffsetX(line, column)
            val x1 = ed.getCharOffsetX(line, column + 1)
            x0 + (x1 - x0) * 0.25f
        } else {
            ed.getCharOffsetX(line, column) - ed.rowHeight * 0.1f
        }
        return PointF(x, ed.getCharOffsetY(line, column) - ed.rowHeight * 0.5f)
    }

    private fun altClick(ed: KpEditor, line: Int, column: Int) {
        val p = pointAt(ed, line, column)
        val down = MotionEvent.obtain(100L, 100L, MotionEvent.ACTION_DOWN, p.x, p.y, KeyEvent.META_ALT_ON)
        val up = MotionEvent.obtain(100L, 140L, MotionEvent.ACTION_UP, p.x, p.y, KeyEvent.META_ALT_ON)
        try {
            assertTrue("the Alt+Click down is consumed", ed.dispatchTouchEvent(down))
            assertTrue("the Alt+Click up is consumed", ed.dispatchTouchEvent(up))
        } finally {
            down.recycle()
            up.recycle()
        }
    }

    @Test fun altClickAddsThenRemovesACaretOnTheSameLineAndNeverMovesThePrimary() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        altClick(ed, 0, 5)
        assertEquals("the primary caret stays at its offset", 2, ed.cursor.left)
        assertEquals(listOf(Sel(5, 5)), ed.extras)

        altClick(ed, 0, 5)
        assertEquals("the primary caret stays after removal too", 2, ed.cursor.left)
        assertTrue("the second caret is removed", ed.extras.isEmpty())
    }

    @Test fun typingWritesAtBothCaretsOnOneLine() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        assertTrue(ed.toggleCaret(5))
        ed.type("x")
        assertEquals("abxcdexf", ed.text.toString())
        assertEquals("the primary is the caret that came from offset 2", 3, ed.cursor.left)
        assertEquals(listOf(Sel(7, 7)), ed.extras)
    }

    @Test fun arrowsMoveBothCaretsOnOneLineAndKeepThePrimary() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        assertTrue(ed.toggleCaret(5))
        ed.move('R', false)
        assertEquals(3, ed.cursor.left)
        assertEquals(listOf(Sel(6, 6)), ed.extras)
        ed.move('L', false)
        assertEquals(2, ed.cursor.left)
        assertEquals(listOf(Sel(5, 5)), ed.extras)
    }

    @Test fun addCaretLineAddsAThirdCaretWithoutCollapsingTheTwoOnOneLine() {
        val ed = editor("abcdef\nghijkl")
        ed.setSelection(0, 2)
        assertTrue(ed.toggleCaret(5))
        // THE NEW LINE'S CARET SITS AT THE SAME X AS THE EXTREME CARET IT CAME FROM. main's addCaretLine maps the
        // reference offset with offsetAtSameX (KpEditor.kt:397) - the visual column - which is not the logical column
        // when the two lines' glyphs have different widths ('abcdef' vs 'ghijkl'), so this asserts the X and the line,
        // not a written-down offset: the merge of features/main (7622f097) with main (79861c01) turned 12 into 13.
        val refX = ed.getCharOffsetX(0, 5)
        ed.addCaretLine(true)
        val np = ed.text.indexer.getCharPosition(ed.cursor.left)
        assertEquals("the new line's caret is on the target line", 1, np.line)
        // the reference X clamps to the target line's end when that line is narrower ('abcdef' 198 px against
        // 'ghijkl' 181 px at this size), and the hit test then answers the line's last column
        val endX = ed.getCharOffsetX(1, ed.text.getColumnCount(1))
        assertEquals("the new line's caret is at the extreme reference's X (clamped to the target line)", minOf(refX, endX), ed.getCharOffsetX(np.line, np.column), 1.0f)
        assertEquals(setOf(Sel(2, 2), Sel(5, 5)), ed.extras.toSet())
        val line1 = "ghijkl".substring(0, np.column) + "x" + "ghijkl".substring(np.column)
        ed.type("x")
        assertEquals("abxcdexf\n" + line1, ed.text.toString())
        assertEquals("three carets survive the edit", 2, ed.extras.size)
    }

    @Test fun shiftArrowThenAPlainArrowCollapsesEachSelectionToItsEdge() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        assertTrue(ed.toggleCaret(5))
        ed.move('R', true)
        assertEquals("the primary grew to the right", "c", ed.text.substring(ed.cursor.left, ed.cursor.right))
        assertEquals(listOf(Sel(5, 6)), ed.extras)
        ed.move('L', false)
        assertEquals("both selections collapse to their left edge", 2, ed.cursor.left)
        assertEquals(listOf(Sel(5, 5)), ed.extras)
    }

    @Test fun anRtlSelectionCollapsesToItsVisualLeftEdgeWhileTheOtherCaretMoves() {
        val ed = editor("مرحبا")
        ed.setSelectionRegion(0, 1, 0, 3)
        assertTrue(ed.toggleCaret(5))
        // Columns 1 and 3 are on one line; on this RTL line column 3 is the visually left end.
        ed.move('L', false)
        assertEquals("the primary selection collapses to its visually left end", 3, ed.cursor.left)
        assertEquals("the extra caret takes the visual arrow step and stays at the RTL line end", listOf(Sel(5, 5)), ed.extras)
    }

    @Test fun altClickInsideASelectionRefusesAndNamesTheReason() {
        val ed = editor("abcdef")
        ed.setSelectionRegion(0, 1, 0, 3)
        var reason = ""
        ed.onCaretRefused = { reason = it }
        assertFalse(ed.toggleCaret(2))
        assertEquals("the click is inside a selection", reason)
        assertTrue(ed.extras.isEmpty())
        assertEquals(1, ed.cursor.left)
        assertEquals(3, ed.cursor.right)
    }

    @Test fun altClickOnTheOnlyCaretRefusesAndNamesTheReason() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        var reason = ""
        ed.onCaretRefused = { reason = it }
        assertFalse(ed.toggleCaret(2))
        assertEquals("the last caret stays", reason)
        assertTrue(ed.extras.isEmpty())
        assertEquals(2, ed.cursor.left)
    }

    @Test fun altClickOnThePrimaryPromotesASurvivingCaret() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        assertTrue(ed.toggleCaret(5))
        assertTrue(ed.toggleCaret(2))
        assertEquals("the extra caret becomes primary", 5, ed.cursor.left)
        assertTrue(ed.extras.isEmpty())
    }

    @Test fun aNormalSelectionChangeStillDropsTheExtras() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        assertTrue(ed.toggleCaret(5))
        ed.setSelection(0, 1)
        assertTrue("a non-Alt caret change owns the editor again", ed.extras.isEmpty())
    }

    @Test fun altDragDoesNotToggleACaret() {
        val ed = editor("abcdef")
        ed.setSelection(0, 2)
        val p = pointAt(ed, 0, 5)
        val q = PointF(p.x + ed.rowHeight * 2f, p.y)
        val down = MotionEvent.obtain(100L, 100L, MotionEvent.ACTION_DOWN, p.x, p.y, KeyEvent.META_ALT_ON)
        val move = MotionEvent.obtain(100L, 120L, MotionEvent.ACTION_MOVE, q.x, q.y, KeyEvent.META_ALT_ON)
        val up = MotionEvent.obtain(100L, 140L, MotionEvent.ACTION_UP, q.x, q.y, KeyEvent.META_ALT_ON)
        try {
            assertTrue(ed.dispatchTouchEvent(down))
            assertTrue(ed.dispatchTouchEvent(move))
            assertTrue(ed.dispatchTouchEvent(up))
        } finally {
            down.recycle(); move.recycle(); up.recycle()
        }
        assertEquals(2, ed.cursor.left)
        assertTrue(ed.extras.isEmpty())
    }

    @Test fun aCaretCannotBePlacedOnAFoldedLine() {
        val ed = editor("line0\nline1\nline2\nline3\nline4", folding = true)
        var msg: String? = null
        ed.onCaretRefused = { msg = it }
        ed.setSelection(0, 0)
        (ed.layout as FoldingLayout).fold(1, 3)
        val hidden = ed.text.indexer.getCharIndex(2, 0)
        assertFalse("a caret on a folded line is refused", ed.toggleCaret(hidden))
        assertEquals("the refusal names the reason", "the line is folded", msg)
        assertEquals("no extra caret is added", 0, ed.extras.size)
    }
}
